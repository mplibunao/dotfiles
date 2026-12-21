# Plist rendering, installation, and removal shared by the LaunchAgents whose
# modules load the job themselves: CLIProxyAPI, its dashboard, and Executor.
#
# launchd reads ~/Library/LaunchAgents at login, which can be before the
# /nix/store volume is mounted. A plist there has to be a regular file outside
# the store. The job's program also has to wait for the store before it runs.
# Home Manager's launchd.agents does both, but its setupLaunchAgents also
# reloads a job whose plist changed, which would restart Executor. Each
# module's own activation snippet decides when its job loads. This file
# renders, installs, and removes the plist.
{ lib }:
let
  shellPath = lib.escapeShellArg;
in
{
  # The plist text for plistAttrs, with ProgramArguments run through the same
  # wait4path guard Home Manager's launchd.agents uses. exec keeps the job's
  # PID the service's own, which the startup checks read. Rendered with XML
  # escaping, because launchd silently skips a malformed plist at login.
  plistText =
    plistAttrs:
    lib.generators.toPlist { escape = true; } (
      plistAttrs
      // {
        ProgramArguments = [
          "/bin/sh"
          "-c"
          "/bin/wait4path /nix/store && exec ${lib.escapeShellArgs plistAttrs.ProgramArguments}"
        ];
      }
    );

  # Activation snippet: puts a mode-0444 copy of plistSource at plistPath. It
  # replaces whatever is there, including the store link an older generation
  # made, and never follows a link. Run it as its own entry between
  # linkGeneration, which removes that older link, and onFilesChange. Every
  # plist is then in place before any loader can fail the switch.
  install =
    { plistPath, plistSource }:
    ''
      if [ -L ${shellPath plistPath} ] || ! cmp -s ${shellPath plistSource} ${shellPath plistPath}; then
        if [ -n "$DRY_RUN_CMD" ]; then
          echo "would install: ${plistPath} as a regular copy of ${plistSource}"
        else
          mkdir -p ${shellPath (builtins.dirOf plistPath)}
          rm -f ${shellPath plistPath}
          install -m 0444 ${shellPath plistSource} ${shellPath plistPath}
        fi
      fi
    '';

  # Activation snippet for a disabled module: unloads the job if launchd has
  # it, then removes the plist. Deleting the plist alone leaves the job loaded.
  unloadAndRemove =
    { label, plistPath }:
    ''
      if /bin/launchctl print "gui/$(id -u)/${label}" >/dev/null 2>&1; then
        if [ -n "$DRY_RUN_CMD" ]; then
          echo "would unload: launchctl bootout gui/$(id -u)/${label}"
        elif ! /bin/launchctl bootout "gui/$(id -u)/${label}"; then
          echo "${label}: launchctl bootout failed; the job is still loaded." >&2
          exit 1
        fi
      fi
      if [ -e ${shellPath plistPath} ] || [ -L ${shellPath plistPath} ]; then
        if [ -n "$DRY_RUN_CMD" ]; then
          echo "would remove: ${plistPath}"
        else
          rm -f ${shellPath plistPath}
        fi
      fi
    '';
}
