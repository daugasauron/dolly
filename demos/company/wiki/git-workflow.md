# Git workflow

## Branches

- `main` is protected: the server refuses pushes to it. Changes reach it through review.
- One branch per task, from the latest `main`, named `feature/<task-id>-<slug>` for a feature
  and `fix/<task-id>-<slug>` for a bug: lowercase, words joined by hyphens, a slug of two or
  three words. Example: `feature/ord-77-gift-wrap`.

## Commits

- Subject: `<TASK-ID>: <what the change does>`, imperative, at most 72 characters.
  Example: `ORD-77: Add gift wrapping to quotes`.
- A blank line, then a body that says why, and any decision taken on the way.
- One commit per task: fold review fixes into it before you push.

## Review

- The developer on duty reviews the working tree before anything is committed. When the change
  and its tests are done, tell them it is ready for review and stop; commit only after they
  approve, with their changes made.

## Push

- Run the tests ([testing.md](testing.md)) right before you push.
- `git push -u origin <branch>`.
- Then record it on the task ([tracker.md](tracker.md)).
