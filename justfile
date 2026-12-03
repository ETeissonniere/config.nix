host := lowercase(if os() == 'macos' { `scutil --get LocalHostName` } else { `hostname` })
flake := justfile_directory()
nix := "nix --extra-experimental-features 'nix-command flakes'"

default:
    @just --list

# Evaluate the configuration
check target=host:
    {{ nix }} eval "{{ flake }}#configurationPaths.{{ target }}"

# Evaluate the system every host deploys; `just test` covers the VM tests
check-all workers=num_cpus() worker_memory="":
    #!/usr/bin/env bash
    set -euo pipefail
    tools() {
        {{ nix }} shell --inputs-from "{{ flake }}" nixpkgs#nix-eval-jobs nixpkgs#jq --command "$@"
    }
    worker_memory={{ worker_memory }}
    if [ -z "$worker_memory" ]; then
        if [ -r /proc/meminfo ]; then
            ram=$(awk '/MemTotal/ { print int($2 / 1024) }' /proc/meminfo)
        else
            ram=$(($(sysctl -n hw.memsize) / 1048576))
        fi
        worker_memory=$((ram * 3 / 4 / {{ workers }}))
    fi
    results=$(tools nix-eval-jobs --flake "{{ flake }}#hostChecks" --option eval-cache false \
        --workers {{ workers }} --max-memory-size "$worker_memory" \
        | tools jq -r '"\(.attr): \(.error // "ok")"' | tee /dev/stderr)
    # nix-eval-jobs reports evaluation errors in its output and still exits 0.
    ! grep -qv ': ok$' <<< "$results"

# Run fast eval-time unit tests with nix-unit
unit-test *args:
    {{ nix }} shell --inputs-from "{{ flake }}" nixpkgs#nix-unit --command nix-unit --flake "{{ flake }}#unitTests" {{ args }}

# Run discovered VM tests on this platform
vm-test *args:
    {{ nix }} build "{{ flake }}#tests" --no-link -L {{ args }}

# Run unit tests and VM tests
test *args: unit-test (vm-test args)

# Build the deployment closure without activating (NixOS), or the Darwin system
build target=host:
    if [ -f "{{ justfile_directory() }}/hosts/{{ target }}/configuration.nix" ]; then \
        {{ nix }} build "{{ flake }}#deploy.nodes.{{ target }}.profiles.system.path" --no-link; \
    else \
        nh darwin build "{{ flake }}" --hostname "{{ target }}"; \
    fi

# Deploying, activating, installing, and editing secrets stay with a person
[private]
human-only:
    @if [ -n "${CLAUDECODE:-}${CODEX_THREAD_ID:-}${AI_AGENT:-}" ]; then echo "error: agents must not run this recipe; leave it to a person" >&2; exit 1; fi

# Build and activate with nh
switch: human-only
    nh darwin switch "{{ flake }}" --hostname "{{ host }}"

# Update all flake inputs together and refresh the Caddy plugin hash
update:
    {{ nix }} flake update --flake "{{ flake }}"

    # The plugin hash depends on the nixpkgs Caddy version.
    {{ nix }} run "{{ flake }}#update-caddy-cloudflare"

# Update one owned package and build it, unless it opts out of CI builds
update-package name:
    {{ nix }} run "{{ flake }}#update-{{ name }}"
    {{ nix }} fmt -- --tree-root "{{ justfile_directory() }}" "{{ justfile_directory() }}/packages/{{ name }}"
    if [ "$({{ nix }} eval --json "{{ flake }}#{{ name }}.meta.hydraPlatforms" 2>/dev/null)" != "[]" ]; then \
        {{ nix }} build "{{ flake }}#{{ name }}" --no-link; \
    fi

# Format Nix files and recipes
format:
    just --fmt
    {{ nix }} fmt -- --tree-root "{{ justfile_directory() }}"

# Install on an empty machine; this ERASES the disks configured for the host
[confirm('This erases the target disks. Have you checked the address and host disk configuration?')]
install target address *args: human-only
    {{ nix }} run "{{ flake }}#nixos-anywhere" -- --build-on local --flake "{{ flake }}#{{ target }}" --target-host "{{ address }}" {{ args }}

# Build NixOS on the target and deploy with automatic rollback
deploy target *args: human-only (check target)
    {{ nix }} run "{{ flake }}#deploy-rs" -- "{{ flake }}#{{ target }}" --remote-build --skip-checks {{ args }}

# Build NixOS using the local Nix builders and deploy with automatic rollback
deploy-local target *args: human-only (check target)
    {{ nix }} run "{{ flake }}#deploy-rs" -- "{{ flake }}#{{ target }}" --skip-checks {{ args }}

# Edit a secret with $EDITOR (defaults to nvim)
secret name: human-only
    EDITOR="${EDITOR:-nvim}" {{ nix }} run "{{ flake }}#agenix-edit-view" -- edit "secrets/{{ name }}.age"

# Refresh host ciphertext after editing secrets or changing host recipients
secrets-rekey: human-only
    {{ nix }} run "{{ flake }}#agenix-rekey"

# Sign in to GitHub and register this Mac's SSH key for authentication and signing
setup-github:
    fish "{{ justfile_directory() }}/scripts/postinstall/github-setup.fish"

# After first activation, create the age identity and print the public keys
mac-keys target=host:
    {{ nix }} shell --inputs-from "{{ flake }}" nixpkgs#age-plugin-se --command bash "{{ justfile_directory() }}/scripts/provision/mac-keys.sh" "{{ target }}"

# Fail when docs, or commit messages since `base`, contain a private address
check-public base="origin/master":
    #!/usr/bin/env bash
    set -euo pipefail
    cd "{{ flake }}"
    private='\b(10\.[0-9]+\.[0-9]+\.[0-9]+|192\.168\.[0-9]+\.[0-9]+|172\.(1[6-9]|2[0-9]|3[01])\.[0-9]+\.[0-9]+|100\.(6[4-9]|[7-9][0-9]|1[01][0-9]|12[0-7])\.[0-9]+\.[0-9]+)\b'
    ! { git grep -nE "$private" -- '*.md' || true; git log --format='commit %h: %B' "{{ base }}..HEAD" | grep -E "$private" || true; } | grep .
