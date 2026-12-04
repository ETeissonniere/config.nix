# AGENTS.md

NixOS, nix-darwin, and Home Manager flake. `just --list` shows the commands.

Never deploy to, activate on, or install hosts, merge pull requests, or edit or rekey secrets. `ssh` to hosts is for read-only checks such as logs, unit status, and versions; never change state over it. Leave `stateVersion` values unchanged.
