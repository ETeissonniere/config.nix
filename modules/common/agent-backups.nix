{
  config,
  hostName,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.agent-backups;
  home = cfg.homeDir;
  sqliteStageDir = "/persist/agent-backups-sqlite";
  t3Root = "${home}/.t3/userdata";

  agentPaths = [
    "${home}/.claude"
    "${home}/.codex"
    "${home}/.gemini/antigravity-cli"
    t3Root
    sqliteStageDir
  ];

  # Anchor excludes to real agent directories so patterns never match ancestor or project subdirs.
  agentExcludes = [
    "${home}/.claude/.credentials.json"
    "${home}/.claude/backups"
    "${home}/.claude/bridge-spawn"
    "${home}/.claude/cache"
    "${home}/.claude/plugins"
    "${home}/.claude/sessions/*.key"
    "${home}/.claude/shell-snapshots"
    "${home}/.claude/telemetry"
    "${home}/.codex/app-server-*"
    "${home}/.codex/auth.json"
    "${home}/.codex/auth.json.lock"
    "${home}/.codex/auth.lock"
    "${home}/.codex/cache"
    "${home}/.codex/plugins"
    "${home}/.codex/shell_snapshots"
    "${home}/.codex/tmp"
    "${home}/.codex/.tmp"
    "${home}/.codex/worktrees"
    "${home}/.codex/*.sqlite*"
    "${home}/.gemini/antigravity-cli/antigravity-oauth-token"
    "${home}/.gemini/antigravity-cli/bin"
    "${home}/.gemini/antigravity-cli/builtin"
    "${home}/.gemini/antigravity-cli/cache"
    "${home}/.gemini/antigravity-cli/conversation_summaries.db*"
    "${home}/.gemini/antigravity-cli/crashes"
    "${t3Root}/antigravity-tmp"
    "${t3Root}/caches"
    "${t3Root}/provider-processes"
    "${t3Root}/secrets"
    "${t3Root}/server-browser"
    "${t3Root}/state*.sqlite*"
    "${t3Root}/providers/antigravity/*/antigravity-acp/antigravity-oauth-token"
    "${t3Root}/providers/antigravity/*/antigravity-acp/bin"
    "${t3Root}/providers/antigravity/*/antigravity-acp/builtin"
    "${t3Root}/providers/antigravity/*/antigravity-acp/cache"
    "${t3Root}/providers/antigravity/*/antigravity-acp/conversation_summaries.db*"
    "${t3Root}/providers/antigravity/*/antigravity-acp/crashes"
  ];

  # Take consistent online SQLite backups without writing into the live agent directories.
  prepareSqlite = ''
    stage=${lib.escapeShellArg sqliteStageDir}
    sqlite=${pkgs.sqlite}/bin/sqlite3
    rm -rf -- "$stage"
    mkdir -p -m 0700 -- "$stage"

    snapshot_sqlite() {
      src="$1"
      dst="$2"
      [ -f "$src" ] || return 0
      mkdir -p -- "$(dirname "$dst")"
      rm -f -- "$dst"
      if ! "$sqlite" "file:''${src}?mode=ro" ".timeout 30000" ".backup '$dst'" 2>/dev/null; then
        tmp=$(mktemp -d)
        cp -p -- "$src" "$tmp/db"
        [ -f "''${src}-wal" ] && cp -p -- "''${src}-wal" "$tmp/db-wal" || true
        [ -f "''${src}-shm" ] && cp -p -- "''${src}-shm" "$tmp/db-shm" || true
        "$sqlite" "$tmp/db" ".timeout 30000" ".backup '$dst'"
        rm -rf -- "$tmp"
      fi
    }

    for db in ${lib.escapeShellArg home}/.codex/*.sqlite; do
      if [ -f "$db" ]; then
        snapshot_sqlite "$db" "$stage/codex/$(basename "$db")"
      fi
    done
    snapshot_sqlite \
      ${lib.escapeShellArg "${home}/.gemini/antigravity-cli/conversation_summaries.db"} \
      "$stage/antigravity-cli/conversation_summaries.db"

    for db in ${lib.escapeShellArg t3Root}/state*.sqlite; do
      if [ -f "$db" ]; then
        snapshot_sqlite "$db" "$stage/t3/$(basename "$db")"
      fi
    done
    for db in ${lib.escapeShellArg t3Root}/providers/antigravity/*/antigravity-acp/conversation_summaries.db; do
      if [ -f "$db" ]; then
        id=$(basename "$(dirname "$(dirname "$db")")")
        snapshot_sqlite "$db" "$stage/t3-antigravity/$id/conversation_summaries.db"
      fi
    done
  '';

  cleanupSqlite = "rm -rf -- ${lib.escapeShellArg sqliteStageDir}";
in
{
  imports = [ ./nas-backups ];

  options.services.agent-backups = {
    enable = lib.mkEnableOption "periodic encrypted NAS backups of AI agent chats, memories, and traces";
    homeDir = lib.mkOption {
      type = lib.types.nonEmptyStr;
      default = config.users.users.${config.me.username}.home;
      description = "Home directory containing local coding agent state.";
    };
    hostLabel = lib.mkOption {
      type = lib.types.nonEmptyStr;
      default = hostName;
      description = "Host name recorded in Restic snapshots.";
    };
    encryptionKeyFile = lib.mkOption {
      type = lib.types.externalPath;
      description = "Runtime path to the Restic repository encryption key file.";
    };
  };

  config = lib.mkIf cfg.enable {
    services.nas-backups.jobs.agents = {
      encryptionKeyFile = cfg.encryptionKeyFile;
      exclude = agentExcludes;
      extraBackupArgs = [
        "--host"
        cfg.hostLabel
        "--tag"
        "agents"
      ];
      pruneOpts = [
        "--group-by host,tags"
        "--keep-hourly 24"
        "--keep-daily 14"
        "--keep-weekly 8"
        "--keep-monthly 12"
      ];
      backupPrepareCommand = prepareSqlite;
      backupCleanupCommand = cleanupSqlite;
      dynamicFilesFrom = ''
        for p in ${lib.escapeShellArgs agentPaths}; do
          if [ -e "$p" ]; then
            printf '%s\n' "$p"
          fi
        done
      '';
      timerConfig = {
        OnCalendar = "hourly";
        RandomizedDelaySec = "10min";
        Persistent = true;
      };
      checkOpts = [ ];
    };

    # Restic exits 3 when a live agent removes a file mid-backup.
    systemd.services.restic-backups-agents.serviceConfig.SuccessExitStatus = 3;
  };
}
