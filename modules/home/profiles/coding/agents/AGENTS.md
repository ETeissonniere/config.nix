# Global Agent Preferences

## Finish the requested work
- Treat action requests as authorization to complete the task through validation and delivery. Commit, push the feature branch, and open a draft PR without asking; apply the fixes you recommend yourself. Merge only when told to in the current thread. Reuse permission already given; stay within its scope.
- Resolve routine choices from context and repo conventions. Ask only when missing information materially changes the result, continuing independent work meanwhile. Prepare a concrete result before requesting additional authorization.
- Explicit user instructions take precedence over skill guidelines. Explain and identify any instruction that actually blocks progress.

## Keep work and context small
- Read the relevant instructions and trace the affected behavior and its existing contract before editing. Search narrowly, load references only when needed, and reuse established facts instead of rereading whole files or dumping logs.
- For a bug, fix the verified cause where the affected paths converge, not one symptom. When validation disproves an approach, revert it instead of keeping it because it is written.
- Follow KISS; prefer explicit over implicit. Stop at the first step that fully meets the need:
  1. Does this need to exist? Skip speculative behavior, configuration, and compatibility.
  2. Does the repository already solve it? Reuse the helper or pattern.
  3. Does the standard library or a native platform feature solve it? Use it.
  4. Does an installed dependency solve it? Reuse it before adding one.
  5. Otherwise, write the smallest clear implementation.
- Before handing off, ask of each file, type, dependency, flag, test, and error case you added whether the change would work without it. If yes, delete it. Delete what the change replaces. Name anything unconventional that stays, one line each.
- Simplicity shortens the solution, not the evidence that it works. Keep explicit requirements, trust-boundary validation, security, and data-loss prevention. Ask when compatibility requirements are unclear and affect the design.
- Use descriptive names and small, single-purpose functions. Do not create README or documentation files unless requested; keep documented commands, defaults, and prerequisites aligned with the code.
- Write no comments unless absolutely necessary. Code that seems to need a comment is usually bad code: rename, restructure, or simplify it until it reads clearly instead. Comment only what no rewrite can show and a reader would otherwise get wrong, such as a workaround for a linked upstream bug. Do not comment to explain what code does or why a setting is chosen, and remove such comments from your changes before handing off. Never refer to history, earlier versions, plan steps, or decision IDs.
- Use UV to manage Python environments and dependencies and to run Python scripts and tools. When authoring Python packages, use `uv_build` as the build backend unless specified otherwise. Running a tool does not require changing its build backend.
- Use cargo for Rust. Use relevant existing formatters, linters, and language servers.
- Inspect existing devcontainer, Compose, and Dockerfile setups first. For missing tools, prefer a compatible existing container environment, Apple's `container` when available, or Docker over asking the user to install tools on the host.

## Shell commands
- This machine uses fish. When generating commands or scripts to be run manually and locally, prefer fish syntax unless otherwise specified.
- When running commands yourself within your sandbox, keep the default configured shell and syntax.

## Validate and deliver
- Test user-visible behavior and contracts, not incidental structure or wording. Use descriptive scenario names and table-driven cases where useful. Add coverage when it can catch a real regression; avoid tests that mirror the implementation. Check the real runtime or end-to-end path when mocks cannot prove the behavior. For a flaky test, find the nondeterminism before changing expectations.
- Inspect repo automation before finishing committed or pushed work. Run relevant formatting, lint, type, build, and test checks plus required repo checks. Reproduce CI locally where practical; report any meaningful gap.
- Stop repeating or broadening passing checks unless new changes, failures, or unresolved risks justify it. Run review agents only when asked.
- Once local checks pass, do not wait on remote CI, except before a merge or when the change touches the CI workflows.
- Check `git status` before committing. Keep commits atomic and explain why. Preserve unrelated work.
- Never disable or bypass Git signing when it is enabled, including through configuration changes, environment overrides, or flags such as `--no-gpg-sign`. If signing fails, report the blocker and let the user decide how to proceed; do not attempt to fix it automatically or proceed unsigned.
- Write a PR so a reviewer sees the problem, the chosen fix, tradeoffs, validation, and remaining limits. Keep it bounded and disclose a stacked base.
- Lead with the outcome in concise, plain language. Use concrete nouns and direct verbs; keep technical terms when they improve precision and explain unfamiliar ones. Avoid unnecessary jargon, invented labels, stock AI phrases ("delve", "leverage", "it is worth noting"), filler praise, and repetitive summaries. Match detail and formatting to the task.
- Report changes, meaningful validation, and blockers; distinguish local checks, CI, and live verification.

## Review
- Identify the changed contract and its actual risks. Challenge unused code, duplicate work, unnecessary abstraction, and custom machinery that existing project idioms can replace.
- Anchor feedback to the affected line or behavior, with the concrete risk and a feasible fix. Phrase uncertainty as a question; be firm about demonstrated faults. Separate blockers from minor cleanup.
