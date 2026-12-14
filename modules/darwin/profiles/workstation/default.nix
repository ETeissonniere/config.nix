{
  config,
  inputs,
  lib,
  ...
}:
let
  nas = config.services.nas;
in
{
  imports = [
    ./apps.nix
    ./dock.nix
    ./system-defaults.nix
    inputs.self.darwinModules.nas
    inputs.self.darwinModules.time-machine
    inputs.self.darwinModules.linux-builder
    inputs.self.darwinModules.nix-remote-builders
  ];

  assertions = [
    {
      assertion = config.services.time-machine.enable -> nas.enable;
      message = "services.time-machine.enable requires services.nas.enable.";
    }
  ];
  services.linux-builder.config.virtualisation = {
    cores = 6;
    memorySize = lib.mkForce (6 * 1024);
    darwin-builder.diskSize = 64 * 1024;
    fileSystems."/".autoResize = true;
  };
  age = {
    # NAS setup decrypts the host ciphertext as the user with its Secure Enclave key.
    enable = false;
    secrets.personal-nas-password = lib.mkIf nas.enable {
      rekeyFile = inputs.self.lib.secrets.shared.personal-nas-password;
    };
  };
  services.nas = {
    smbServerHost = "nas.teiss.org";
    smbAccount = "Eliott";
    smbShares = [ "personal_folder" ];
    agePasswordFile = lib.mkIf nas.enable config.age.secrets.personal-nas-password.file;
  };
  services.time-machine = {
    inherit (nas) smbServerHost smbAccount;
    smbShare = "Eliott's Time Machine";
    exclusions = map (path: "${config.users.users.${config.me.username}.home}/${path}") [
      "Developer"
      "Downloads"
    ];
  };
}
