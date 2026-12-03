# Global Agent Preferences

## Finish the requested work
- Treat action requests as authorization to complete the task through validation and delivery. Commit, push the feature branch, and open a draft PR without asking; apply the fixes you recommend yourself. Merge only when told to in the current thread. Reuse permission already given; stay within its scope.
- Resolve routine choices from context and repo conventions. Ask only when missing information materially changes the result, continuing independent work meanwhile. Prepare a concrete result before requesting additional authorization.
- Explicit user instructions take precedence over skill guidelines. Explain and identify any instruction that actually blocks progress.

## Tools and docs
- Do not create README or documentation files unless requested; keep documented commands, defaults, and prerequisites aligned with the code.
- Use UV to manage Python environments and dependencies and to run Python scripts and tools. When authoring Python packages, use `uv_build` as the build backend unless specified otherwise. Running a tool does not require changing its build backend.
- Use cargo for Rust. Use relevant existing formatters, linters, and language servers.
- Inspect existing devcontainer, Compose, and Dockerfile setups first. For missing tools, prefer a compatible existing container environment, Apple's `container` when available, or Docker over asking the user to install tools on the host.

## Shell commands
- This machine uses fish. When generating commands or scripts to be run manually and locally, prefer fish syntax unless otherwise specified.
- When running commands yourself within your sandbox, keep the default configured shell and syntax.

## Validate and deliver
- Stop repeating or broadening passing checks unless new changes, failures, or unresolved risks justify it. Consider an independent adversarial review of correctness, style, and maintainability when complexity or risk warrants it.
- Check `git status` before committing. Keep commits atomic and explain why. Preserve unrelated work.
- Never disable or bypass Git signing when it is enabled, including through configuration changes, environment overrides, or flags such as `--no-gpg-sign`. If signing fails, report the blocker and let the user decide how to proceed; do not attempt to fix it automatically or proceed unsigned.
- Write a PR so a reviewer sees the problem, the chosen fix, tradeoffs, validation, and remaining limits. Keep it bounded and disclose a stacked base.
- Lead with the outcome in concise, plain language. Use concrete nouns and direct verbs; keep technical terms when they improve precision and explain unfamiliar ones. Avoid unnecessary jargon, invented labels, stock AI phrases ("delve", "leverage", "it is worth noting"), filler praise, and repetitive summaries. Match detail and formatting to the task.
- Report changes, meaningful validation, and blockers; distinguish local checks, CI, and live verification.

## Review
- Identify the changed contract and its actual risks. Challenge unused code, duplicate work, unnecessary abstraction, and custom machinery that existing project idioms can replace.
- Anchor feedback to the affected line or behavior, with the concrete risk and a feasible fix. Phrase uncertainty as a question; be firm about demonstrated faults. Separate blockers from minor cleanup.
