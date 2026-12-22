# The ccctl speech daemon and the Kokoro voice worker
#
# mp.kokoroTts.daemon.enable runs the ccctl speech daemon (`ccctl ttsd run`)
# as the LaunchAgent com.mp.ccctl.ttsd. Without a voice worker, macOS `say` is
# its only voice.
#
# mp.kokoroTts.enable installs the Kokoro-82M ONNX worker and `kokoro-say`, a
# client of the daemon, and gives the daemon that worker.
#
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.mp.kokoroTts;

  # Python environment with required packages
  pythonEnv = pkgs.python312.withPackages (ps: [
    ps.onnxruntime
    ps.ttstokenizer
    ps.soundfile
    ps.numpy
  ]);

  # NLTK data required by ttstokenizer (fetched directly, no network during build)
  nltkTagger = pkgs.fetchzip {
    url = "https://raw.githubusercontent.com/nltk/nltk_data/gh-pages/packages/taggers/averaged_perceptron_tagger_eng.zip";
    sha256 = "sha256-BrGa4NeDVdFpTyVLsB4+5i5/N998HGqNUtgEKNQqvUo=";
    stripRoot = false;
  };

  nltkCmudict = pkgs.fetchzip {
    url = "https://raw.githubusercontent.com/nltk/nltk_data/gh-pages/packages/corpora/cmudict.zip";
    sha256 = "sha256-iSSqqygYwAuA4d0721Z/ZeWTtgkd4bKircAfWQ3pYXU=";
    stripRoot = false;
  };

  # Combined NLTK data directory
  nltkData = pkgs.symlinkJoin {
    name = "nltk-data-kokoro";
    paths = [ ];
    postBuild = ''
      mkdir -p $out/taggers $out/corpora
      ln -s ${nltkTagger}/averaged_perceptron_tagger_eng $out/taggers/
      ln -s ${nltkCmudict}/cmudict $out/corpora/
    '';
  };

  # Kokoro ONNX model from NeuML/kokoro-base-onnx (~345 MB)
  kokoroModel = pkgs.fetchurl {
    url = "https://huggingface.co/NeuML/kokoro-base-onnx/resolve/main/model.onnx";
    sha256 = "0jbyypnwklj959x0v2ll4dcr5wljfvn5l7ag1fvfkzkygx2l5vzb";
    name = "kokoro-82m.onnx";
  };

  # Voice embeddings JSON
  kokoroVoices = pkgs.fetchurl {
    url = "https://huggingface.co/NeuML/kokoro-base-onnx/resolve/main/voices.json";
    sha256 = "01fz12x4z3c5s79akl9ra5j19z0sk6gdki960yck1jrkhc76f96w";
    name = "kokoro-voices.json";
  };

  # Kokoro worker script (daemon mode, stdin/stdout NDJSON)
  kokoroWorkerScript = pkgs.writeText "kokoro-worker.py" (builtins.readFile ./kokoro-worker.py);

  kokoroWorker = pkgs.writeShellApplication {
    name = "kokoro-worker";
    runtimeInputs = [ pythonEnv ];
    text = ''
      export NLTK_DATA="${nltkData}"
      export KOKORO_MODEL_PATH="${kokoroModel}"
      export KOKORO_VOICES_PATH="${kokoroVoices}"
      exec "${pythonEnv}/bin/python" "${kokoroWorkerScript}" "$@"
    '';
  };

  # kokoro-say wrapper script (daemon client)
  kokoroSay = pkgs.writeShellApplication {
    name = "kokoro-say";
    runtimeInputs = [
      pkgs.jq
      pkgs.netcat
    ];
    text = ''
      set -euo pipefail

      SOCKET="''${CCCTL_KOKORO_SOCKET:-$HOME/.claude/ccctl/tts/kokoro.sock}"
      if [[ ! -S "$SOCKET" ]]; then
        echo "Error: Kokoro daemon not running (socket missing)" >&2
        exit 1
      fi

      TEXT="$*"
      if [[ -z "$TEXT" ]]; then
        echo "Usage: kokoro-say <text>" >&2
        exit 1
      fi

      REQUEST=$(jq -nc --arg text "$TEXT" '{v:1,clientId:"cli",type:"speak",text:$text}')
      RESPONSE=$(echo "$REQUEST" | nc -U "$SOCKET" 2>/dev/null || echo '{"ok":false}')
      echo "$RESPONSE" | jq -e '.ok == true' >/dev/null 2>&1 || {
        echo "Error: Kokoro daemon rejected request" >&2
        exit 1
      }
    '';
  };

  # The daemon's folder in ccctl's state directory. The daemon puts its socket
  # and audio folder here and finds both without being told.
  ttsDir = "${config.home.homeDirectory}/.claude/ccctl/tts";
  daemonLog = "${ttsDir}/daemon.log";

