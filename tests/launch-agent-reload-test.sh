#!/usr/bin/env bash
# Runs the LaunchAgent activation snippets against a fake launchctl that
# behaves like launchd: bootstrap copies the plist into a "loaded definition"
# and never looks at the file again. Covers modules/cli-proxy/launch-agent.nix
# (load and reload), modules/launch-agent-file.nix (plist install and
# removal), and modules/executor/launch-agent.nix (a loaded job is left alone).
#
# Needs nix (to render the snippets), awk, cmp, and install. No launchd, no
# network.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

fail() {
  printf 'fail: %s\n' "$1" >&2
  exit 1
}

label="com.test.job"
launch_agents="${tmp}/LaunchAgents"
plist="${launch_agents}/${label}.plist"
logs="${tmp}/logs"
fake_state="${tmp}/launchd"
fake_bin="${tmp}/bin"
calls="${fake_state}/calls"
mkdir -p "$launch_agents" "$logs" "$fake_state" "$fake_bin"
: >"$calls"

cat >"${fake_bin}/launchctl" <<'EOF'
#!/usr/bin/env bash
# Fake launchd. State lives in $FAKE_LAUNCHD.
state="${FAKE_LAUNCHD:?}"
cmd="$1"
shift
printf '%s %s\n' "$cmd" "$*" >>"${state}/calls"
case "$cmd" in
  print)
    [ -f "${state}/definition" ] || exit 113
    if [ -f "${state}/no-pid" ]; then
      # no-pid holds the last exit code. An empty file means the job crashed.
      code="$(cat "${state}/no-pid")"
      printf '\tlast exit code = %s\n' "${code:-1}"
    else
      printf '%s\n' "	pid = $(cat "${state}/pid")"
      printf '%s\n' '	last exit code = 0'
    fi
    ;;
  bootstrap)
    if [ -f "${state}/definition" ]; then
      echo 'Bootstrap failed: 5: Input/output error' >&2
      exit 5
    fi
    cp -L "$2" "${state}/definition"
    rm -f "${state}/no-pid"
    echo $(($(cat "${state}/pid" 2>/dev/null || echo 100) + 1)) >"${state}/pid"
    ;;
  bootout)
    rm -f "${state}/definition"
    ;;
  kickstart) ;;
  *) exit 64 ;;
esac
EOF
cat >"${fake_bin}/sleep" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
# The Executor snippet reads the running command with ps. Every PID runs
# this generation's executor, so only a definition change makes it stale.
cat >"${fake_bin}/ps" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' '/fake/executor daemon run'
EOF
chmod +x "${fake_bin}/launchctl" "${fake_bin}/sleep" "${fake_bin}/ps"

nix_render() {
  # $1: Nix expression with lib, agentFile, loadAgent, and executorAgent in
  # scope. Prints its string value. Nix's stderr is shown only on failure.
  nix eval --impure --raw --expr "
    let
      lib = (builtins.getFlake \"git+file://${repo_root}\").inputs.nixpkgs.lib;
      agentFile = import ${repo_root}/modules/launch-agent-file.nix { inherit lib; };
      loadAgent = import ${repo_root}/modules/cli-proxy/launch-agent.nix { inherit lib; };
      executorAgent = import ${repo_root}/modules/executor/launch-agent.nix { inherit lib; };
    in
    $1
  " 2>"${tmp}/render-err" || {
    cat "${tmp}/render-err" >&2
    fail "nix eval could not render: $1"
  }
}

# prepare EXPR: reset the call log and write the snippet EXPR renders, with
# the fake tools substituted. Any failure stops the harness, so no case runs
# an old or partial snippet.
prepare() {
  local rendered
  : >"$calls"
  # nix_render runs in a command substitution, so its fail only ends that
  # subshell.
  rendered="$(nix_render "$1")" || exit 1
  printf '%s\n' "$rendered" |
    sed -e "s#/bin/launchctl#${fake_bin}/launchctl#g" \
      -e "s#/usr/bin/awk#awk#g" \
      -e "s#/bin/ps #${fake_bin}/ps #g" >"${tmp}/snippet.sh" ||
    fail "could not write the activation snippet"
}

# run_switch [DRY_RUN_CMD]: run the prepared snippet with the shell options
# Home Manager's activation script sets. The caller decides where its stdout
# and stderr go.
run_switch() {
  PATH="${fake_bin}:${PATH}" FAKE_LAUNCHD="$fake_state" DRY_RUN_CMD="${1:-}" \
    bash -euo pipefail "${tmp}/snippet.sh"
}

