# Command ladder

How to check a change before it reaches the live system. Every change follows the same order: edit the Nix files, evaluate, build and compare the build with the live system, and then, if I approved a switch for the work, apply it. Stop at the build or the level 3 dry run unless I approve the switch (level 4). [`AGENTS.md`](../../AGENTS.md) states how I approve a switch, the rule to switch a change from its branch before the merge, and the rule to stage new files first.

Run the commands from the repository root. `nix-verify` runs levels 0 to 2 by default, `--to 3` adds the level 3 dry run, and it never runs level 4. It takes the host from `hostname -s` unless you pass `--host`. This Mac's own host name isn't `m5-mbp`, so always pass `--host m5-mbp`. `nix-ops` has the same default. [Level 1](#level-1-format-and-lint) says which checkout they work on and why the examples pass `--nix-root "$PWD"`.

```sh
nix-verify --host m5-mbp --nix-root "$PWD"               # levels 0-2
nix-verify --host m5-mbp --nix-root "$PWD" --print-only  # prints the commands without running them
```

## Level 0: evaluate

```sh
nix flake check --no-build --all-systems
nix eval --raw .#darwinConfigurations.m5-mbp.system.drvPath
```

The first command checks the flake's standard outputs without building anything. It doesn't evaluate `darwinConfigurations`, so the second command evaluates the host itself, which catches syntax errors, missing imports, and type mismatches in the modules. CI runs both. `nix-verify` runs only the first at level 0; its level 2 build evaluates the host too.

## Level 1: format and lint

`statix` and `deadnix` come from [`modules/nix-ops-tools/default.nix`](../../modules/nix-ops-tools/default.nix) and `nixfmt` from [`modules/neovim/default.nix`](../../modules/neovim/default.nix), so all three are on the `PATH` in my shell. `nix-verify` still checks for each one before running it, so it also works where Home Manager isn't set up.

```sh
nix-verify --host m5-mbp --level 1 --nix-root "$PWD"
```

This is the way to format the repository. `--level 1` runs level 0 first (the flake check from [Level 0](#level-0-evaluate), without a build), then `nixfmt` on the tracked `.nix` files, `statix check .` for lint warnings, and `deadnix .` for unused bindings. `nixfmt` rewrites files in place, so read the diff after it runs. Add `--print-only` to see the commands first.

Without `--nix-root`, `nix-verify` and `nix-ops` work on the git worktree that contains the current directory, when that worktree belongs to the same repository as the checkout in `$DOTFILES_DIR` ([`scripts/nix-locate`](../../scripts/nix-locate)). When the variable is unset, that checkout is the live checkout `~/Projects/personal/dotfiles`. Anywhere else, including a clone of this repository, they work on that checkout and print a notice, so in a clone pass `--nix-root "$PWD"`. The examples pass it everywhere, because the command on the `PATH` is the live checkout's copy of the script, and a live checkout on an older branch can still choose differently. `nix-verify` formats only tracked regular `.nix` files, because the checkout can hold ignored local files and symlinks that `nixfmt` must not rewrite.

## Level 2: build

```sh
darwin-rebuild build --flake .#m5-mbp
```

Builds the whole system closure and leaves a `result` link in the repository root. The live system doesn't change.

Then compare the build with the live system:

```sh
nix store diff-closures /run/current-system ./result
```

If the build removes a package the change didn't intend to remove, stop. The branch is missing work that the live system has. Merge that work into the branch before you switch.

Run the comparison in the directory where that build wrote `result`, straight after the build. `nix-verify` builds but doesn't run the comparison. The comparison shows Nix packages only. Check [`hosts/m5-mbp/homebrew.nix`](../../hosts/m5-mbp/homebrew.nix) separately, because a switch uninstalls Homebrew packages that it no longer declares. Files linked to the checkout are outside the comparison too. A first install has no live system to compare with. The `/bootstrap` command covers that case.

## Level 3: Home Manager dry run

```sh
nix-verify --host m5-mbp --to 3 --nix-root "$PWD"
```

Level 3 runs the build's Home Manager activation as the current user with `DRY_RUN=1`, the way nix-darwin runs it during a switch. The output lists the files it would link and the steps it would run. Home Manager's own checks run as well, among them the check for a [file in the way](troubleshooting.md#file-is-in-the-way). It doesn't change anything or need `sudo`. Add `--print-only` to see the commands.

No command previews the nix-darwin half of a switch, so don't run either of these to preview one:

- `darwin-rebuild switch --dry-run` passes `--dry-run` only to the build. It then sets the system profile and activates the system, and only Home Manager honors the flag.
- `darwin-rebuild check` activates the system as well. Its activation script starts with `#!/usr/bin/env -i`, which clears the `checkActivation` variable meant to stop it.

The [level 2](#level-2-build) comparison and the `homebrew.nix` review are the checks for that half.

## Level 4: apply

```sh
sudo darwin-rebuild switch --flake .#m5-mbp
```

Activates the new configuration. It needs `sudo` and my approval, given in one of the two ways [`AGENTS.md`](../../AGENTS.md#rules) describes. [Operations](operations.md) covers updates and rollback.

An agent whose harness has a private password prompt runs the switch itself once the checks [before switching](#before-switching) pass. In T3 Code the prompt is the `request_secret` tool with file delivery, and the switch runs as:

```sh
sudo -k
sudo -S -p '' darwin-rebuild switch --flake "$flake" < "$file"
```

`$flake` is the absolute flake path of the checkout that was built and compared, such as `/Users/mp/Projects/personal/dotfiles#m5-mbp`, and `$file` is the file the prompt delivered the password in. `sudo -k` drops a cached login first, so `sudo` reads the password itself and the switch doesn't receive it. The agent passes the file to `sudo` on standard input and never reads or prints it.

A run that will need a switch asks before it starts work, while I am still there. The prompt says that the password is asked ahead of time, which run it is for, and which changes the run will switch. The agent checks the password at once (`sudo -k`, then `sudo -S -p '' -v < "$file"`, then `sudo -k`), so a typing mistake shows while I can fix it. It leaves the file where the harness put it, passes it to `sudo` only on standard input, and deletes it after the run's last switch or when the run ends, whichever comes first. Each switch still waits for the checks before switching.

Where the harness has no private prompt, a run that will need a switch asks me before it starts work to say "apply", "switch", or "go ahead and switch". Once the checks pass, it gives me the exact switch command to run.

## Switching from a branch

[`AGENTS.md`](../../AGENTS.md#rules) says which changes to switch from their branch before the merge. The steps:

1. Bring the branch up to date with `main`.
2. Build it and compare the build with the live system ([level 2](#level-2-build)).
3. Switch from the branch ([level 4](#level-4-apply)).
4. Check the behavior the change is for. If the check fails, the pull request isn't ready to merge.

Use one absolute flake path for the build and the switch, and compare the `result` that build wrote, so all three act on the same checkout. `.#m5-mbp` depends on the current directory, and so does `nix-verify` unless `--nix-root` names a checkout ([level 1](#level-1-format-and-lint)).

Home Manager links the Fish functions and `scripts/` to the live checkout ([ADR-019](../decisions/019-store-managed-file-mappings-by-default.md)). Checking out a branch there makes its versions of those files live at once, before any switch, and a rollback doesn't restore them. A branch that changes them can only be tested from the live checkout. Say in the prompt at the start of the work that the live checkout will be on the branch. After I approve, check it out there without asking me again, build, and switch once the checks pass. If the run ends without the switch, put the live checkout back on the commit it was on.

## Before switching

- Every new file is staged with `git add`.
- `nix flake check --no-build --all-systems` passes.
- `darwin-rebuild build` succeeds.
- The [level 3](#level-3-home-manager-dry-run) dry run finishes without an error. A clean build doesn't rule out a [file in the way](troubleshooting.md#file-is-in-the-way), and the dry run checks for one.
- `nix store diff-closures` against the live system doesn't show a package removed by accident.
- The commit message describes the change.

## Quick reference

| Action | Command | Changes the live system |
|---|---|---|
| Evaluate | `nix flake check --no-build --all-systems` and `nix eval --raw .#darwinConfigurations.m5-mbp.system.drvPath` | No |
| Format and lint | `nix-verify --host m5-mbp --level 1 --nix-root "$PWD"` (runs level 0 first) | No (rewrites files) |
| Lint | `statix check .` | No |
| Dead code | `deadnix .` | No |
| Build | `darwin-rebuild build --flake .#m5-mbp` | No |
| Compare | `nix store diff-closures /run/current-system ./result` | No |
| Dry run (Home Manager) | `nix-verify --host m5-mbp --to 3 --nix-root "$PWD"` | No |
| Apply | `sudo darwin-rebuild switch --flake .#m5-mbp` | Yes; needs my approval |
