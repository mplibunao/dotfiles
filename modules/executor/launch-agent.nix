# Activation snippets for the Executor LaunchAgent. install puts the plist in
# place as a regular file (../launch-agent-file.nix). load loads the job when
# launchd does not have it, and fails the switch if it cannot be loaded or
# does not start.
#
# A loaded job is never restarted or started here: a restart drops in-flight
# calls and pending browser approvals, so it stays an explicit operator step.
# KeepAlive restarts only failures, so a loaded job whose last exit was clean
# was stopped on purpose and stays stopped; any other loaded job without a
# process is failing and stops the switch.
{ lib }:
let
  launchAgentFile = import ../launch-agent-file.nix { inherit lib; };
in
{
  label,
  plistPath,
  plistSource,
  logDir,
  runtimeExecutable,
}:
{
  # Compares the installed plist with the new one before the copy overwrites
  # it, for load's advice. A changed plist needs bootout and bootstrap:
  # launchd keeps the definition it loaded, and a kickstart starts that old
  # definition. Only the switch that installs the change sees it.
  install = ''
    _executor_plist_changed=""
    if ! cmp -s ${lib.escapeShellArg plistPath} ${lib.escapeShellArg plistSource}; then
      _executor_plist_changed=1
    fi
    ${launchAgentFile.install { inherit plistPath plistSource; }}
  '';

  # Reads _executor_plist_changed, which install set earlier in the same
  # activation script.
  load = ''
    _executor_domain="gui/$(id -u)"
    _executor_target="$_executor_domain/${label}"
    _executor_state=""
    _executor_read_state() {
      _executor_state="$(/bin/launchctl print "$_executor_target" 2>/dev/null || true)"
    }
    # Top-level fields carry one tab of indentation; nested blocks
    # reuse names such as "state".
    _executor_field() {
      printf '%s\n' "$_executor_state" \
        | /usr/bin/awk -F ' = ' -v key="$1" '$1 == "\t" key { print $2; exit }'
    }
    _executor_fail_not_running() {
      echo "mp.executor: ${label} $1 (last exit code: $(_executor_field 'last exit code'))." >&2
      echo "  Service logs: ${logDir}/" >&2
      echo "  After fixing the cause, run: launchctl kickstart -k $_executor_target" >&2
      exit 1
    }
    _executor_print_reload() {
      echo "    launchctl bootout $_executor_target"
      echo "    launchctl bootstrap $_executor_domain ${plistPath}"
    }

    _executor_read_state
    if [ -z "$_executor_state" ]; then
      if [ -n "$DRY_RUN_CMD" ]; then
        echo "would load: launchctl bootstrap $_executor_domain ${plistPath}"
      else
        if ! /bin/launchctl bootstrap "$_executor_domain" ${lib.escapeShellArg plistPath}; then
          echo "mp.executor: launchctl bootstrap failed; the service is not loaded." >&2
          echo "  From MP's logged-in GUI session (not SSH), check and retry:" >&2
          echo "    plutil -lint ${plistPath}" >&2
          echo "    launchctl bootstrap $_executor_domain ${plistPath}" >&2
          exit 1
        fi
        # RunAtLoad spawns at once, so a missing process after the
        # wait means the spawn failed. A PID alone is not proof of a
        # start: a process that exits on startup still has one
        # briefly, and ThrottleInterval keeps launchd from replacing
        # it within the settle window.
        _executor_tries=0
        while _executor_read_state && [ -z "$(_executor_field pid)" ]; do
          _executor_tries=$((_executor_tries + 1))
          if [ "$_executor_tries" -ge 20 ]; then
            _executor_fail_not_running "was loaded but did not start within 10 seconds"
          fi
          sleep 0.5
        done
        _executor_pid="$(_executor_field pid)"
        sleep 3
        _executor_read_state
        if [ "$(_executor_field pid)" != "$_executor_pid" ]; then
          _executor_fail_not_running "started but exited within 3 seconds"
        fi
      fi
    else
      _executor_pid="$(_executor_field pid)"
      if [ -z "$_executor_pid" ]; then
        if [ "$(_executor_field 'last exit code')" = "0" ]; then
          echo "executor: ${label} is loaded but stopped after a clean exit; leaving it stopped."
          if [ -n "$_executor_plist_changed" ]; then
            echo "  Its LaunchAgent definition changed. Start it with:"
            _executor_print_reload
          else
            echo "  Start it with: launchctl kickstart $_executor_target"
          fi
        else
          _executor_fail_not_running "is loaded but not running"
        fi
      else
        _executor_stale=""
        if [ -n "$_executor_plist_changed" ]; then
          _executor_stale="the LaunchAgent definition changed"
        fi
        _executor_cmd="$(/bin/ps -p "$_executor_pid" -o command= 2>/dev/null || true)"
        case "$_executor_cmd" in
          ${lib.escapeShellArg runtimeExecutable}" "*) ;;
          *) _executor_stale="the running service is not this generation's executor" ;;
        esac
        if [ -n "$_executor_stale" ]; then
          echo "executor: restart required, $_executor_stale."
          echo "  Quit Executor clients first, then run:"
          if [ -n "$_executor_plist_changed" ]; then
            _executor_print_reload
          else
            echo "    launchctl kickstart -k $_executor_target"
          fi
        fi
      fi
    fi
  '';
}
