{
  lib,
  osConfig ? { },
  ...
}:
let
  homeRelativePaths =
    description:
    lib.mkOption {
      type = lib.types.listOf lib.types.nonEmptyStr;
      default = [ ];
      description = "${description} Relative to the home directory.";
    };
in
{
  options.home.persistence = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = osConfig.boot.isContainer or false || osConfig.preservation.enable or false;
      description = "Whether home is wiped on restart, so only the declared directories survive.";
    };
    directories = homeRelativePaths "Directories that keep their contents across restarts.";
    backup = {
      subpaths = homeRelativePaths "Paths inside persisted directories to back up instead of their whole directory.";
      exclude = homeRelativePaths "Restic exclude patterns for backups of persisted directories.";
      sqlite = homeRelativePaths "SQLite databases, with optional * wildcards, to snapshot online before backups.";
    };
  };
}
