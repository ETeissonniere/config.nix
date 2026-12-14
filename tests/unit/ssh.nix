{ inputs }:
let
  lib = inputs.nixpkgs.lib;
  self = inputs.self;
  crypto = import ../../lib/crypto.nix;
in
{
  testNixosHostsEnforcePostQuantumSshServer = {
    expr = lib.mapAttrs (
      _: host:
      let
        ssh = host.config.services.openssh;
        userKeys = host.config.users.users.${host.config.me.username}.openssh.authorizedKeys.keys;
      in
      {
        enable = ssh.enable;
        passwordAuth = ssh.settings.PasswordAuthentication;
        kbdInteractive = ssh.settings.KbdInteractiveAuthentication;
        permitRootLogin = ssh.settings.PermitRootLogin;
        kexAlgorithms = ssh.settings.KexAlgorithms;
        ciphers = ssh.settings.Ciphers;
        macs = ssh.settings.Macs;
        hostKeys = map (k: { inherit (k) type path; }) ssh.hostKeys;
        authorizesPrimaryKeys = lib.all (k: builtins.elem k userKeys) host.config.me.sshKeys;
      }
    ) self.nixosConfigurations;
    expected = lib.mapAttrs (_: _: {
      enable = true;
      passwordAuth = false;
      kbdInteractive = false;
      permitRootLogin = "no";
      kexAlgorithms = crypto.ssh.kexAlgorithms;
      ciphers = crypto.ssh.ciphers;
      macs = crypto.ssh.macs;
      hostKeys = [
        {
          type = "mldsa44-ed25519";
          path = "/etc/ssh/ssh_host_mldsa44_ed25519_key";
        }
        {
          type = "ed25519";
          path = "/etc/ssh/ssh_host_ed25519_key";
        }
      ];
      authorizesPrimaryKeys = true;
    }) self.nixosConfigurations;
  };
}
