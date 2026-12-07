{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.ai;
  agents = {
    claude-code = "Claude Code";
    codex = "Codex";
    antigravity-cli = "Antigravity CLI";
  };
  rex = inputs.rex.packages.${pkgs.stdenv.hostPlatform.system}.rex;
  rexSkill = pkgs.runCommand "rex-skill" { } ''
    HOME=$TMPDIR ${rex}/bin/rex --autostart=false skill setup
    cp -r $TMPDIR/.agents/skills/rex $out
  '';
in
{
  options.programs.ai =
    lib.mapAttrs (_: description: {
      enable = lib.mkEnableOption description;
    }) agents
    // {
      skills = lib.mkOption {
        type = lib.types.attrsOf lib.types.path;
        default = { };
        description = "Agent skills mapped from skill name to skill directory, shared across enabled agents.";
      };
    };

  config = {
    assertions = lib.mapAttrsToList (name: path: {
      assertion = !lib.isPath path || lib.pathIsDirectory path;
      message = "`programs.ai.skills.${name}` must be a directory.";
    }) cfg.skills;

    programs =
      lib.mapAttrs (
        name: _:
        lib.mkIf cfg.${name}.enable {
          enable = true;
          skills = lib.mkIf (cfg.skills != { }) cfg.skills;
        }
      ) agents
      // {
        ai.skills.rex = lib.mkIf config.programs.rex.enable rexSkill;
      };
  };
}
