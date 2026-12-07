{ config, ... }:
let
  inherit (import ../../../lib/crypto.nix) ssh;
in
{
  imports = [ ./rex.nix ];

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
  users.users.${config.me.username}.openssh.authorizedKeys.keys = config.me.sshKeys;
}
