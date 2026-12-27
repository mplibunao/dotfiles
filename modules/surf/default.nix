# Lets Surf record web pages
#
# `surf video.start` runs ffmpeg, which it finds through PATH. Chrome starts
# Surf's native host with launchd's PATH, which has no ffmpeg, so recording
# fails with `ffmpeg_missing`. Surf's installer writes the command that starts
# the host into its launcher, and `SURF_NODE_PATH` chooses that command.
# `surf-host-node` puts ffmpeg on PATH and runs mise's Node shim, so the host
# still follows the global Node that `mise use -g` sets. The Surf runbook,
# docs/architecture/runbooks/surf-cli.md, registers it.
{ config, pkgs, ... }:

{
  home.packages = [
    (pkgs.writeShellApplication {
      name = "surf-host-node";
      runtimeInputs = [ pkgs.ffmpeg ];
      text = ''
        exec "${config.home.homeDirectory}/.local/share/mise/shims/node" "$@"
      '';
    })
  ];
}
