{ config, ... }:
let
  state = "/data/slopcannon";
  home = "${state}/home/${config.me.username}";
  t3Root = "${home}/.t3/userdata";
  antigravity = "${t3Root}/providers/antigravity/*/antigravity-acp";
in
{
  imports = [ ./serial.nix ];

  systemd.services."container@slopcannon" = {
    reloadIfChanged = true;
    serviceConfig = {
      MemoryMax = "48G";
      CPUQuota = "800%";
      TasksMax = 4096;
    };
  };

  # Snapshots guard against a bad afternoon; the curated backup below is what leaves the machine.
  storage.datasets."data/slopcannon".snapshots = "hourly";

  containers.slopcannon = {
    network = {
      role = "lan";
      hostnames."t3.teiss.org" = 3773;
    };
    # Also bounds in-place switches, and home-manager activation can outlast the default minute.
    timeoutStartSec = "5min";
    nvidia.enable = true;
    devices = [ "/dev/kvm" ];
    bindMounts."/models" = config.containers.slopkiddy.bindMounts."/models";
    stateDirectory = state;
    volumes = {
      "/home" = "${state}/home";
      "/etc/ssh" = "${state}/etc/ssh";
      "/var/log" = "${state}/var/log";
    };
    backup = {
      paths = [
        "${state}/var/lib/nixos"
        "${state}/etc/ssh"
        "${home}/.claude"
        "${home}/.claude.json"
        "${home}/.codex"
        "${home}/.config"
        "${home}/.gemini"
        t3Root
      ];
      # Live backup: stopping slopcannon would kill long-lived agent sessions and T3 Code.
      sqlite = [
        "${home}/.codex/*.sqlite"
        "${home}/.gemini/antigravity-cli/conversation_summaries.db"
        "${home}/.gemini/antigravity-cli/conversations/*.db"
        "${t3Root}/*.sqlite"
        "${antigravity}/conversation_summaries.db"
        "${antigravity}/conversations/*.db"
      ];
      exclude = [
        "${home}/.claude/.credentials.json"
        "${home}/.claude/sessions/*.key"
        "${home}/.codex/auth.json"
        "${home}/.codex/auth.json.lock"
        "${home}/.codex/auth.lock"
        "${home}/.config/gh/hosts.yml"
        "antigravity-oauth-token"
        "${t3Root}/secrets"
        "${home}/.codex/logs_*.sqlite*"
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
        "${home}/.gemini/antigravity-cli/log"
        "${t3Root}/antigravity-tmp"
        "${t3Root}/caches"
        "${t3Root}/logs"
        "${t3Root}/provider-processes"
        "${t3Root}/server-browser"
        "${t3Root}/server-owner.sqlite"
        "${t3Root}/providers/antigravity/*/usage-home"
        "${antigravity}/bin"
        "${antigravity}/brain/*/scratch"
        "${antigravity}/builtin"
        "${antigravity}/cache"
        "${antigravity}/crashes"
        "${antigravity}/log"
        "${antigravity}/worktrees"
      ];
    };
  };
}
