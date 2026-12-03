host := lowercase(if os() == 'macos' { `scutil --get LocalHostName` } else { `hostname` })
flake := justfile_directory()
nix := "nix --extra-experimental-features 'nix-command flakes'"

default:
    @just --list

# Evaluate the configuration
check target=host:
    {{ nix }} eval "{{ flake }}#configurationPaths.{{ target }}"

# Evaluate all Darwin and NixOS configurations
check-all:
    # Evaluate first so agenix-rekey can register its ciphertext paths in the store.
    {{ nix }} eval --json "{{ flake }}#configurationPaths"
    {{ nix }} flake check --no-build --all-systems "{{ flake }}"

# Run discovered VM tests on this platform
test *args:
    {{ nix }} build "{{ flake }}#tests" --no-link -L {{ args }}

# Build the deployment closure without activating (NixOS), or the Darwin system
build target=host:
    if [ -f "{{ justfile_directory() }}/hosts/{{ target }}/configuration.nix" ]; then \
        {{ nix }} build "{{ flake }}#deploy.nodes.{{ target }}.profiles.system.path" --no-link; \
    else \
        nh darwin build "{{ flake }}" --hostname "{{ target }}"; \
    fi

# Build and activate with nh
switch:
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
install target address *args:
    {{ nix }} run "{{ flake }}#nixos-anywhere" -- --build-on local --flake "{{ flake }}#{{ target }}" --target-host "{{ address }}" {{ args }}

# Build NixOS on the target and deploy with automatic rollback
deploy target *args: (check target)
    {{ nix }} run "{{ flake }}#deploy-rs" -- "{{ flake }}#{{ target }}" --remote-build --skip-checks {{ args }}

# Build NixOS using the local Nix builders and deploy with automatic rollback
deploy-local target *args: (check target)
    {{ nix }} run "{{ flake }}#deploy-rs" -- "{{ flake }}#{{ target }}" --skip-checks {{ args }}

# Edit a secret with $EDITOR (defaults to nvim)
secret name:
    EDITOR="${EDITOR:-nvim}" {{ nix }} run "{{ flake }}#agenix-edit-view" -- edit "secrets/{{ name }}.age"

# Refresh host ciphertext after editing secrets or changing host recipients
secrets-rekey:
    {{ nix }} run "{{ flake }}#agenix-rekey"

# Sign in to GitHub and register this Mac's SSH key for authentication and signing
setup-github:
    fish "{{ justfile_directory() }}/scripts/postinstall/github-setup.fish"

# After first activation, create the age identity and print the public keys
mac-keys target=host:
    {{ nix }} shell --inputs-from "{{ flake }}" nixpkgs#age-plugin-se --command bash "{{ justfile_directory() }}/scripts/provision/mac-keys.sh" "{{ target }}"