install_plist() {
  # $1: version label. Write the store-side plist for a new "generation".
  printf '<plist>%s</plist>\n' "$1" >"${tmp}/plist-$1"
}

# prepare_switch VERSION: the CLIProxyAPI install and load entries for plist
# VERSION, in activation order.
prepare_switch() {
  prepare "agentFile.install {
    plistPath = \"${plist}\";
    plistSource = \"${tmp}/plist-$1\";
  } + loadAgent \"t\" {
    label = \"${label}\";
    plistPath = \"${plist}\";
    plistSource = \"${tmp}/plist-$1\";
    logDir = \"${logs}\";
  }"
}

# switch VERSION [DRY_RUN_CMD]: one activation run with plist VERSION.
switch() {
  prepare_switch "$1"
  run_switch "${2:-}"
}

loaded_version() { sed -n 's#<plist>\(.*\)</plist>#\1#p' "${fake_state}/definition"; }
call_count() { grep -c "^$1 " "$calls" || true; }
job_changes() { grep -cE '^(bootout|bootstrap|kickstart) ' "$calls" || true; }

# 1. First switch from a generation that linked the plist into the store. The
#    switch replaces the link with a regular mode-0444 copy without writing
#    through it, then bootstraps the job, which isn't loaded yet, from that
#    copy.
printf '<plist>legacy</plist>\n' >"${tmp}/legacy.plist"
ln -s "${tmp}/legacy.plist" "$plist"
install_plist v1
switch v1 >/dev/null
[[ -f "$plist" && ! -L "$plist" ]] || fail "the store link was not replaced by a regular file"
[[ "$(ls -l "$plist" | cut -c1-10)" == "-r--r--r--" ]] || fail "the installed plist is not mode 0444"
cmp -s "$plist" "${tmp}/plist-v1" || fail "the installed plist is not a copy of the source"
[[ "$(cat "${tmp}/legacy.plist")" == "<plist>legacy</plist>" ]] || fail "the install wrote through the old link"
[[ "$(loaded_version)" == "v1" ]] || fail "first switch did not load v1"
[[ "$(call_count bootstrap)" == 1 ]] || fail "first switch should bootstrap once"
[[ "$(call_count bootout)" == 0 ]] || fail "first switch should not bootout"

# 2. Same plist again: nothing is touched.
switch v1 >/dev/null
[[ "$(call_count bootstrap)" == 0 && "$(call_count bootout)" == 0 ]] ||
  fail "unchanged plist must not reload the job"

# 3. Plist changes (new env vars, new Bun path, ...): the job must pick it up.
install_plist v2
switch v2 >"${tmp}/out"
[[ "$(loaded_version)" == "v2" ]] || fail "launchd still holds the old definition after a plist change"
[[ "$(call_count bootout)" == 1 && "$(call_count bootstrap)" == 1 ]] ||
  fail "plist change should bootout and bootstrap once"
grep -q 'reloading it' "${tmp}/out" || fail "reload was not announced"

# 4. The change is applied once. A second switch is a no-op.
switch v2 >/dev/null
[[ "$(call_count bootstrap)" == 0 && "$(call_count bootout)" == 0 ]] ||
  fail "applied plist change was reloaded again"

# 5. Dry run reports the reload and changes nothing.
install_plist v3
switch v3 echo >"${tmp}/out"
grep -q '^would reload:' "${tmp}/out" || fail "dry run did not report the reload"
[[ "$(loaded_version)" == "v2" ]] || fail "dry run changed the loaded definition"
[[ "$(call_count bootout)" == 0 && "$(call_count bootstrap)" == 0 ]] || fail "dry run called launchctl"
cmp -s "$plist" "${tmp}/plist-v2" || fail "dry run replaced the installed plist"

# 6. A loaded job with no record of what it was loaded from is reloaded, so a
#    definition applied by an older, non-reloading switch gets replaced.
rm -f "${logs}/${label}.loaded-plist"
switch v3 >/dev/null
[[ "$(loaded_version)" == "v3" ]] || fail "job with an unknown definition was not reloaded"

