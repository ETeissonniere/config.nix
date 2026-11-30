{ config, ... }:
{
  # deploy-rs connects as this user instead of the primary one. Root can only be
  # reached through deploy-rs's activation wrapper and its confirmation step.
  users.users.deploy = {
    isNormalUser = true;
    openssh.authorizedKeys.keys = config.me.sshKeys;
  };
  # deploy-rs copies closures built elsewhere, which only trusted users may add.
  nix.settings.trusted-users = [ "deploy" ];
  security.sudo.extraRules = [
    {
      users = [ "deploy" ];
      runAs = "root";
      commands =
        map
          (command: {
            inherit command;
            options = [ "NOPASSWD" ];
          })
          [
            "/nix/store/*-activatable-nixos-system-*/activate-rs"
            # Magic rollback's confirmation; the canary name is a store path hash.
            "/run/current-system/sw/bin/rm ^/tmp/deploy-rs-canary-[0-9a-z]{32}$"
          ];
    }
  ];
}
