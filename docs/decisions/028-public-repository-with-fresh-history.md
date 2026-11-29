# ADR-028: Public repository with fresh history

**Status:** accepted
**Date:** 2026-11-20

## Context

Until 2026-11-20 the repository at `mplibunao/dotfiles` was private. Its CI workflow, the Nix flake check, ran on macOS runners, which GitHub bills at ten times the Linux rate for a private repository. In November 2026 that workflow used most of the Actions minutes my account includes for private repositories. A public repository pays nothing for standard GitHub-hosted runners.

The private repository was older than the Nix configuration. Its history held shell, editor, and window-manager setups that I no longer use, and the plans and working notes that agents wrote. None of it was written to be read in public, and nobody had reviewed it for that.

## Decision

The repository is public, and its history starts at one root commit from 2026-11-20.

- The root commit copies the configuration still in use from the private repository. The setups I no longer use were left out.
- The public repository keeps the name `mplibunao/dotfiles`. The private repository is now `mplibunao/dotfiles-private`. It's archived, and it keeps the old history, branches, pull requests, issues, and Actions logs.
- No commit from the old history is pushed to the public repository.
- After the root commit, every change arrives as a pull request.

## Alternatives considered

| Option | Why I rejected it |
|---|---|
| Make the existing repository public | It publishes every old commit, branch, and pull request. Reviewing all of them costs more than starting again, and a commit that the review misses can't be made private again. |
| Publish a filtered copy of the old history | The commits still need the same review. Rewriting also changes the commit hashes, which breaks the links from old pull requests and docs. |
| Keep the repository private and only make CI cheaper | Moving the workflow to Linux cuts the minutes to about a tenth, and that happened as well ([Continuous Integration](../architecture/cross-platform.md#continuous-integration)). A public repository spends none, and I chose to do both. |

## Consequences

- CI on standard GitHub-hosted runners is free.
- `git log` and `git blame` stop at 2026-11-20. Earlier history is in the private repository. In this repository, it survives in ADRs 001 to 026, which came over with the root commit, and in the retrospective ledgers in `docs/ledgers/`, which replaced the old plans.
- Every commit is public as soon as it's pushed. [Docs and records](../architecture/docs-and-records.md#visibility) lists what committed files must not contain, and plans aren't committed.
- Open issues and pull requests in the private repository didn't move. GitHub can't transfer an issue from a private repository to a public one, and an unfinished branch has to be ported by hand.

## Migration

| Before 2026-11-20 | Now |
|---|---|
| History, branches, pull requests, issues | `mplibunao/dotfiles-private` on GitHub, private and archived |
| Committed plans | Retrospective ledgers in `docs/ledgers/` |
| Paths under `nix/` | The table in [ADR-027](027-thin-root-router-and-docs-by-topic.md#migration) |

[The cutover ledger](../ledgers/2026-11-20-public-dotfiles-cutover.md) records each step and its evidence.

## Risks

- **An old clone can publish the old history.** A clone made before 2026-11-20 has the same remote URL and still has the private commits, so a push from it would send them here. The `pre-push` hook ([Docs and records](../architecture/docs-and-records.md#hooks)), where enabled, blocks a push that contains a secret, and the CI secret scan ([Continuous Integration](../architecture/cross-platform.md#continuous-integration)) reports one after the push. Neither stops a push of old commits that contain no secret.
- **A pushed secret can't be withdrawn.** Deleting the commit doesn't remove the copies that others fetched. Rotate the secret.

Revisit this decision if something that can't be public has to be versioned with this configuration. That material belongs in a separate private repository.
