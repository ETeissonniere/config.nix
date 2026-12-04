# AGENTS.md

NixOS, nix-darwin, and Home Manager flake. `lib/` auto-discovers `hosts/`, `modules/`, `packages/` and `tests/`. `just --list` shows the commands; reproduce the checks in `.github/workflows/check.yml` before opening a PR.

## Rules

- **Never deploy, activate, or install.** Do not run `just deploy`, `just deploy-local`, `just switch`, `just install`, `nixos-rebuild`, `darwin-rebuild`, `home-manager switch`, or `deploy-rs`. `just build` builds a host without activating it.
- **`ssh` to hosts is for read-only checks** such as logs, unit status, and versions. Never change state over it: no restarts, file edits, or package installs.
- **Never merge pull requests.**
- **Never edit or rekey secrets** (`secrets/`, `just secret`, `just secrets-rekey`).
- **Public repo:** never put personal details, secrets, or private host addresses in code, docs, or commit messages.
- Put hardware, disk layout, host containers, and host secret wiring under `hosts/<host>/`; reusable features under `modules/{common,darwin,nixos,home}/`, and role bundles under their `profiles/`.
- Leave `stateVersion` values unchanged.
- State in each PR what was validated locally and that nothing was deployed or activated.
