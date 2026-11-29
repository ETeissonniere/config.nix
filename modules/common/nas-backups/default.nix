{
  config,
  hostName,
  inputs,
  lib,
  options,
  pkgs,
  ...
}@args:
let
  isDarwin = options ? environment.darwinConfig;
  darwinImpl = import ./darwin.nix args;
  nixosImpl = import ./nixos.nix args;
in
{
  options.services.nas-backups = {
    # NixOS CIFS options
    nasShare = lib.mkOption {
      type = lib.types.nonEmptyStr;
      description = "SMB share where the host's restic repository is stored (NixOS).";
      example = "//nas.local/backups";
    };
    nasCredentials = lib.mkOption {
      type = lib.types.externalPath;
      description = "Runtime path to a mount.cifs credentials file (NixOS).";
    };

    # Darwin SMB + Keychain options
    smbServerHost = lib.mkOption {
      type = lib.types.nonEmptyStr;
      description = "SMB server hostname for the dedicated backup share (Darwin).";
    };
    smbAccount = lib.mkOption {
      type = lib.types.nonEmptyStr;
      description = "Dedicated SMB backup user account (Darwin).";
    };
    smbShare = lib.mkOption {
      type = lib.types.nonEmptyStr;
      description = "Dedicated SMB share name (Darwin).";
    };
    ageSmbPasswordFile = lib.mkOption {
      type = lib.types.path;
      description = "AGE-encrypted SMB password for the dedicated backup account (Darwin).";
    };
    ageIdentityFile = lib.mkOption {
      type = lib.types.str;
      default = "${config.users.users.${config.me.username}.home}/.config/age/identity.key";
      description = "Runtime AGE identity belonging to the primary user (Darwin).";
    };

    jobs = lib.mkOption {
      type = if isDarwin then darwinImpl.jobsType else nixosImpl.jobsType;
      default = { };
      description = "NAS backup jobs.";
    };
  };

  config = if isDarwin then darwinImpl.config else nixosImpl.config;
}
