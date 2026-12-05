{ config, lib, ... }:
{
  home.persistence = {
    directories = [ "Developer" ];
    # Rebuildable output and agent worktrees, at any depth.
    backup.exclude = map (name: "Developer/**/${name}") [
      ".claude/worktrees"
      ".direnv"
      ".venv"
      "node_modules"
      "result"
      "target"
    ];
  };
  home.activation.createDeveloperDirectory = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run mkdir -p ${lib.escapeShellArg "${config.home.homeDirectory}/Developer"}
  '';
}
