# Operations: Update and Rollback

Procedures for updating flake inputs, reviewing Homebrew and pinned packages, applying changes, and rolling back. Every `darwin-rebuild switch` below, including a rollback, changes the live system and needs my approval ([`AGENTS.md`](../../AGENTS.md)). The [command ladder](command-ladder.md) covers the checks before it.

---

## Quick Reference

| Operation | Command |
|-----------|---------|
| Check current state | `darwin-rebuild --list-generations` |
| Update flake inputs | `nix flake update` |
| Check, build, or apply a change | [Command ladder](command-ladder.md) |
| Rollback | `sudo darwin-rebuild switch --rollback` |
| Rollback to specific | `sudo darwin-rebuild switch --switch-generation N` |

---

## Update Workflow

### Step 1: Get the Update

[`renovate.json`](../../renovate.json) has Renovate open a pull request at the start of each month, on the branch `renovate/lock-file-maintenance`, that refreshes every input in `flake.lock`. When there is none, make the update on a branch in a worktree, commit it, and open a pull request:

```bash
nix flake update
git commit -m "chore: update flake inputs" flake.lock
```

### Step 2: Review Changes

Check what changed:

```bash
git diff origin/main...HEAD -- flake.lock
```

Key things to look for:
- nixpkgs revision change (major updates)
- home-manager version change
- nix-darwin version change
- the `opencode` entry ([OpenCode tag updates](#opencode-tag-updates))

`flake.lock` doesn't cover everything, so do the [Homebrew review](#homebrew-review) and the [pinned package review](#pinned-package-review) as well.

### Step 3: Build and Test

Run the [command ladder](command-ladder.md) through the build.

### Step 4: Apply

Apply only after approval, with the [level 4 command](command-ladder.md#level-4-apply), [from the update's branch](command-ladder.md#switching-from-a-branch).

### Step 5: Merge

Merge as [`AGENTS.md`](../../AGENTS.md#rules) allows.

---

## Homebrew Review

Homebrew packages aren't in `flake.lock`, and activation never upgrades them, because [`homebrew.nix`](../../hosts/m5-mbp/homebrew.nix) sets `autoUpdate` and `upgrade` to `false`. List what needs review, from the root of the checkout whose `homebrew.nix` you review:

```bash
scripts/nix-ops homebrew-review --host m5-mbp --refresh --nix-root "$PWD"
```

The path runs that checkout's copy of the script. The `nix-ops` on the `PATH` is the live checkout's copy, which can be on another branch. `--nix-root "$PWD"` makes it evaluate that checkout's flake, in a clone as well. `--refresh` runs `brew update` first. That updates Homebrew itself and its tap clones, and it migrates an installed package that Homebrew renamed. It upgrades no package. Report a migration that it prints. If the command exits with an error, treat its lists as incomplete, because the output stops at the failure.

- **Declared but not installed:** report each one.
- **Update available:** report each row as an upgrade candidate. For CodexBar, run its [version checks](runbooks/codexbar.md#checking-versions-and-the-config) first.
- **Third-party packages:** for a row marked `recipe changed`, read the log and the diff of its range, which [ADR-016](../decisions/016-homebrew-formulae-for-third-party-tap-tools.md) requires after a tap update. Check the source URL, the checksum, the dependencies, and the install hooks, and link the release notes. A row whose result ends in `review manually` couldn't be compared, so read its recipe by hand.

  ```bash
  git -C "$(brew --repo <tap>)" log --date=short --format='%h %an %ad %s' <range> -- <recipe file>
  git -C "$(brew --repo <tap>)" diff <range> -- <recipe file>
  ```

- **Self-updating apps:** these casks are left out of the update list. An app can be newer than its Homebrew receipt, and an upgrade from older tap metadata can replace it. Compare the app, receipt, and available versions. Recommend an upgrade only when the available version is newer than the app, and follow the app's own procedure where it has one. An app version of `unknown` means the command couldn't read it. Read it from the app yourself, and report the app when you can't.

Leave `repoprompt/repoprompt-ce/repoprompt-ce` out of the recommendations. The installed RepoPrompt CE is my own build, and the cask's version says nothing about it.

After I approve a package, upgrade it by name with `HOMEBREW_NO_AUTO_UPDATE=1 brew upgrade [--cask] <name>`. The variable stops the upgrade from pulling newer metadata first. Run it with `--dry-run` first to see what else it would upgrade, and run the review again if Homebrew was refreshed after the report. A third-party package then gets the checks in [Supply-chain verification](gui-apps.md#supply-chain-verification-third-party-taps). Rolling back the Darwin generation doesn't restore a Homebrew version.

A cask that installs with a macOS package installer needs `sudo`, as `blackhole-2ch` and `temurin@11` do. Homebrew runs `sudo` itself, so the password can't go on standard input the way [level 4](command-ladder.md#level-4-apply) passes it for a switch. Open the same private password prompt, say in it that the password is for a Homebrew upgrade, and give `sudo` the password through an askpass program:

```sh
askpass="$(mktemp -d)/askpass"
printf '#!/bin/sh\nexec /bin/cat "%s"\n' "$file" > "$askpass"
chmod 700 "$askpass"
sudo -k
SUDO_ASKPASS="$askpass" HOMEBREW_NO_AUTO_UPDATE=1 brew upgrade --cask <name>
sudo -k
rm -rf "$(dirname "$askpass")" "$file"
```

`$file` is the file the prompt delivered the password in. The program contains the path of that file, not the password. `brew` clears its environment and keeps `SUDO_ASKPASS` but not a variable of your own, so a program that reads the path from one gets nothing, and the upgrade fails.

---

## Pinned Package Review

Compare each package in [`packages/`](../../packages) that sets a `version` and a `hash`, and the `opencode` tag in [`flake.nix`](../../flake.nix), with its project's latest stable release, and report the newer releases with a link to their release notes. Leave Maven out. Its version follows WizyEMM's CI image and not Maven's releases, as the comment in [`packages/maven/default.nix`](../../packages/maven/default.nix) says. [OpenCode tag updates](#opencode-tag-updates) covers the tag.

When a package has its own upgrade procedure, report the update together with the path to that procedure. [`AGENTS.md`](../../AGENTS.md#documents-by-topic) lists them under "Tools with their own procedures".

---

## Scheduled Update Report

A scheduled T3 Code task runs these steps on `m5-mbp`, from the root of a checkout of `main`, and writes one report in its own thread. Its schedule is set in T3 Code. The run only reports. It doesn't run a switch or a dry-run, upgrade, install, or remove a package, or commit, push, or merge. Apart from the clone in step 2 and its build, the `brew update` in step 3 is the one change it makes, and that can migrate a renamed package.

1. Find Renovate's open pull request and its head commit:

   ```bash
   gh pr list --repo mplibunao/dotfiles --head renovate/lock-file-maintenance --state open --json number,url,headRefOid
   ```

2. If there is one, clone the repository into a new temporary directory and check out that commit. Review the lock file as in [step 2 of the update workflow](#step-2-review-changes), then run [level 2](command-ladder.md#level-2-build), the `darwin-rebuild build` and its comparison, from inside the clone, so the build's `result` link stays in the clone. Delete the directory afterwards, then `cd` back to the root of the checkout the run started in, because the Homebrew review runs from there.
3. Do the [Homebrew review](#homebrew-review).
4. Do the [pinned package review](#pinned-package-review).

A step that fails doesn't stop the others.

### Report Content

I read the report to decide what to upgrade, so for each update it says what changes for me and what the update touches on this Mac, and not only the new version.

- **Status:** open with each step and whether it ran, failed, or didn't run, and say why. No open Renovate pull request is a finding. A step that failed or didn't run isn't "nothing to update". When Renovate's pull request was built, give the pull request, the commit, the lock file changes, and the build result with the closure comparison.
- **Depth:** read the release notes and this repository's configuration for an update that can change something I rely on, self-updating apps included. That means a major version or a long jump in minor versions, a tool this repository configures, or a third-party recipe whose diff changes more than its version and checksum. It also means a security fix, and an interaction that a doc here names, such as [OpenCode with RepoPrompt CE](#opencode-tag-updates). An update outside those cases gets one line.
- **Effect and evidence:** run the read-only check that the release notes call for, and report its result. "This Mac has no Postgres.app data folder, so the release that drops PostgreSQL 13 doesn't affect it" is a result. "Check for a version 13 data folder" hands the check to me. For an update you call safe or without effect on this Mac, say what you checked. When you couldn't read the release notes or run the check, say that, and don't call the update safe. When an update leaves me a choice, such as a new default to keep or turn off, recommend one option and give the fact that decides it.
- **Order:** first what needs my decision, each with its effect on this Mac and the action you recommend. That is an update whose check found an effect, an update under Depth that you couldn't check, an app whose version you couldn't read, and each Homebrew finding that isn't an update, such as a package that is declared but not installed, or a migration. Then the updates that are ready to approve, in three groups: Homebrew packages, which a rollback doesn't restore, then self-updating apps, then pinned packages, which need a pull request. A Homebrew or pinned update that got one line goes in the group for its kind, without a claim that it's safe. Last, as one line with their count, the self-updating apps that are current, and those that are behind but outside Depth, because their own updater brings them up to date. Leave out a group that is empty.

---

## Rollback Workflow

### Immediate Rollback (Previous Generation)

If something breaks after a switch:

```bash
# Roll back to the previous generation
sudo darwin-rebuild switch --rollback
```

This restores the previous system configuration and Home Manager state.

### Rollback to Specific Generation

List available generations:

```bash
darwin-rebuild --list-generations
```

Output:
```
  42   2024-01-03 10:29
  43   2024-01-04 11:56 (current)
```

Switch to a specific generation:

```bash
sudo darwin-rebuild switch --switch-generation 42
```

---

## State Version Rules

### Never Change home.stateVersion

The `home.stateVersion` in your configuration should be set to the Home Manager version you **first installed** and never changed:

```nix
{
  home.stateVersion = "24.11";  # Don't change this!
}
```

**Why?** `stateVersion` tells Home Manager which migration behaviors to apply. Changing it can break existing state.

### System stateVersion

Similarly, nix-darwin has a `system.stateVersion`:

```nix
{
  system.stateVersion = 4;  # Don't change without reading release notes
}
```

---

## Update Frequency

### Recommended Schedule

| Input | Frequency | Reason |
|-------|-----------|--------|
| nixpkgs | Monthly | Security updates, new packages |
| home-manager | With nixpkgs | Keep in sync |
| nix-darwin | With nixpkgs | Keep in sync |

### Before Major Updates

1. **Check release notes**
   - [NixOS/nixpkgs releases](https://github.com/NixOS/nixpkgs/releases)
   - [Home Manager release notes](https://nix-community.github.io/home-manager/)
   - [nix-darwin releases](https://github.com/nix-darwin/nix-darwin/releases)

2. **Update one input at a time** (for debugging)
   ```bash
   nix flake lock --update-input nixpkgs
   ```

3. **Build before switching** with the [command ladder](command-ladder.md)

---

## Partial Updates

### Surf CLI updates

Surf uses the official global npm package. Follow [Surf CLI setup and upgrades](runbooks/surf-cli.md) for installation, Chrome extension reloads, and verification. npm and Surf manage the package version and browser registration outside Nix generations.

### Determinate Nix updates

The [Determinate Nix section of the overview](overview.md#determinate-nix-installation-layer) has the order for upgrading Determinate Nix on the Mac and in CI.

### Update Single Input

Update only nixpkgs:
```bash
nix flake lock --update-input nixpkgs
```

Update only home-manager:
```bash
nix flake lock --update-input home-manager
```

### Pin to Specific Revision

If you need to pin nixpkgs to a specific commit:

```nix
# In flake.nix
inputs.nixpkgs.url = "github:NixOS/nixpkgs/abc123...";
```

Then update only that input's lock entry:
```bash
nix flake update nixpkgs
```

### OpenCode tag updates

Follow the [OpenCode upgrade procedure](runbooks/opencode-repoprompt.md#opencode-upgrade) in these cases:

- You intend to change the OpenCode release.
- Any lock update. Review the locked revision and `narHash`, because Git tags can move.
- A RepoPrompt CE cask upgrade, which needs the same revalidation.

[ADR-021](../decisions/021-opencode-upstream-flake-for-repoprompt-acp.md) records the source decision.

### OpenCode rollback limits

To roll back an OpenCode change, use the [rollback workflow](#rollback-workflow) above. The [OpenCode rollback procedure](runbooks/opencode-repoprompt.md#opencode-rollback) lists what a rollback leaves in place and how to verify afterward.

---

## Debugging Failed Updates

### Common Issues

#### 1. Package Removed or Renamed

```
error: attribute 'oldpackage' missing
```

**Solution:** Check if package was renamed or removed in new nixpkgs. Search for replacement:
```bash
nix search nixpkgs#<package>
```

#### 2. Option Removed or Changed

```
error: The option 'programs.foo.bar' does not exist
```

**Solution:** Check home-manager release notes for option changes.

#### 3. Build Failure

```
error: builder for '/nix/store/...' failed
```

**Solution:**
- Check build logs: `nix log /nix/store/...`
- Try with previous nixpkgs revision
- Report upstream if it's a packaging issue

### Recovery Steps

1. **Don't panic** - your previous generation still works
2. **Roll back** if you've already switched:
   ```bash
   sudo darwin-rebuild switch --rollback
   ```
3. **Revert flake.lock**:
   ```bash
   git checkout flake.lock
   ```
4. **Investigate** the issue before trying again

---

## Operational Scripts

`scripts/nix-verify` and `scripts/nix-ops` wrap these procedures. Home Manager links both into `~/.local/bin`. Pass `--host m5-mbp` to either one. The [command ladder's opening examples](command-ladder.md#command-ladder) show the full invocation, including the checkout root.

| Command | What it does |
|---------|--------------|
| `nix-verify` | Runs levels 0 to 2 of the [command ladder](command-ladder.md) |
| `nix-ops status` | Shows diagnostics |
| `nix-ops update-inputs --yes` | Updates `flake.lock`; `--input NAME` updates one input and `--build` builds afterwards |
| `nix-ops generations` | Lists nix-darwin generations |
| `nix-ops homebrew-review` | Prints the lists the [Homebrew review](#homebrew-review) reads |
| `nix-ops rollback` | Prints `sudo darwin-rebuild switch --rollback`, `darwin-rebuild --list-generations`, and `sudo darwin-rebuild switch --switch-generation N`. With `--apply` it asks you to type `ROLLBACK`. It then runs only `sudo darwin-rebuild switch --rollback`, or the `nix run` form of it when `darwin-rebuild` is missing. Like any switch, it needs my approval |
| `nix-ops gc` | Prints `nix-collect-garbage -d` and `darwin-rebuild --list-generations`. With `--apply` it asks you to type `GC`. It then runs only `nix-collect-garbage -d`, without `sudo`. [Storage](storage.md#scripts) says what that deletes |
| `nix-ops switch` | Prints the switch command without running it |
