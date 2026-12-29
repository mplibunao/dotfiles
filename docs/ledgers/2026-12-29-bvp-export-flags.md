# Run ledger: bvp export flags

Request: none · Plan: `oracle-plan-2026-12-29-211339-plan-bvp-export-flag-8ffc.md`

This run fixes `modules/fish/functions/a_mp/bvp.fish`. Its two exclude options pass flags bv doesn't have, its missing-tracker hint names `bd` instead of `br`, and it ignores `BEADS_DIR`.

| Item | Outcome | Agent session | Commits |
|------|---------|---------------|---------|
| 1. bvp exports with the exclude options, names `br init`, and honors `BEADS_DIR` in one-shot and watch mode | done | engineer · Orchestrate 1/1: fix bvp export flags | `Fix bvp's exclude options and BEADS_DIR handling` |

## Run-wide decisions

- Decision: `--exclude-closed` and `--exclude-history` pass `--pages-include-closed=false` and `--pages-include-history=false`. Source: user.
- Decision: the missing-tracker hint says `br init`. Source: user.
- Decision: bvp uses a non-empty `BEADS_DIR` for its directory check and for the watcher. Source: user.
- Decision: a relative `BEADS_DIR` resolves against the caller's directory before bvp changes to the repository root. A `BEADS_DIR` that points at a missing directory is an error, even when the repository has its own `.beads`. Source: approved plan; both planning lanes agreed.
- Decision: the watcher's filter changes only if a real `br` change, observed with unfiltered `fswatch`, shows that `issues.jsonl` is the wrong file. A `touch` proves the plumbing only. Source: approved plan.
- Decision: `--exclude-history` counts as verified only when an export with history differs from one without it in the history data. Otherwise the PR says the flag is accepted and the omission is unproven. Source: approved plan.
- Decision: no committed test. CI runs on Linux, and bv is Darwin-only, so a test could only stub bv and restate the flag strings. Source: approved plan.

## 1. bvp exports with the exclude options, names `br init`, and honors `BEADS_DIR` in one-shot and watch mode

- Decision: the watcher's re-export runs `env BV_NO_BROWSER=1 bv`. The old `env ... command bv` worked only because macOS ships a `/usr/bin/command` script. Source: approved plan.
- Decision: the watcher no longer sets `BEADS_DIR` itself, because it inherits the resolved path that `set -lx` exports. Source: implementing agent's judgment, which the approved plan allowed.
- Decision: the watcher still filters on `issues.jsonl`. A plain `br create` renames a temporary file onto `issues.jsonl` in local and external trackers alike, so normal changes trigger a refresh. A change made with `--no-auto-flush` reaches bv's export through the database but triggers no refresh until something writes `issues.jsonl`. Source: approved plan's decision rule, applied to the observed writes.
- Evidence: ten before-and-after cases on bv 0.30.0, br 0.7.6 and fish 4.9.3, with the before version taken from `origin/main`.
  - Both exclude options: before, "unknown flag" and no export. After, `--exclude-closed` exports only the open issue. `--exclude-history` leaves out `data/history.json`, and the commit marker appears only in the default export.
  - Errors: a missing `.beads` now says `br init`. A `BEADS_DIR` pointing at a missing directory gets its own error and writes no `.bv-preview`.
  - `BEADS_DIR`: external, relative and empty values each select the intended tracker.
  - Watch mode, with an external `BEADS_DIR` and `--exclude-closed`: a new issue appeared after `br create`, and it disappeared after `br close`.
  - Ctrl+C: exit status 130. The caller's directory and `BEADS_DIR` are unchanged, and no bv or fswatch process is left.
- Evidence, checks: `fish --no-execute`, `fish_indent --check`, `git diff --check` and `nix-verify --level 1` pass. The review loop ended with nits only, and the refactor review found nothing material.
- Deferred:
  - bv 0.29.1 wasn't exercised, and neither was live autoloading. The tests sourced the file directly, so the autoload check runs in a new shell after the merge.
  - A relative `DOTFILES_DIR` still puts the site in `repo/repo/.bv-preview`, as on `main`.
  - Initial exports still don't set `BV_NO_BROWSER`.
  - The machine-local fish cheat sheet still needs its `bvp` entry updated.