# 7. Same plist, but the job is not running: the switch fails and keeps the job.
touch "${fake_state}/no-pid"
# Prepare outside the `if`, where errexit is off, and capture stderr for the
# run only, so a render failure cannot pass for the expected error.
prepare_switch v3
if run_switch >/dev/null 2>"${tmp}/err"; then
  fail "a loaded job that is not running should fail the switch"
fi
grep -q 'loaded but not running' "${tmp}/err" || fail "missing not-running message"
[[ "$(call_count bootout)" == 0 ]] || fail "a crashed job with an unchanged plist should not be reloaded"

# 8. A plist change on a crash-looping job reloads it instead of failing.
install_plist v4
touch "${fake_state}/no-pid"
switch v4 >/dev/null
[[ "$(loaded_version)" == "v4" ]] || fail "plist change did not reload the crash-looping job"

# 9. The rendered plist runs the program behind the /nix/store guard with
#    exec, and quotes each original argument as one word.
rendered_plist="$(nix_render "agentFile.plistText {
  Label = \"${label}\";
  ProgramArguments = [ \"/opt/prog\" \"a b\" ];
}")" || exit 1
# sed drops leading whitespace, so the comparison checks only the array's
# entries and their order.
program_arguments="$(printf '%s\n' "$rendered_plist" |
  sed -n '/<key>ProgramArguments<\/key>/,/<\/array>/p' | sed 's/^[[:space:]]*//')"
[[ "$program_arguments" == '<key>ProgramArguments</key>
<array>
<string>/bin/sh</string>
<string>-c</string>
<string>/bin/wait4path /nix/store &amp;&amp; exec /opt/prog &apos;a b&apos;</string>
</array>' ]] || fail "ProgramArguments is not the guarded, quoted command"

# 10. A disabled module's dry run reports the unload and removal but doesn't
#     unload the job or remove the plist. The job from case 8 is loaded and
#     its plist installed.
prepare "agentFile.unloadAndRemove { label = \"${label}\"; plistPath = \"${plist}\"; }"
run_switch echo >"${tmp}/out"
grep -q '^would unload:' "${tmp}/out" || fail "dry run did not report the unload"
grep -q '^would remove:' "${tmp}/out" || fail "dry run did not report the removal"
[[ -f "$plist" && -f "${fake_state}/definition" ]] || fail "dry run removed the plist or unloaded the job"
[[ "$(job_changes)" == 0 ]] || fail "dry run called launchctl"

# 11. A disabled module's switch unloads the job and removes its plist.
run_switch >/dev/null
[[ ! -e "$plist" && ! -L "$plist" ]] || fail "the plist is still there after disable"
[[ ! -f "${fake_state}/definition" ]] || fail "the job is still loaded after disable"

# Executor on the first switch from the generation that linked the plist into
# the store: launchd holds that generation's definition, and Home Manager's
# linkGeneration has already removed the link.
load_legacy_executor() {
  # $1: running, or stopped after a clean exit.
  rm -f "${fake_state}/definition" "${fake_state}/no-pid" "$plist"
  cp "${tmp}/legacy.plist" "${fake_state}/definition"
  echo 500 >"${fake_state}/pid"
  if [ "$1" = stopped ]; then printf '0\n' >"${fake_state}/no-pid"; fi
  : >"$calls"
}
install_plist e1
prepare "let executor = executorAgent {
  label = \"${label}\";
  plistPath = \"${plist}\";
  plistSource = \"${tmp}/plist-e1\";
  logDir = \"${logs}\";
  runtimeExecutable = \"/fake/executor\";
}; in executor.install + executor.load"

# 12. A running Executor is not booted out, bootstrapped, or kickstarted; its
#     plist is installed for the next login, and the changed definition gets
#     the manual reload advice.
load_legacy_executor running
run_switch >"${tmp}/out" || fail "the switch failed with a running Executor"
[[ "$(job_changes)" == 0 ]] || fail "the switch restarted a running Executor"
[[ -f "$plist" && ! -L "$plist" ]] || fail "the switch did not install the Executor plist"
grep -q 'launchctl bootout' "${tmp}/out" || fail "the changed definition got no reload advice"

# 13. A cleanly stopped Executor stays stopped.
load_legacy_executor stopped
run_switch >"${tmp}/out" || fail "the switch failed with a cleanly stopped Executor"
[[ "$(job_changes)" == 0 ]] || fail "the switch started a cleanly stopped Executor"

printf 'ok\n'
