{ config, ... }:
let
  home = "/home/${config.me.username}";
  t3Root = "${home}/.t3/userdata";
in
{
  containers.slopcannon = {
    network = {
      role = "lan";
      hostnames."t3.teiss.org" = 3773;
    };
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
        "/var/log"
      ];
    };
    backup = {
      enable = true;
      # Listing what to keep stops new tool caches and model downloads in home from growing the backup.
      subpaths = [
        "${home}/.claude"
        "${home}/.claude.json"
        "${home}/.codex"
        "${t3Root}"
        "${home}/.gemini/antigravity-cli"
        "${home}/.config"
        "${home}/Developer"
      ];
      # Live backup: stopping slopcannon would kill long-lived agent sessions and T3 Code.
      sqlite = [
        "${home}/.codex/*.sqlite"
        "${home}/.gemini/antigravity-cli/conversation_summaries.db"
        "${t3Root}/state*.sqlite"
        "${t3Root}/providers/antigravity/*/antigravity-acp/conversation_summaries.db"
      ];
      exclude = [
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
        "${t3Root}/antigravity-tmp"
        "${t3Root}/caches"
        "${t3Root}/provider-processes"
        "${t3Root}/server-browser"
        "${t3Root}/providers/antigravity/*/antigravity-acp/bin"
        "${t3Root}/providers/antigravity/*/antigravity-acp/builtin"
        "${t3Root}/providers/antigravity/*/antigravity-acp/cache"
        "${t3Root}/providers/antigravity/*/antigravity-acp/crashes"
        "${home}/Developer/**/.direnv"
        "${home}/Developer/**/.venv"
        "${home}/Developer/**/node_modules"
        "${home}/Developer/**/result"
        "${home}/Developer/**/target"
      ];
    };
  };
}
