# Troubleshooting

Common issues and how to resolve them. A fix that ends in `darwin-rebuild switch` still needs my approval, as [`AGENTS.md`](../../AGENTS.md) says.

---

## Quick Diagnosis Flowchart

```
Problem occurred
       │
       ▼
┌──────────────────┐     ┌──────────────────┐
│ After rebuild?   │ Yes │ Roll back first  │
│                  │────▶│                  │
└────────┬─────────┘     └──────────────────┘
         │ No
         ▼
┌──────────────────┐     ┌──────────────────┐
│ Nix command      │ Yes │ Check PATH,      │
│ not found?       │────▶│ shell init       │
└────────┬─────────┘     └──────────────────┘
         │ No
         ▼
┌──────────────────┐     ┌──────────────────┐
│ Evaluation       │ Yes │ Check syntax,    │
│ error?           │────▶│ imports, types   │
└────────┬─────────┘     └──────────────────┘
         │ No
         ▼
┌──────────────────┐     ┌──────────────────┐
│ Build error?     │ Yes │ Check package    │
│                  │────▶│ availability     │
└────────┬─────────┘     └──────────────────┘
         │ No
         ▼
┌──────────────────┐     ┌──────────────────┐
│ Activation       │ Yes │ Check collisions │
│ error?           │────▶│ or permissions   │
└──────────────────┘     └──────────────────┘
```

---

## Evaluation Errors

### "undefined variable"

**Error:**
```
error: undefined variable 'pkgs'
```

**Cause:** Function argument missing or misspelled.

**Solution:**
```nix
# Wrong
{ config, ... }:
{
  home.packages = [ pkgs.git ];  # pkgs not in scope
}

# Right
{ config, pkgs, ... }:
{
  home.packages = [ pkgs.git ];
}
```

### "attribute missing"

**Error:**
```
error: attribute 'nonexistent' missing
```

**Cause:** Package doesn't exist in nixpkgs or typo in name.

**Solution:**
```bash
# Search for correct package name
nix search nixpkgs#<partial-name>
```

### "infinite recursion"

**Error:**
```
error: infinite recursion encountered
```

**Cause:** Circular dependency in configuration.

**Solution:** Check for self-referential definitions or `rec` patterns. Avoid `rec { }` in favor of `let ... in`.

### "option does not exist"

**Error:**
```
error: The option 'programs.foo.bar' does not exist
```

**Cause:** Option removed, renamed, or in wrong module.

**Solution:**
1. Check if option exists in your Home Manager version
2. Search options: `man home-configuration.nix | grep -i foo`
3. Check release notes for changes

---

## Build Errors

### "hash mismatch"

**Error:**
```
error: hash mismatch in fixed-output derivation
```

**Cause:** Nix fetched or built something whose hash differs from the hash recorded for it. `nix flake update` moves only the revisions and hashes of the flake inputs in `flake.lock`. It doesn't change a hash written in a package expression, and it also upgrades every other input, so it isn't a general fix.

**Solution:** Find the failing derivation or input in the error, then use the matching row:

