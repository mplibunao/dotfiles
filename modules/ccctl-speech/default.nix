# The ccctl speech daemon and its model voices
#
# mp.ccctlSpeech.daemon.enable runs the ccctl speech daemon (`ccctl ttsd run`)
# as the LaunchAgent com.mp.ccctl.ttsd. Without a voice worker, macOS `say` is
# its only voice.
#
# `mp.ccctlSpeech.enable` installs two voice workers and `ccctl-say`, a client
# of the daemon. When the daemon is enabled, the module gives it both workers'
# paths, and ccctl's `tts.provider` setting chooses between them. The daemon
# starts a worker on the first line that needs it and stops it after some idle
# minutes. Both workers run their model on the GPU:
#
# - `qwen-tts-worker` runs Qwen3-TTS through mlx-audio, in qwen-tts-worker.py.
#   On this Mac it reached 11.9 GB of memory while generating a 14.6-second
#   line.
# - `kokoro-tts-worker` runs Kokoro through audio.cpp, in kokoro-tts-worker.py.
#   On this Mac it reached about 1 GB of memory in the worker check.
#
# See `docs/architecture/storage.md` for the space the workers add to the
# system closure.
#
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.mp.ccctlSpeech;

  # mlx-audio and its Python packages, from the default Python set. The
  # nixpkgs build farm builds that set, so its packages usually come from the
  # binary cache.
  pythonEnv = pkgs.python3.withPackages (ps: [ (ps.callPackage ../../packages/mlx-audio { }) ]);

  qwenModel = pkgs.callPackage ../../packages/qwen3-tts-model { };

  # Both workers start under macOS's utility QoS clamp, so their synthesis gives
  # way to the coding tools on a busy Mac. Their threads mostly run at scheduling
  # priority 20, below the tools' 31, and without the clamp they would inherit
  # the daemon's priority. `nice` leaves the priority at 31.
  lowPriority = "/usr/sbin/taskpolicy -c utility";

  # The daemon passes a worker a short list of variables (HOME, PATH, the
  # Hugging Face cache locations) and CCCTL_TTS_TMP_DIR, so each wrapper sets
  # the rest itself. `-I` keeps PYTHONPATH and the user's site packages out.
  # The offline settings keep the Hugging Face libraries off the network,
  # because the model is a local folder.
  qwenWorker = pkgs.writeShellApplication {
    name = "qwen-tts-worker";
    text = ''
      export QWEN_TTS_MODEL_DIR=${qwenModel}
      export HF_HUB_OFFLINE=1 TRANSFORMERS_OFFLINE=1
      export HF_HUB_DISABLE_TELEMETRY=1 HF_HUB_DISABLE_PROGRESS_BARS=1
      exec ${lowPriority} ${pythonEnv}/bin/python -I ${./qwen-tts-worker.py} "$@"
    '';
  };

  audioCpp = pkgs.callPackage ../../packages/audio-cpp { };
  kokoroModel = pkgs.callPackage ../../packages/kokoro-tts-model { };

  # The worker needs only Python's standard library, and pythonEnv already
  # brings python3 into the store. The wrapper points the worker at the library,
  # model and eSpeak data in the Nix store. It sets no Hugging Face offline
  # variables.
  #
  # GGML_METAL_TENSOR_DISABLE skips the library's test for a Metal feature. On
  # this Mac the test fails, so the library runs without the feature either way.
  # The failed test would add two warnings to the daemon's log at each start.
  kokoroWorker = pkgs.writeShellApplication {
    name = "kokoro-tts-worker";
    text = ''
      export AUDIOCPP_LIBRARY=${audioCpp}/lib/libaudiocpp.dylib
      export AUDIOCPP_ESPEAK_DATA=${audioCpp}/share/espeak-ng-data
      export KOKORO_TTS_MODEL=${kokoroModel}
      export GGML_METAL_TENSOR_DISABLE=1
      exec ${lowPriority} ${lib.getExe pkgs.python3} -I ${./kokoro-tts-worker.py}
    '';
  };

  # ccctl-say wrapper script (daemon client)
  ccctlSay = pkgs.writeShellApplication {
    name = "ccctl-say";
    runtimeInputs = [
      pkgs.jq
      pkgs.netcat
    ];
    text = ''
      set -euo pipefail

      SOCKET="''${CCCTL_TTS_SOCKET:-$HOME/.claude/ccctl/tts/ttsd.sock}"
      if [[ ! -S "$SOCKET" ]]; then
        echo "Error: speech daemon not running (socket missing)" >&2
        exit 1
      fi

      TEXT="$*"
      if [[ -z "$TEXT" ]]; then
        echo "Usage: ccctl-say <text>" >&2
        exit 1
      fi

      REQUEST=$(jq -nc --arg text "$TEXT" '{v:1,clientId:"cli",type:"speak",text:$text}')
      RESPONSE=$(echo "$REQUEST" | nc -U "$SOCKET" 2>/dev/null || echo '{"ok":false}')
      echo "$RESPONSE" | jq -e '.ok == true' >/dev/null 2>&1 || {
        echo "Error: speech daemon rejected request" >&2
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
  options.mp.ccctlSpeech = {
    enable = lib.mkEnableOption "the Qwen3-TTS and Kokoro voice workers and ccctl-say";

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
      # `ccctl doctor` looks for the worker commands in the per-user profile.
      home.packages = [
        ccctlSay
        qwenWorker
        kokoroWorker
      ];
    })

    (lib.mkIf cfg.daemon.enable {
      assertions = [
        {
          # `env` would read a path with `=` as a variable assignment.
          assertion = lib.hasPrefix "/" cfg.daemon.ccctlPath && !(lib.hasInfix "=" cfg.daemon.ccctlPath);
          message = "mp.ccctlSpeech.daemon.ccctlPath must be an absolute path without `=`.";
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
          # Without this, launchd applies light resource limits and the daemon
          # runs at priority 20, too low to answer every hook within ccctl's
          # 40 ms when the Mac is busy.
          ProcessType = "Interactive";
          KeepAlive.SuccessfulExit = false;
          ThrottleInterval = 10;
          EnvironmentVariables = lib.mkIf cfg.enable {
            CCCTL_TTS_QWEN_WORKER_BIN = lib.getExe qwenWorker;
            CCCTL_TTS_KOKORO_WORKER_BIN = lib.getExe kokoroWorker;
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
