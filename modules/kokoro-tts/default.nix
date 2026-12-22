# The ccctl speech daemon and its model voice
#
# mp.kokoroTts.daemon.enable runs the ccctl speech daemon (`ccctl ttsd run`)
# as the LaunchAgent com.mp.ccctl.ttsd. Without a voice worker, macOS `say` is
# its only voice.
#
# mp.kokoroTts.enable installs the Qwen3-TTS voice worker and `kokoro-say`, a
# client of the daemon, and gives the daemon that worker. The worker runs the
# model through mlx-audio on the GPU. The daemon starts it on the first line
# it speaks and stops it after some idle minutes. It adds about 4 GiB to the
# Nix store: 2.9 GiB of model and 1.1 GiB of Python packages.
#
# The option names say Kokoro to match the daemon's CCCTL_KOKORO_ variables.
#
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.mp.kokoroTts;

  # mlx-audio and its Python packages, from the default Python set. The
  # nixpkgs build farm builds that set, so its packages usually come from the
  # binary cache.
  pythonEnv = pkgs.python3.withPackages (ps: [ (ps.callPackage ../../packages/mlx-audio { }) ]);

  qwenModel = pkgs.callPackage ../../packages/qwen3-tts-model { };

  # The daemon passes the worker a short list of variables (HOME, PATH, the
  # Hugging Face cache locations and its own CCCTL_KOKORO_ ones), so the
  # wrapper sets the rest itself. `-I` keeps PYTHONPATH and the user's site
  # packages out. The offline settings keep the Hugging Face libraries off the
  # network, because the model is a local folder.
  kokoroWorker = pkgs.writeShellApplication {
    name = "kokoro-worker";
    text = ''
      export QWEN_TTS_MODEL_DIR=${qwenModel}
      export HF_HUB_OFFLINE=1 TRANSFORMERS_OFFLINE=1
      export HF_HUB_DISABLE_TELEMETRY=1 HF_HUB_DISABLE_PROGRESS_BARS=1
      exec ${pythonEnv}/bin/python -I ${./kokoro-worker.py} "$@"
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
    enable = lib.mkEnableOption "the Qwen3-TTS voice worker and kokoro-say";

    daemon = {
      enable = lib.mkEnableOption "the ccctl speech daemon as a LaunchAgent started at login";

      ccctlPath = lib.mkOption {
        type = lib.types.str;
        default = "${config.home.homeDirectory}/.claude/scripts/ccctl";
        description = "Absolute path to ccctl wrapper script (created by claude-toolkit/setup.sh).";
      };
    };

  };

  config = lib.mkMerge [
    (lib.mkIf cfg.enable {
      # `ccctl doctor` looks for kokoro-worker in the per-user profile.
      home.packages = [
        kokoroSay
        kokoroWorker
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
