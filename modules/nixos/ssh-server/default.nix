{ config, ... }:
let
  crypto = import ../../../lib/crypto.nix;
in
{
  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
      KexAlgorithms = crypto.ssh.kexAlgorithms;
    };
  };
  users.users.${config.me.username}.openssh.authorizedKeys.keys = config.me.sshKeys;
}
