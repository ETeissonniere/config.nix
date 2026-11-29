{
  config,
  inputs,
  lib,
  ...
}:
let
  cfg = config.workstation;
in
{
  imports = [
    ./apps.nix
    ./dock.nix
    ./system-defaults.nix
    ./wallpaper.nix
    inputs.self.lib.commonModules.agent-backups
    inputs.self.darwinModules.nas
    inputs.self.darwinModules.time-machine
    inputs.self.darwinModules.linux-builder
    inputs.self.darwinModules.nix-remote-builders
  ];

  options.workstation = {
    agentBackups.enable = lib.mkEnableOption "encrypted NAS backups of local AI agent chats and memories";
    nas.enable = lib.mkEnableOption "NAS credentials and personal share mounts";
    timeMachineOnNAS.enable = lib.mkEnableOption "Time Machine backups on the NAS";
    linuxBuilder.enable = lib.mkEnableOption "a local ARM Linux builder";
    linuxBuilder.cores = lib.mkOption {
      type = lib.types.ints.positive;
      default = 6;
      description = "CPU cores assigned to the local Linux builder.";
    };
    linuxBuilder.memoryGiB = lib.mkOption {
      type = lib.types.ints.positive;
      default = 6;
      description = "Memory assigned to the local Linux builder in GiB.";
    };
    linuxBuilder.diskGiB = lib.mkOption {
      type = lib.types.ints.positive;
      default = 64;
      description = "Disk capacity of the local Linux builder in GiB.";
    };
    nixRemoteBuilders.enable = lib.mkEnableOption "remote Nix builders";
  };

  config = {
    nix.remoteBuilders.enable = cfg.nixRemoteBuilders.enable;

    assertions = [
      {
        assertion = cfg.timeMachineOnNAS.enable -> cfg.nas.enable;
        message = "workstation.timeMachineOnNAS.enable requires workstation.nas.enable.";
      }
    ];
    services.linux-builder = {
      enable = cfg.linuxBuilder.enable;
      config.virtualisation = {
        cores = cfg.linuxBuilder.cores;
        memorySize = lib.mkForce (cfg.linuxBuilder.memoryGiB * 1024);
        darwin-builder.diskSize = cfg.linuxBuilder.diskGiB * 1024;
        fileSystems."/".autoResize = true;
      };
    };
    age = {
      # NAS setup decrypts the host ciphertext as the user with its Secure Enclave key.
      enable = false;
      secrets = {
        personal-nas-password = lib.mkIf cfg.nas.enable {
          rekeyFile = ../../../../secrets/shared/personal-nas-password.age;
        };
        agent-backup-nas-password = lib.mkIf cfg.agentBackups.enable {
          rekeyFile = ../../../../secrets/shared/agent-backup-nas-password.age;
        };
        agent-backup-restic-password = lib.mkIf cfg.agentBackups.enable {
          rekeyFile = ../../../../secrets/shared/restic-password.age;
        };
      };
    };
    services.nas-backups = lib.mkIf cfg.agentBackups.enable {
      smbServerHost = "nas.teiss.org";
      smbAccount = "agent-sync";
      smbShare = "personal_folder";
      ageSmbPasswordFile = config.age.secrets.agent-backup-nas-password.file;
    };
    services.agent-backups = {
      enable = cfg.agentBackups.enable;
      encryptionKeyFile = lib.mkIf cfg.agentBackups.enable config.age.secrets.agent-backup-restic-password.file;
    };
    services.nas = {
      enable = cfg.nas.enable;
      smbServerHost = "nas.teiss.org";
      smbAccount = "Eliott";
      smbShares = [ "personal_folder" ];
      agePasswordFile = lib.mkIf cfg.nas.enable config.age.secrets.personal-nas-password.file;
    };
    services.time-machine = {
      enable = cfg.timeMachineOnNAS.enable;
      inherit (config.services.nas)
        smbServerHost
        smbAccount
        ;
      smbShare = "Eliott's Time Machine";
      exclusions = map (path: "${config.users.users.${config.me.username}.home}/${path}") [
        "Developer"
        "Downloads"
      ];
    };
  };
}
