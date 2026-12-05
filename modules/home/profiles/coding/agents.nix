{
  config,
  lib,
  pkgs,
  ...
}:
{
  imports = [
    ./t3.nix
  ];

  config = {
    programs.ai = {
      claude-code.enable = true;
      codex.enable = true;
      antigravity-cli.enable = true;
    };

    programs.claude-code = {
      mutableSettings = true;
      settings.attribution = {
        commit = "";
        pr = "";
        sessionUrl = false;
      };
    };

    programs.codex = {
      mutableSettings = true;
      settings = {
        approval_policy = lib.mkDefault "on-request";
        approvals_reviewer = lib.mkDefault "auto_review";
        commit_attribution = "";
        desktop.git-branch-prefix = "";
        sandbox_mode = lib.mkDefault "workspace-write";
      };
    };

    programs.antigravity-cli = {
      package = pkgs.antigravity-cli;
      mutableSettings = true;
      settings = {
        enableTerminalSandbox = lib.mkDefault true;
        toolPermission = lib.mkDefault "proceed-in-sandbox";
      };
    };

    # agy's terminal sandbox only mounts FHS paths, so on NixOS every command fails to start in it
    # (google-antigravity/antigravity-cli#1753). Grant reads of the store in config/config.json, which
    # T3 Code leaves alone when it rewrites the settings.json of its own agy profiles. Cargo keeps its
    # registry and toolchain shims in CARGO_HOME, outside the workspace the sandbox allows.
    home.activation.antigravityNixSandbox = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      for dir in "$HOME/.gemini" "$HOME"/.t3/userdata/providers/antigravity/*; do
        [ -d "$dir" ] || continue
        file="$dir/config/config.json"
        current="$file"
        [ -f "$current" ] || current=/dev/null
        json=$(${lib.getExe pkgs.jq} -s --arg cargo "${
          config.home.sessionVariables.CARGO_HOME or "$HOME/.cargo"
        }" '(.[0] // {})
          | .userSettings.globalPermissionGrants.allow |= ((. // []) + ["read_file(/nix/store)", "read_file(/run/current-system/sw)", "read_file(\($cargo))"] | unique)' "$current")
        run mkdir -p "$dir/config"
        run --silence tee "$file" <<< "$json"
        run chmod 600 "$file"
      done
    '';

    home.persistence = lib.mkMerge [
      (lib.mkIf config.programs.claude-code.enable {
        directories = [ ".claude" ];
        backup.exclude = map (path: ".claude/${path}") [
          ".credentials.json"
          "sessions/*.key"
          "backups"
          "bridge-spawn"
          "cache"
          "plugins"
          "shell-snapshots"
          "telemetry"
        ];
      })
      (lib.mkIf config.programs.codex.enable {
        directories = [ ".codex" ];
        backup = {
          sqlite = [ ".codex/*.sqlite" ];
          exclude = map (path: ".codex/${path}") [
            "auth.json"
            "auth.json.lock"
            "auth.lock"
            "logs_*.sqlite*"
            ".tmp"
            "app-server-*"
            "cache"
            "plugins"
            "shell_snapshots"
            "tmp"
            "worktrees"
          ];
        };
      })
      (lib.mkIf config.programs.antigravity-cli.enable {
        directories = [ ".gemini" ];
        backup = {
          paths = [ ".gemini/antigravity-cli" ];
          sqlite = [
            ".gemini/antigravity-cli/conversation_summaries.db"
            ".gemini/antigravity-cli/conversations/*.db"
          ];
          exclude = map (path: ".gemini/antigravity-cli/${path}") [
            "antigravity-oauth-token"
            "bin"
            "builtin"
            "cache"
            "crashes"
            "log"
          ];
        };
      })
    ];
    # Claude Code writes through the link, so its global config lives in the persisted ~/.claude.
    systemd.user.tmpfiles.rules = lib.mkIf (
      config.programs.claude-code.enable && config.home.persistence.enable
    ) [ "L %h/.claude.json - - - - %h/.claude/.claude.json" ];

    home.file =
      let
        linkTo =
          source: paths:
          lib.genAttrs paths (_: {
            inherit source;
          });
      in
      linkTo ./agents/AGENTS.md [
        ".agents/AGENTS.md"
        ".codex/AGENTS.md"
        ".claude/CLAUDE.md"
        ".gemini/GEMINI.md"
      ];
  };
}
