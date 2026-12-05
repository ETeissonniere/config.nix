{ config, lib, ... }:
let
  cfg = config.home.persistence;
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
    # Modules declare their directories unconditionally; the declarations do nothing until this is set.
    enable = lib.mkEnableOption "an ephemeral home where only the declared directories survive restarts, persisted and backed up by the container host";
    directories = homeRelativePaths "Directories that keep their contents across restarts.";
    backup = {
      paths = homeRelativePaths "Paths inside persisted directories to back up instead of their whole directory.";
      exclude = homeRelativePaths "Restic exclude patterns for backups of persisted directories.";
      sqlite = homeRelativePaths "SQLite databases, with optional * wildcards, to snapshot online before backups.";
    };
    cacheDirectory = lib.mkOption {
      type = lib.types.nullOr lib.types.nonEmptyStr;
      default = null;
      example = "/var/tmp/alice";
      description = "Absolute directory for tool caches, so they stay out of the ephemeral home.";
    };
  };

  config = lib.mkIf (cfg.enable && cfg.cacheDirectory != null) (
    let
      variables = {
        XDG_CACHE_HOME = "${cfg.cacheDirectory}/cache";
        # These tools ignore XDG_CACHE_HOME.
        CARGO_HOME = "${cfg.cacheDirectory}/cargo";
        CUDA_CACHE_PATH = "${cfg.cacheDirectory}/cache/nv";
        KANI_HOME = "${cfg.cacheDirectory}/kani";
      };
    in
    {
      home.sessionVariables = variables;
      # User services, such as agent servers, run outside login shells.
      systemd.user.sessionVariables = variables;
      systemd.user.tmpfiles.rules = [ "d ${cfg.cacheDirectory} 0700 - - -" ];
    }
  );
}
