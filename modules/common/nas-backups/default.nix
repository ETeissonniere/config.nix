{
  config,
  lib,
  options,
  pkgs,
  ...
}@args:
let
  nixosImpl = import ./nixos.nix args;
in
{
  options.services.nas-backups = {
    nasShare = lib.mkOption {
      type = lib.types.nonEmptyStr;
      description = "SMB share where the host's restic repository is stored.";
      example = "//nas.local/backups";
    };
    nasCredentials = lib.mkOption {
      type = lib.types.externalPath;
      description = "Runtime path to a mount.cifs credentials file.";
    };
    jobs = lib.mkOption {
      type = nixosImpl.jobsType;
      default = { };
      description = "NAS backup jobs, each configured with services.restic.backups options.";
    };
  };

  config = nixosImpl.config;
}
