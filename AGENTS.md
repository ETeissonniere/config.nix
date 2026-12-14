# AGENTS.md

NixOS, nix-darwin, and Home Manager flake. `just --list` shows the commands; run the checks in `.github/workflows/check.yml` once, before opening a PR.

- While iterating, check only what the change touches: `just check <host>` (bare `just check` fails on machines that are not hosts), `just unit-test`, and `nix build .#checks.<system>.<test> --no-link` for an affected VM test. Each takes seconds to half a minute.

- Never deploy, activate, or install hosts, merge pull requests, or edit or rekey secrets.
- `ssh` to hosts only for read-only checks such as logs, unit status, and versions.
- Public repo: keep personal details, secrets, and private host addresses out of docs and commit messages.
- Leave `stateVersion` values unchanged.
