---
name: security-audit
description: Run a security audit of a codebase or PR stack end to end, with two independent auditors, a proof of concept per finding, and one fix PR per finding. Use when asked for a security audit, a safety review with exploits, or to "try to break" something.
---

# Security audit

1. **Audit twice, independently.** Give the same prompt (focus areas, threat model, deployment assumptions) to yourself and to an agent from a different model family. The second auditor does its own audit; it does not receive your conclusions.
2. **Isolate.** Run the target's code and every exploit in a microVM or equivalent sandbox, never in the working environment.
3. **Confirm each finding.** Check it against the real deployment assumptions and reproduce it. Drop what does not reproduce; do not pad the list. Review any area first marked "not reviewed".
4. **One minimal PoC per finding.** As soon as a vector is confirmed, a parallel agent writes the smallest PoC a human can read top to bottom: one self-contained file that asserts the secure expectation.
5. **Report.** Cross-reference both audits, rank by severity and risk, and explain each finding in plain language: the attack, why it matters here, the suggested fix. Show the PoC outputs.
6. **Fix on request.** One agent, worktree, and draft PR per finding: the minimal fix plus one regression test. The PR description states the attack and the fix.
7. **Review each fix** with the second model family, then with a security-focused reviewer as the final gate. No finding rated High or above may remain; list lower ones for the user.

File or send nothing outside the repository (advisories, issues, emails) without the user's go.
