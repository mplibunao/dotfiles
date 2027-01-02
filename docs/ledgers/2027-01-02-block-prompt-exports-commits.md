# Run ledger: block prompt exports from commits

Request: none · Plan: `oracle-plan-2027-01-02-205703-plan-keep-prompt-exp-3032.md`

Make the `pre-commit` hook reject `prompt-exports/` the way it rejects `docs/plans/`, because this repository is public and RepoPrompt writes raw working output to that folder.

| Item | Outcome | Agent session | Commits |
|------|---------|---------------|---------|
| 1. Block `prompt-exports/` in the `pre-commit` hook | done | engineer · Orchestrate 1/1: block prompt-exports in pre-commit | `Keep prompt-exports/ out of commits` |

## 1. Block `prompt-exports/` in the `pre-commit` hook

- Decision: the hook blocks the folder, and no ignore file lists it, because RepoPrompt hides ignored files from reviewers. Source: user.
- Decision: the repository stays public, and the work email and employer name stay in it. Anyone can already find both, and neither gives access to anything. Source: user.
- Decision: the existing `git ls-files` call takes a second path, so both folders share one check and one message. Source: approved plan.
- Decision: no hook test is committed. Source: approved plan.
- Evidence: nine cases ran in throwaway repositories against `main`'s hook and the new one. `main`'s hook accepted a staged export, and the new hook rejects it, whatever its letter case. The new hook also rejects an export that an earlier `--no-verify` commit added. It still rejects plans, passes untracked exports and the commit that removes an export, and fails when Git can't read the index.
- Evidence: RepoPrompt's file search finds an untracked file in `prompt-exports/` by name and by content. Selecting one wasn't tested.
- Evidence: the system output path is the same as `main`'s, so the change needs no switch.
- Review: the implementing agent's review found nothing above nit level. The refactor review found two wording fixes in `docs/architecture/docs-and-records.md`, both applied.
- Deferred: the hook doesn't cover the other working files that Docs and records lists, such as `docs/reviews/` and `docs/designs/`.
