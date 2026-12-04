# AGENTS.md

NixOS, nix-darwin, and Home Manager flake. `just --list` shows the commands; run the checks in `.github/workflows/check.yml` before opening a PR.

- Never deploy, activate, or install hosts, merge pull requests, or edit or rekey secrets.
- `ssh` to hosts only for read-only checks such as logs, unit status, and versions.
- Public repo: keep personal details, secrets, and private host addresses out of docs and commit messages.
- Leave `stateVersion` values unchanged.
