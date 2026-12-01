---
name: finish-pr
description: Experimental. Prepare a finished implementation for human review with an independent shrink-and-clarify pass. Use when asked to finish, clean up, or make a PR legible for review.
---

# Finish a PR

Run this after the implementation works and before the user reviews it.

1. **Independent pass.** A fresh agent without this conversation's context reads the diff against what the user asked for and lists what can be deleted, shortened, or made clearer. It recommends only; it must not invent findings.
2. **Apply the clear wins.** List real trade-offs for the user instead of deciding them.
3. **Security pass** when the change touches a trust boundary: a security-focused reviewer checks it. Fix findings rated High or above and recheck; list lower ones.
4. **Refresh** the PR title, description, and affected docs so they match the final diff.
5. **Rerun** step 1 or 3 if fixes landed after it.

Done when the PR is short and legible for a human reviewer, no High finding remains, docs are current, and it holds no unnecessary code or comments.
