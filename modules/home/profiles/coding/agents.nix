{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  antigravity-cli =
    assert lib.assertMsg (lib.versionOlder pkgs.antigravity-cli.version "1.5.21")
      "nixpkgs has antigravity-cli 1.5.21 or newer: drop the nixpkgs-antigravity input.";
    pkgs.callPackage "${inputs.nixpkgs-antigravity}/pkgs/by-name/an/antigravity-cli/package.nix" { };
in
{
  imports = [
    ./t3.nix
  ];

  config = {
    programs.claude-code = {
      enable = true;
      mutableSettings = true;
      settings.attribution = {
        commit = "";
        pr = "";
        sessionUrl = false;
      };
    };

    programs.codex = {
      enable = true;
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
      enable = true;
      package = antigravity-cli;
      mutableSettings = true;
      settings = {
        enableTerminalSandbox = lib.mkDefault true;
        toolPermission = lib.mkDefault "proceed-in-sandbox";
      };
    };

    # agy's terminal sandbox only mounts FHS paths, so on NixOS every command fails to start in it
    # (google-antigravity/antigravity-cli#1753). Grant reads of the store in config/config.json, which
    # T3 Code leaves alone when it rewrites the settings.json of its own agy profiles.
    home.activation.antigravityNixSandbox = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      for dir in "$HOME/.gemini" "$HOME"/.t3/userdata/providers/antigravity/*; do
        [ -d "$dir" ] || continue
        file="$dir/config/config.json"
        current="$file"
        [ -f "$current" ] || current=/dev/null
        json=$(${lib.getExe pkgs.jq} -s '(.[0] // {})
          | .userSettings.globalPermissionGrants.allow |= ((. // []) + ["read_file(/nix/store)", "read_file(/run/current-system/sw)"] | unique)' "$current")
        run mkdir -p "$dir/config"
        run --silence tee "$file" <<< "$json"
        run chmod 600 "$file"
      done
    '';

    home.file =
      let
        linkTo =
          source: paths:
          lib.genAttrs paths (_: {
            inherit source;
          });
      in
      {
        ".agents/skills" = {
          source = ./agents/skills;
          recursive = true;
        };
      }
      // linkTo ./agents/AGENTS.md [
        ".agents/AGENTS.md"
        ".codex/AGENTS.md"
        ".claude/CLAUDE.md"
        ".gemini/GEMINI.md"
      ]
      // linkTo (config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/.agents/skills") [
        ".claude/skills"
        ".gemini/antigravity-cli/skills"
      ];
  };
}
