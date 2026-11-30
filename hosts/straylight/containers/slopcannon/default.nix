{
  config,
  inputs,
  ...
}:
let
  inherit (config.me) username sshKeys;
  home = "/home/${username}";
  t3Root = "${home}/.t3/userdata";
in
{
  containers.slopcannon = {
    # Also bounds in-place switches, and home-manager activation can outlast the default minute.
    timeoutStartSec = "5min";
    limits = {
      MemoryMax = "48G";
      CPUQuota = "800%";
      TasksMax = 4096;
    };
    nvidia.enable = true;
    allowedDevices = [
      {
        node = "/dev/kvm";
        modifier = "rw";
      }
    ];
    bindMounts."/dev/kvm".isReadOnly = false;
    persistence = {
      directory = "/data/slopcannon";
      directories = [
        "/home"
        "/etc/ssh"
        "/var/lib/caddy"
        "/var/log"
      ];
    };
    backup = {
      enable = true;
      # Live backup: stopping slopcannon would kill long-lived agent sessions and T3 Code.
      sqlite = [
        "${home}/.codex/*.sqlite"
        "${home}/.gemini/antigravity-cli/conversation_summaries.db"
        "${t3Root}/state*.sqlite"
        "${t3Root}/providers/antigravity/*/antigravity-acp/conversation_summaries.db"
      ];
      stopWhileCopying = false;
      exclude = [
        # Reproducible ACME certificates.
        "/var/lib/caddy"
        # Credentials and session keys.
        "${home}/.ssh"
        "${home}/.aws"
        "${home}/.claude/.credentials.json"
        "${home}/.claude/sessions/*.key"
        "${home}/.codex/auth.json"
        "${home}/.codex/auth.json.lock"
        "${home}/.codex/auth.lock"
        "${home}/.config/gh/hosts.yml"
        "${home}/.gemini/antigravity-cli/antigravity-oauth-token"
        "${home}/.git-credentials"
        "${t3Root}/providers/antigravity/*/antigravity-acp/antigravity-oauth-token"
        "${t3Root}/secrets"
        # Agent runtime state, caches, worktrees, and downloaded binaries.
        "${home}/.codex/logs_*.sqlite*"
        "${home}/.local/share/claude"
        "${home}/.t3/tools"
        "${home}/.t3/runtime"
        "${home}/.t3/scratch"
        "${home}/.kani"
        "${home}/.claude/backups"
        "${home}/.claude/bridge-spawn"
        "${home}/.claude/cache"
        "${home}/.claude/plugins"
        "${home}/.claude/shell-snapshots"
        "${home}/.claude/telemetry"
        "${home}/.codex/.tmp"
        "${home}/.codex/app-server-*"
        "${home}/.codex/cache"
        "${home}/.codex/plugins"
        "${home}/.codex/shell_snapshots"
        "${home}/.codex/tmp"
        "${home}/.codex/worktrees"
        "${home}/.gemini/antigravity-cli/bin"
        "${home}/.gemini/antigravity-cli/builtin"
        "${home}/.gemini/antigravity-cli/cache"
        "${home}/.gemini/antigravity-cli/crashes"
        "${home}/.t3/worktrees"
        "${t3Root}/antigravity-tmp"
        "${t3Root}/caches"
        "${t3Root}/provider-processes"
        "${t3Root}/server-browser"
        "${t3Root}/providers/antigravity/*/antigravity-acp/bin"
        "${t3Root}/providers/antigravity/*/antigravity-acp/builtin"
        "${t3Root}/providers/antigravity/*/antigravity-acp/cache"
        "${t3Root}/providers/antigravity/*/antigravity-acp/crashes"
        # General caches, downloaded toolchains/LSPs, and reproducible build trees.
        "${home}/.cache"
        "${home}/.cargo/advisory-db"
        "${home}/.cargo/git"
        "${home}/.cargo/registry"
        "${home}/.local/share/Trash"
        "${home}/.local/share/uv"
        "${home}/.local/share/zed"
        "${home}/.local/state/nix"
        "${home}/.npm"
        "${home}/.zed_server"
        "${home}/Developer/**/.direnv"
        "${home}/Developer/**/.venv"
        "${home}/Developer/**/__pycache__"
        "${home}/Developer/**/node_modules"
        "${home}/Developer/**/target"
      ];
    };
    secrets = [ config.age.secrets.slopcannon-caddy-environment ];
    config = {
      imports = [
        inputs.self.lib.commonModules.profiles.base
        inputs.self.nixosModules.ssh-server
        inputs.self.nixosModules.profiles.reverse-proxy
        inputs.home-manager.nixosModules.home-manager
        # The Codex sandbox needs a workaround to run in the systemd-nspawn container.
        ./codex-fixes.nix
        ./microvm-network-tests.nix
      ];
      me = { inherit username sshKeys; };
      users.users.${username} = {
        isNormalUser = true;
        uid = 1000;
        homeMode = "700";
        # So the T3 Code server runs even without an SSH session.
        linger = true;
      };
      # Agents do not need sudo; change the environment through a host Nix rebuild.
      security.sudo.enable = false;
      services.caddy = {
        environmentFile = "/run/secrets/slopcannon-caddy-environment";
        virtualHosts."t3.teiss.org".extraConfig = ''
          # T3's default port; the T3 user service listens only on loopback.
          reverse_proxy 127.0.0.1:3773
        '';
      };
      # Let LAN clients reach development servers without per-project port rules.
      networking.firewall.trustedInterfaces = [ "eth0" ];
      # Prevent inadvertent access to the client laptop's SSH agent from the container.
      services.openssh.settings.AllowAgentForwarding = false;
      # Support Zed's downloaded language servers and other Linux binaries.
      programs.nix-ld.enable = true;
      users.mutableUsers = false;
      users.allowNoPasswordLogin = true;

      home-manager.users.${username} = {
        imports = [ inputs.self.homeModules.profiles.coding ];
        services.t3-remote-control.enable = true;
        home.stateVersion = "26.05";
      };
    };
  };
}
