{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  rex = inputs.rex.packages.${pkgs.stdenv.hostPlatform.system}.rex;
  skills = lib.mkIf config.programs.rex.enable {
    rex = pkgs.runCommand "rex-skill" { } ''
      HOME=$TMPDIR ${rex}/bin/rex --autostart=false skill setup
      cp -r $TMPDIR/.agents/skills/rex $out
    '';
  };
in
{
  imports = [
    ./t3.nix
  ];

  config = {
    programs.claude-code = {
      enable = true;
      inherit skills;
      mutableSettings = true;
      settings.attribution = {
        commit = "";
        pr = "";
        sessionUrl = false;
      };
    };

    programs.codex = {
      enable = true;
      inherit skills;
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
      inherit skills;
      package = pkgs.antigravity-cli;
      mutableSettings = true;
      settings = {
        enableTerminalSandbox = lib.mkDefault true;
        toolPermission = lib.mkDefault "proceed-in-sandbox";
      };
    };

    # agy's terminal sandbox only mounts FHS paths, so on NixOS every command fails to start in it
    # (google-antigravity/antigravity-cli#1753). The grants go in config/config.json, which T3 Code
    # leaves alone when it rewrites the settings.json of its own agy profiles.
    home.activation.antigravityNixSandbox =
      let
        home = config.home.homeDirectory;
        grants = pkgs.writeText "antigravity-grants.json" (
          builtins.toJSON {
            allow = [
              "read_file(/nix/store)"
              "read_file(/nix/var/nix/daemon-socket)"
              "read_file(/run/current-system/sw)"
              "read_file(${home}/.cargo)"
              "read_file(${home}/Developer)"
              "command(gh)"
            ];
            ask = [
              "command(gh auth)"
              "command(gh pr merge)"
              "command(gh repo delete)"
            ];
          }
        );
        mergeGrants = ''
          (.[0] // {})
          | .userSettings.globalPermissionGrants.allow |= ((. // []) + $grants[0].allow | unique)
          | .userSettings.globalPermissionGrants.ask |= ((. // []) + $grants[0].ask | unique)
        '';
      in
      lib.hm.dag.entryAfter [ "linkGeneration" ] ''
        for dir in "$HOME/.gemini" "$HOME"/.t3/userdata/providers/antigravity/*; do
          [ -d "$dir" ] || continue
          file="$dir/config/config.json"
          current="$file"
          [ -f "$current" ] || current=/dev/null
          json=$(${lib.getExe pkgs.jq} -s --slurpfile grants ${grants} ${lib.escapeShellArg mergeGrants} "$current")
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
      linkTo ./agents/AGENTS.md [
        ".agents/AGENTS.md"
        ".codex/AGENTS.md"
        ".claude/CLAUDE.md"
        ".gemini/GEMINI.md"
      ];
  };
}
