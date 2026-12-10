{ inputs, ... }:
{
  globalTimeout = 900;
  nodes.machine =
    { lib, ... }:
    {
      imports = [
        ../../modules/nixos/container-host
        ../../modules/nixos/zfs-storage
        ../../hosts/dixie/usb-backup.nix
        inputs.agenix.nixosModules.default
      ];
      _module.args.inputs = inputs;
      containerHost.network.enable = false;
      services.journald.settings.Journal.SystemMaxUse = "64M";
      # privateUsers=pick cannot idmap /nix/store on virtiofs/overlay, and a read-only store image cannot run Nix.
      virtualisation.useNixStoreImage = true;
      nix.enable = false;
      virtualisation.memorySize = 2048;
      virtualisation.emptyDiskImages = [
        512
        512
      ];
      networking.hostId = "8425e349";
      # The test disks have no serial number, so no by-id name.
      boot.zfs.devNodes = "/dev/disk/by-path";

      storage.datasets."tank/probe" = {
        snapshots = "hourly";
        backup = true;
      };
      systemd.services.usb-backup.unitConfig.ConditionPathExists = lib.mkForce "/dev/vdd";

      containers.probe = {
        stateDirectory = "/tank/probe";
        volumes."/var/lib/kept" = "/tank/probe/var/lib/kept";
        config.nix.enable = false;
      };
    };

  testScript = ''
    machine.wait_for_unit("multi-user.target")

    with subtest("a pool that was never created does not stop the boot"):
        machine.fail("mountpoint /tank/probe")

    with subtest("after the pools are created, a reboot brings up datasets and containers"):
        # /dev/vdb is the Nix store image.
        machine.succeed(
            "install -d -m 0700 /var/lib/zfs-keys",
            "head -c 32 /dev/urandom > /var/lib/zfs-keys/tank.key",
            "zpool create -O mountpoint=none -O encryption=aes-256-gcm -O keyformat=raw"
            " -O keylocation=file:///var/lib/zfs-keys/tank.key tank /dev/vdc",
            "zpool create -O mountpoint=none vault /dev/vdd",
            "zpool export vault",
        )
        machine.shutdown()
        machine.wait_for_unit("container@probe.service")
        assert machine.succeed("zfs get -H -o value encryption tank/probe").strip() == "aes-256-gcm"

    with subtest("a container writes its state to the dataset"):
        machine.succeed("nixos-container run probe -- sh -c 'echo kept > /var/lib/kept/file'")

    with subtest("the external disk receives an encrypted copy and is released"):
        machine.succeed("systemctl start sanoid.service", "systemctl start usb-backup.service")
        machine.fail("zpool list vault")
        machine.succeed("zpool import -N vault")
        assert machine.succeed("zfs get -H -o value encryption vault/tank-probe").strip() == "aes-256-gcm"
        assert machine.succeed("zfs get -H -o value keystatus vault/tank-probe").strip() == "unavailable"
        machine.succeed("zfs list -t snapshot -H -o name vault/tank-probe | grep autosnap", "zpool export vault")

    with subtest("state survives another reboot"):
        machine.shutdown()
        machine.wait_for_unit("container@probe.service")
        assert machine.succeed("cat /tank/probe/var/lib/kept/file").strip() == "kept"
  '';
}
