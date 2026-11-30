#!/usr/bin/env bash
# Checks which checkout scripts/nix-locate picks. A command that runs inside a
# worktree must act on that worktree, and not on the checkout that
# DOTFILES_DIR names. Each case runs the copy of the script in a stand-in
# live checkout, as a command on the PATH does.
#
# Needs bash and coreutils. No nix, no network.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$tmp"' EXIT

fail() {
  printf 'fail: %s\n' "$1" >&2
  exit 1
}

make_checkout() {
  mkdir -p "$1/scripts" "$1/modules/deep"
  : >"$1/flake.nix"
  cp "$repo_root/scripts/nix-locate" "$1/scripts/nix-locate"
}

live="$tmp/live"
worktree="$tmp/worktree"
other="$tmp/other-project"
make_checkout "$live"
make_checkout "$worktree"
mkdir -p "$other/src" "$tmp/home"
: >"$other/flake.nix"

expect() {
  local from="$1" want="$2" name="$3" got
  got="$(cd "$from" && HOME="$tmp/home" DOTFILES_DIR="$live" "$live/scripts/nix-locate" --nix-root)"
  [[ "$got" == "$want" ]] || fail "$name: got $got, want $want"
}

expect "$worktree/modules/deep" "$worktree" "inside a worktree"
expect "$live/modules" "$live" "inside the live checkout"
expect "$other/src" "$live" "inside another project's flake"
expect "$tmp" "$live" "outside every checkout"

echo "ok"
