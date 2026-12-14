{ config, ... }:
let
  inherit (import ../../../lib/crypto.nix) ssh;
  inherit (config.me) username;
in
{
  services.openssh = {
    enable = true;
    hostKeys = map (type: {
      inherit type;
      path = "/etc/ssh/ssh_host_${builtins.replaceStrings [ "-" ] [ "_" ] type}_key";
    }) ssh.hostKeyTypes;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
      KexAlgorithms = ssh.kexAlgorithms;
      Ciphers = ssh.ciphers;
      Macs = ssh.macs;
    };
  };
  users.users.${username} = {
    openssh.authorizedKeys.keys = config.me.sshKeys;
    # The Rex server is a user service, so its sessions end with the last login unless the user lingers.
    linger = true;
  };
  home-manager.users.${username}.services.rex.enable = true;
}