in
{
  options.mp.kokoroTts = {
    enable = lib.mkEnableOption "the Kokoro ONNX voice worker and kokoro-say";

    daemon = {
      enable = lib.mkEnableOption "the ccctl speech daemon as a LaunchAgent started at login";

      ccctlPath = lib.mkOption {
        type = lib.types.str;
        default = "${config.home.homeDirectory}/.claude/scripts/ccctl";
        description = "Absolute path to ccctl wrapper script (created by claude-toolkit/setup.sh).";
      };
    };

    coreml = {
      mode = lib.mkOption {
        type = lib.types.enum [
          "auto"
          "on"
          "off"
        ];
        default = "auto";
        description = "CoreML execution provider mode for kokoro-worker (auto/on/off).";
      };
    };
  };

  config = lib.mkMerge [
    (lib.mkIf cfg.enable {
      # Add kokoro-say + kokoro-worker to path
      home.packages = [
        kokoroSay
        kokoroWorker
      ];

      # Warn about storage requirements
      warnings = [
        "mp.kokoroTts: Adds ~1.85 GiB to Nix store (python312 + onnxruntime + ~345MB model)"
      ];
    })

    (lib.mkIf cfg.daemon.enable {
      assertions = [
        {
          # `env` would read a path with `=` as a variable assignment.
          assertion = lib.hasPrefix "/" cfg.daemon.ccctlPath && !(lib.hasInfix "=" cfg.daemon.ccctlPath);
          message = "mp.kokoroTts.daemon.ccctlPath must be an absolute path without `=`.";
        }
      ];

      # Home Manager installs the plist as a regular file, starts the program
      # only once /nix/store is mounted, and reloads the job when the plist
      # changes. launchd restarts the daemon after a failed exit only. After
      # `ccctl ttsd shutdown`, or the wrapper's --check-deps exit when the ccctl
      # binary is missing, it stays stopped until a login, a switch that changes
      # the plist, or `launchctl kickstart` starts it.
      #
      # The daemon reads the summarizer's proxy login from the login session at
      # each call, and uses its own copy when the session has none. launchd
      # gives every job it starts after cli-proxy-env the session's copy, so
      # `env -u` drops it, and turning the proxy route off then reaches the
      # summarizer too. It drops ANTHROPIC_API_KEY as well, which would bill an
      # API account instead of the subscription; never add it to the job.
      launchd.agents.ccctl-ttsd = {
        enable = true;
        config = {
          Label = "com.mp.ccctl.ttsd";
          ProgramArguments = [
            "/usr/bin/env"
            "-u"
            "ANTHROPIC_BASE_URL"
            "-u"
            "ANTHROPIC_AUTH_TOKEN"
            "-u"
            "ANTHROPIC_API_KEY"
            cfg.daemon.ccctlPath
            "ttsd"
            "run"
            "--check-deps"
          ];
          RunAtLoad = true;
          KeepAlive.SuccessfulExit = false;
          ThrottleInterval = 10;
          EnvironmentVariables = lib.mkIf cfg.enable {
            CCCTL_KOKORO_WORKER_BIN = "${kokoroWorker}/bin/kokoro-worker";
            CCCTL_KOKORO_COREML = cfg.coreml.mode;
          };
          StandardOutPath = daemonLog;
          StandardErrorPath = daemonLog;
        };
      };

      # launchd opens the log file before the daemon starts, and it doesn't
      # create the folder. Mode 0700 is what the daemon requires of it.
      home.activation.createCcctlTtsdDir =
        lib.hm.dag.entryBetween [ "setupLaunchAgents" ] [ "writeBoundary" ]
          ''
            run mkdir -p -m 0700 ${lib.escapeShellArg ttsDir}
          '';
    })
  ];
}