| Failing derivation or message | File that declares the expected hash | Procedure |
|---|---|---|
| The CLIProxyAPI release archive (`cli-proxy-api`) | `sources.<system>.hash` in [`packages/cli-proxy-api/default.nix`](../../packages/cli-proxy-api/default.nix) | [Upgrade CLIProxyAPI](runbooks/cli-proxy-api.md#upgrade-cliproxyapi) |
| `opencode-node_modules` | `nodeModulesHashes` in [`packages/opencode/default.nix`](../../packages/opencode/default.nix) | [OpenCode upgrade](runbooks/opencode-repoprompt.md#opencode-upgrade) |
| `NAR hash mismatch in input '...'` | The input's node in [`flake.lock`](../../flake.lock) | [Update single input](operations.md#update-single-input), only if you mean to change that input |
| Any other derivation | The expression that declares the `specified:` hash; search the repository for that hash or the derivation name | The doc for the module or package that declares it, if there is one |

A mismatch you didn't cause by editing a version or tag means the upstream content changed. Find out why before you copy the `got:` hash into the file.

### "builder failed"

**Error:**
```
error: builder for '/nix/store/...' failed with exit code 1
```

**Solution:**
```bash
# View full build log
nix log /nix/store/<derivation-path>
```

Common causes:
- Missing build dependencies
- Incompatible versions
- Platform-specific issues

### "not available for aarch64-darwin"

**Error:**
```
error: Package 'foo' is not available on the requested hostPlatform
```

**Cause:** Package only supports Linux or Intel Mac, or the host's `nixpkgs.hostPlatform` doesn't match the machine ([Hosts](hosts.md#adding-a-host)).

**Solution:**
- Find alternative package
- Check if there's a Darwin-compatible version
- Remove package from Darwin config

---

## Activation Errors

### "file is in the way"

`hosts/m5-mbp/configuration.nix` sets `home-manager.backupFileExtension = "backup"`. When a regular file sits where Home Manager wants to put its own, activation moves it to `<file>.backup` and prints a warning:

```
Existing file '/Users/mp/.config/git/config' is in the way of '/nix/store/...', will be moved to '/Users/mp/.config/git/config.backup'
```

For an ordinary mapping, activation stops only in two cases:

- **The backup name is taken.** `Existing file '<file>.backup' would be clobbered by backing up '<file>'` means an earlier activation already left a backup there. Compare it with the current file, keep anything from it you still need, then move it to a name nothing uses:

  ```bash
  mv -n ~/.config/git/config.backup ~/.config/git/config.backup-$(date +%Y%m%d-%H%M%S)
  ```

- **The file is a symlink Home Manager doesn't own.** `Existing file '<file>' would be clobbered` means Home Manager won't move a link. Check where it points with `readlink`, then move the link aside the same way, under a name that doesn't exist yet.

Then run the switch again. Once it succeeds, compare Home Manager's file with the backup, carry any missing settings into the module, and delete the backup. Don't set `force = true` on the mapping to get past a collision.

Two kinds of mapping skip this procedure:

- Mappings with `force = true` skip the collision check. [Forced Mappings](dotfiles-mapping.md#forced-mappings) lists the paths and says what activation does with whatever occupies them.
- `modules/whisper-model/default.nix` checks the Whisper model's cache path before Home Manager's collision check and refuses an occupied path or an unexpected symlink. Moving or removing that path needs its own approval; the module's error message says which path.

One backup collision to expect is a rollback to a generation that maps the `com.mp.cli-proxy-api`, `com.mp.cli-proxy-dashboard`, and `com.mp.executor` plists with `home.file`, as links into the store. The generations built just before `modules/launch-agent-file.nix` was added did. Home Manager moves the regular plists in `~/Library/LaunchAgents` to `<label>.plist.backup` to make room for those links. After you switch forward again, a second rollback to that generation stops on the taken backup name until you move those backups aside with the `mv -n` command from the first case.

### "permission denied"

**Error:**
```
error: cannot create symlink '...': Permission denied
```

**Cause:** File or directory has wrong permissions.

**Solution:**
```bash
# Check ownership of the path in the error
ls -la <path from the error>

# Fix ownership of that path if needed
sudo chown -R $USER:staff <path from the error>
```

---

## Shell/PATH Issues

### "nix: command not found"

**Cause:** Nix not initialized in shell.

**Solution:**
```bash
# For Fish
if test -e '/nix/var/nix/profiles/default/etc/profile.d/nix-daemon.fish'
    source '/nix/var/nix/profiles/default/etc/profile.d/nix-daemon.fish'
end

# For Bash/Zsh
if [ -e '/nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh' ]; then
    . '/nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh'
fi
```

### "darwin-rebuild: command not found"

**Cause:** nix-darwin not installed or not in PATH.

**Solution:** Use the `nix run` fallback under [If darwin-rebuild Broken](#if-darwin-rebuild-broken).

### Environment variables not set

**Cause:** Home Manager session vars not sourced. `programs.fish` sources them for Fish, so this affects other shells.

**Solution:** Add to shell config:
```bash
# If useUserPackages = true
source "/etc/profiles/per-user/$USER/etc/profile.d/hm-session-vars.sh"

# If useUserPackages = false
source "$HOME/.nix-profile/etc/profile.d/hm-session-vars.sh"
```

---

## Flake Issues

### "is not tracked by Git" for new files

**Error:**
```
error: Path 'newfile.nix' in the repository "/Users/mp/Projects/personal/dotfiles" is not tracked by Git.
```

Older Nix versions, such as 2.24, print `path '/nix/store/...-source/newfile.nix' does not exist` for the same cause.

**Cause:** File not tracked by git (flakes ignore untracked files).

**Solution:**
```bash
git add path/to/newfile.nix
nix flake check
```

### "flake.lock out of date"

**Error:**
```
warning: updating lock file 'flake.lock'
```

**Solution:** This is usually fine. Commit the updated lock file:
```bash
git add flake.lock
git commit -m "chore: update flake.lock"
```

### "input not found"

**Error:**
```
error: cannot find flake 'github:...'
```

**Cause:** Network issue or invalid flake reference.

**Solution:**
- Check internet connection
- Verify the repository/branch exists
- Try `nix flake update`

---

## macOS-Specific Issues

### After macOS Update

macOS updates can overwrite shell config.

**Symptom:** Nix not in PATH after reboot.

**Solution:** Re-add to `/etc/zshrc`:
```bash
if [ -e '/nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh' ]; then
    . '/nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh'
fi
```

### A LaunchAgent is missing after a reboot

**Symptom:** After login, `com.mp.cli-proxy-api`, `com.mp.cli-proxy-dashboard`, or `com.mp.executor` isn't running. With the Claude route on, a missing proxy stops every new proxied Claude Code request ([If the proxy is down](runbooks/cli-proxy-api.md#if-the-proxy-is-down)).

**Check**, in the logged-in GUI session (not SSH):
```bash
launchctl list | grep com.mp
ls -l ~/Library/LaunchAgents/com.mp.{cli-proxy-api,cli-proxy-dashboard,executor}.plist
```

The first command lists the jobs launchd has loaded. A running job has a process ID in the first column, and a label missing from the list isn't loaded. `com.mp.cli-proxy-env` runs once at login and shows `-` there, which is normal. The second command lists the three plists by name. A missing one prints `No such file or directory`, and each present one should be a regular file with mode `-r--r--r--`. An arrow (`->`) means the plist is a link, which [LaunchAgent plists](dotfiles-mapping.md#launchagent-plists) says can fail to load at login.

**Solution:** If a plist is missing, a switch installs it as a regular file. The same switch loads the job when launchd doesn't have it. If the plist exists, bootstrap the job when its label is missing from the list. This example loads Executor:

```bash
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.mp.executor.plist
```

When `bootstrap` fails, `plutil -lint` on the plist says whether the plist is malformed. The next switch replaces a linked plist with a regular file.

A label listed with `-` is loaded but has no process, and launchd rejects a second `bootstrap` for it. Read its logs under `~/.local/state/` (`cli-proxy-api`, `cli-proxy-dashboard`, or `executor`) instead. Executor stays stopped after a clean exit, so `-` can be normal for it.

### Gatekeeper Blocking

**Symptom:** "cannot be opened because the developer cannot be verified"

**Solution:**
```bash
# Remove quarantine attribute
xattr -d com.apple.quarantine /path/to/binary
```

### Determinate Nix Issues

**Upgrade:**
```bash
sudo determinate-nixd upgrade
```

CI pins the same version, so follow the [upgrade order](overview.md#determinate-nix-installation-layer).

**FlakeHub login status:**
```bash
sudo determinate-nixd status
```

---

## Database Issues

### "database disk image is malformed"

**Cause:** Nix database corruption.

**Solution:** Check the database and repair it as [Storage](storage.md#if-store-becomes-corrupted) describes.

### "current Nix store schema is version X, but I only support Y"

**Cause:** Nix version mismatch.

**Solution:** Follow [the schema version procedure](storage.md#if-nix-reports-a-store-schema-version-mismatch) in Storage. The database isn't damaged, so the malformed-database repair doesn't apply.

---

## Cache Issues

### Slow Downloads

**Cause:** Binary cache not responding.

**Solution:**
```bash
# Skip cache temporarily
nix build --option substitute false .#<package>
```

### "querying path in database" slow

**Cause:** Negative cache hit.

**Solution:**
```bash
# Clear negative cache
nix build --option narinfo-cache-negative-ttl 0 .#<package>
```

---

## Recovery Procedures

### Complete Rollback

```bash
# 1. Roll back darwin
sudo darwin-rebuild switch --rollback

# 2. Verify working
which nix darwin-rebuild
```

### If darwin-rebuild Broken

This also covers a missing `darwin-rebuild`. Run the switch through `nix run`, which takes `darwin-rebuild` from the nix-darwin flake instead of the installed copy:

```bash
sudo nix run nix-darwin#darwin-rebuild -- switch --flake .#m5-mbp
```

This is a switch, so it needs `sudo` and my approval, and it runs as [level 4 of the command ladder](command-ladder.md#level-4-apply) describes, with `nix run nix-darwin#darwin-rebuild --` in place of `darwin-rebuild`. On a Mac that has never had nix-darwin, [Phase 5 of the bootstrap runbook](../../.claude/skills/bootstrap/references/bootstrap-runbook.md#phase-5-bootstrap-flake) builds first with `nix run`, then gives the first switch.

### If Nix Broken

Reinstall Determinate Nix:
```bash
# Uninstall
/nix/nix-installer uninstall

# Reinstall
curl --proto '=https' --tlsv1.2 -sSf -L https://install.determinate.systems/nix | \
  sh -s -- install --determinate
```

---

## Real Issues Encountered

These are actual issues hit during this migration, for reference.

### Fish Abbreviations Not Loading

**Symptom:** Only ~16 abbreviations available instead of 80+.

**Root Cause:** Partial migration - only a subset of abbreviations were ported from `setup-abbreviations.fish` to `shellAbbrs` in `modules/fish/default.nix`.

**Solution:** Port remaining abbreviations to `programs.fish.shellAbbrs` in `modules/fish/default.nix`.

**Lesson:** When migrating shell config, verify all abbreviations/aliases are ported, not just a sample.

### Auto-ls on cd Missing

**Symptom:** Changing directories no longer lists contents automatically.

**Root Cause:** `conf.d/30-auto-ls.fish` was not ported to Nix. The `__auto_ls` function and `--on-variable PWD` hook were missing.

**Solution:** Add to `interactiveShellInit` in `modules/fish/default.nix`:
```nix
interactiveShellInit = '''
  function __auto_ls --on-variable PWD
    if status is-interactive
      ls
    end
  end
''';
```

**Lesson:** Check all `conf.d/*.fish` files are ported, not just `config.fish`.

### interactiveShellInit Collision

**Symptom:** Only one module's shell init runs; others silently ignored.

**Root Cause:** Multiple modules (`modules/fish/default.nix` and `modules/node/default.nix`) set `programs.fish.interactiveShellInit` without ordering. Last writer wins.

**Solution:** Use `lib.mkAfter` in non-primary modules:
```nix
# In modules/node/default.nix
programs.fish.interactiveShellInit = lib.mkAfter '''
  # pnpm completion helpers - run after the modules/fish init (mise activate)
  function __mp_refresh_pnpm_completion; ...; end
''';
```

**Lesson:** When multiple modules touch the same option, use `lib.mkBefore`/`lib.mkAfter` for ordering.

### Kitty Font Not Found

**Symptom:** `[0.081] The font FiraCode Nerd Font was not found, falling back to Menlo`

**Root Cause:** Font family name mismatch. Kitty needs exact name `FiraCode Nerd Font Mono`, not `FiraCode Nerd Font`.

**Diagnosis:**
```bash
# macOS sees the font
system_profiler SPFontsDataType | grep -i fira

# Kitty lists available fonts (run inside Kitty)
kitty +list-fonts | grep -i fira
```

**Solution:** Use exact font name in `modules/kitty/default.nix`:
```nix
font = {
  name = "FiraCode Nerd Font Mono";  # Not "FiraCode Nerd Font"
  size = 12.0;
};
```

**Lesson:** Nerd Fonts have multiple variants (Mono, Propo, regular). Check `kitty +list-fonts` for exact name.

---

## Getting Help

### Useful Commands

```bash
# Show detailed error
nix build --show-trace .#<package>

# Check flake structure
nix flake show

# Evaluate specific attribute
nix eval .#darwinConfigurations.<hostname>.config.system.stateVersion
```

### Resources

- [nix.dev Troubleshooting](https://nix.dev/guides/troubleshooting)
- [Home Manager Manual](https://nix-community.github.io/home-manager/)
- [nix-darwin Manual](https://nix-darwin.github.io/nix-darwin/manual/)
- [NixOS Discourse](https://discourse.nixos.org/)
