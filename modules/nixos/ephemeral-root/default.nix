{
  config,
  inputs,
  lib,
  ...
}:
{
  imports = [
    inputs.preservation.nixosModules.preservation
    ../tmp-on-disk
    ../persistence
  ];

  # Hosts supply persistent /nix and /persist mounts and their own state allowlist.
  fileSystems."/" = {
    device = "none";
    fsType = "tmpfs";
    # Cap transient data on / at 4GiB. Note that this is not reserving RAM, just saying we may grow **up to** 4GiB
    options = [
      "size=4G"
      "mode=755"
    ];
  };
  fileSystems."/persist".neededForBoot = true;
  # Hosts bind /nix from /persist/nix.
  fileSystems."/nix".depends = [ "/persist" ];
  persistence.enable = true;
  preservation = {
    enable = true;
    preserveAt."/persist" = {
      users = lib.mapAttrs (_: directories: {
        directories = map (directory: {
          inherit directory;
          mode = "0700";
        }) (directories ++ [ ".cache" ]);
      }) config.persistence.users;
      directories = [
        {
          directory = "/etc/ssh";
          inInitrd = true;
        }
        {
          directory = "/var/lib/nixos";
          inInitrd = true;
        }
        "/var/lib/systemd/timers"
        "/var/log"
        {
          directory = "/tmp";
          mode = "1777";
        }
        {
          directory = "/var/tmp";
          mode = "1777";
        }
      ]
      ++ config.persistence.directories;
      files = [
        {
          file = "/etc/machine-id";
          inInitrd = true;
        }
        {
          file = "/var/lib/systemd/random-seed";
          how = "symlink";
          inInitrd = true;
          configureParent = true;
        }
      ];
    };
  };
  # Preservation supplies the persistent machine ID before systemd starts.
  systemd.suppressedSystemUnits = [ "systemd-machine-id-commit.service" ];
  users.mutableUsers = false;
}
