# AGENTS.md

NixOS, nix-darwin, and Home Manager flake repository.

## Repository layout

- `hosts/<host>/` — per-host entry points (`configuration.nix` for NixOS, `darwin-configuration.nix` for nix-darwin), user home configs (`users/<user>/home-configuration.nix`), host containers, and host secret declarations. Auto-discovered by `lib/hosts.nix`.
- `modules/common/`, `modules/darwin/`, `modules/nixos/`, `modules/home/` — reusable modules and `profiles/` bundles, auto-discovered by `lib/mkFlake.nix` (`lib.commonModules`, `darwinModules`, `nixosModules`, `homeModules`).
- `packages/` — custom Nix packages, auto-discovered by `lib/tools.nix`.
- `lib/` — flake wiring (`mkFlake.nix`, `hosts.nix`, `tools.nix`) and shared helpers.
- `tests/unit/` — eval-time `nix-unit` tests, auto-discovered by `lib/tools.nix`.
- `tests/vm/` — NixOS VM tests, auto-discovered by `lib/tools.nix`.
- `secrets/` — agenix ciphertexts, recipients, and rekeyed host secrets.
- `scripts/` — provisioning and post-install helpers.

## Commands

- `just format` — format Nix files (`nixfmt` via `treefmt.toml`) and `justfile` (`just --fmt`).
- `just check [host]` — evaluate one host configuration (defaults to the local hostname).
- `just check-all` — evaluate all Darwin and NixOS configurations and run `nix flake check --no-build --all-systems`.
- `just unit-test` — run fast eval-time unit tests with `nix-unit`.
- `just vm-test` — build and run discovered VM tests for the current platform.
- `just test` — run unit tests and VM tests.
- `just build [host]` — build a host's system closure locally without activating.

CI (`.github/workflows/check.yml`) runs `just format` (checking for a clean diff), `just unit-test`, `just check-all`, and `just vm-test`.

## Conventions

- **Modules vs. hosts:** put hardware, disk layout, host-specific containers, and host secret wiring under `hosts/<host>/`. Put reusable features under `modules/{common,darwin,nixos,home}/` and composable role bundles under `modules/*/profiles/`.
- **Style:** keep modules small and single-purpose, prefer deleting code over adding abstractions, comment *why* rather than *what*, and leave `stateVersion` values unchanged.
- **Commits:** keep commits atomic with plain, imperative subject lines (optionally prefixed with a scope like `<component>: ...`) and bodies explaining *why* when non-obvious.
- **Public repo:** never put personal details, secrets, or private host addresses in docs or commit messages.

## Rules for agents

- **Never deploy, activate, install, or connect to hosts.** Do not run `just deploy`, `just deploy-local`, `just switch`, `just install`, `nixos-rebuild`, `darwin-rebuild`, `home-manager switch`, `deploy-rs`, or `ssh`.
- **Never merge pull requests.**
- **Never edit or rekey secrets** (`secrets/`, `just secret`, `just secrets-rekey`).
- **Never disable or bypass Git commit signing** (no `--no-gpg-sign` or config overrides). If signing fails, stop and report.
- **Validate before opening a PR:** run `just format`, `just unit-test`, and `just check-all` (and `just test` when applicable), and state plainly in the PR description and summary what was validated locally and that nothing was deployed or activated.
