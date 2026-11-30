#!/usr/bin/env bash
# Checks which checkout scripts/nix-locate picks. A command that runs inside a
# git worktree of the configured checkout must act on that worktree. A clone,
# a folder with forged git files, or another project's flake must not be
# picked, because a command there would build a flake that nobody chose. Each
# case runs the copy of the script in a stand-in live checkout, as a command
# on the PATH does.
#
# Needs bash, coreutils, and git. No nix, no network.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$tmp"' EXIT

fail() {
  printf 'fail: %s\n' "$1" >&2
  exit 1
}

live="$tmp/live"
worktree="$tmp/worktree"
clone="$tmp/clone"
other="$tmp/other-project"
mkdir -p "$live/scripts" "$live/modules" "$other/src" "$tmp/home"
: >"$live/flake.nix"
: >"$live/modules/keep"
cp "$repo_root/scripts/nix-locate" "$live/scripts/nix-locate"
git -C "$live" init -q
git -C "$live" add .
git -C "$live" -c user.name=test -c user.email=test@example.invalid commit -q -m init
git -C "$live" worktree add -q "$worktree"
git clone -q "$live" "$clone"
git -C "$other" init -q
: >"$other/flake.nix"
# A folder from elsewhere whose .git file points at the live repository.
forged="$tmp/forged"
mkdir -p "$forged/scripts"
: >"$forged/flake.nix"
cp "$repo_root/scripts/nix-locate" "$forged/scripts/nix-locate"
printf 'gitdir: %s\n' "$live/.git" >"$forged/.git"
nested="$worktree/modules/nested"
mkdir -p "$nested"
git -C "$nested" init -q
: >"$nested/flake.nix"

expect() {
  local from="$1" want="$2" name="$3" got
  got="$(cd "$from" && HOME="$tmp/home" DOTFILES_DIR="$live" "$live/scripts/nix-locate" --nix-root 2>/dev/null)"
  [[ "$got" == "$want" ]] || fail "$name: got $got, want $want"
}

expect "$worktree/modules" "$worktree" "inside a worktree"
expect "$live/modules" "$live" "inside the live checkout"
expect "$nested" "$worktree" "inside a repository nested in a worktree"
expect "$clone/modules" "$live" "inside a clone"
expect "$forged" "$live" "inside a folder with a forged .git file"
expect "$other/src" "$live" "inside another project's flake"
expect "$tmp" "$live" "outside every checkout"

# A skipped copy of the repository must be announced, or a caller in a clone
# changes the live checkout without knowing it.
notice="$(cd "$clone" && HOME="$tmp/home" DOTFILES_DIR="$live" "$live/scripts/nix-locate" 2>&1 >/dev/null)"
[[ "$notice" == *"Pass --nix-root"* ]] || fail "inside a clone: no notice on stderr"

echo "ok"
