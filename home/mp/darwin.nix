{ hunk, ... }:

{
  imports = [
    hunk.homeManagerModules.default
    ./common.nix
    ./package-tiers/tier1.nix
    ./package-tiers/tier2.nix
    ../../modules/fish
    ../../modules/git
    ../../modules/starship
    ../../modules/neovim
    ../../modules/kitty
    ../../modules/node
    ../../modules/llm-tools
    ../../modules/direnv
    ../../modules/bat
    ../../modules/nix-ops-tools
    ../../modules/whisper-model
    ../../modules/karabiner
    ../../modules/aerospace
    ../../modules/ssh
    ../../modules/ccctl-speech
    ../../modules/cloudflared
    ../../modules/executor
    ../../modules/cli-proxy/api.nix
    ../../modules/cli-proxy/dashboard.nix
    ../../modules/vale
    ../../modules/codexbar
    ../../modules/tinycast
    ../../modules/surf
  ];

  # macOS-specific Home Manager configuration

  programs.hunk = {
    enable = true;
    settings = {
      # Prefer readable prose diffs in normal review flows.
      wrap_lines = true;
      theme = "catppuccin-mocha";
      agent_notes = true;
      # Auto-refresh can overwhelm large agent-authored diffs; opt in with hd --watch.
      watch = false;
      line_numbers = true;
    };
  };

  mp = {
    ccctlSpeech = {
      # The model voices, Qwen3-TTS and Kokoro, with `say` as the daemon's
      # fallback.
      enable = true;

      # The ccctl speech daemon starts at login.
      daemon.enable = true;
    };

    # Cloudflare named tunnel config (manual run lifecycle)
    cloudflared.enable = true;

    # Executor: the MCP gateway service every client's `executor mcp` bridges to
    executor.enable = true;

    # CLIProxyAPI on 127.0.0.1:8317. The usage dashboard listens on 8788.
    # See docs/architecture/runbooks/cli-proxy-api.md.
    cliProxyApi.enable = true;
    # The live dashboard runs from its own checkout of main and reads its
    # feature switches, such as soonest-reset routing, from that checkout's
    # config/production.env.
    cliProxyDashboard.enable = true;

    # CodexBar counts RepoPrompt CE's Codex sessions (see ADR-022)
    codexbar.enable = true;
  };
}
