{ pkgs, ... }:
let
  inherit (import (pkgs.path + "/nixos/tests/ssh-keys.nix") pkgs)
    snakeOilEd25519PrivateKey
    snakeOilEd25519PublicKey
    ;
  # The test VM replaces `fileSystems`, so the mounts the module declares are repeated here.
  mounts = datasets: {
    virtualisation.fileSystems = pkgs.lib.genAttrs' datasets (
      dataset:
      pkgs.lib.nameValuePair "/${dataset}" {
        device = dataset;
        fsType = "zfs";
        options = [
          "nofail"
          "x-systemd.before=local-fs.target"
          "x-systemd.requires=zfs-datasets.service"
        ];
      }
    );
  };
  common = {
    imports = [ ../../modules/nixos/zfs-storage ];
    virtualisation.memorySize = 2048;
    virtualisation.emptyDiskImages = [ 512 ];
    # The test disks have no serial number, so no by-id name.
    boot.zfs.devNodes = "/dev/disk/by-path";
    storage.keyDirectory = "/var/lib/zfs-keys";
  };
in
{
  globalTimeout = 900;

  nodes.sender = {
    imports = [
      common
      (mounts [ "data/app" ])
    ];
    networking.hostId = "5e9de400";
    storage = {
      pools.data = {
        disks = [ "/dev/vdb" ];
        encrypted = false;
      };
      datasets."data/app".snapshots = "hourly";
      replication = {
        target = "replication@receiver:tank/backups/sender";
        datasets = [ "data/app" ];
      };
    };
  };

  nodes.receiver = {
    imports = [
      common
      (mounts [
        "tank/backups"
        "tank/backups/sender"
      ])
    ];
    networking.hostId = "4ece14e4";
    services.openssh.enable = true;
    storage = {
      pools.tank.disks = [ "/dev/vdb" ];
      received = {
        dataset = "tank/backups";
        from.sender = snakeOilEd25519PublicKey;
      };
    };
  };

  testScript = ''
    key = "/var/lib/syncoid/id_ed25519"
    copy = "tank/backups/sender/data-app"

    start_all()
    sender.wait_for_unit("multi-user.target")
    receiver.wait_for_unit("multi-user.target")
    sender.succeed("zpool-create data")
    receiver.succeed("zpool-create tank")
    sender.shutdown()
    receiver.shutdown()
    receiver.wait_for_unit("multi-user.target")
    receiver.wait_for_unit("sshd.service")
    sender.wait_for_unit("multi-user.target")
    # Stands in for the key the host generates, whose public half would be unknown here.
    sender.succeed(f"install -o syncoid -g syncoid -m 0600 ${snakeOilEd25519PrivateKey} {key}", f"rm {key}.pub")

    def replicate(snapshot):
        sender.succeed(f"zfs snapshot data/app@{snapshot}", "systemctl start syncoid-data-app.service")
        receiver.wait_until_succeeds(f"zfs list {copy}@{snapshot}", timeout=120)

    with subtest("snapshots reach the receiver, encrypted at rest"):
        sender.succeed("echo kept > /data/app/file")
        replicate("first")
        assert receiver.succeed(f"zfs get -H -o value encryption {copy}").strip() == "aes-256-gcm"

    with subtest("later snapshots are sent on top"):
        sender.succeed("echo more > /data/app/later")
        replicate("second")
        receiver.succeed("mkdir /restored", f"mount -t zfs {copy} /restored")
        assert receiver.succeed("cat /restored/file /restored/later").split() == ["kept", "more"]

    with subtest("the sender cannot delete what it sent"):
        ssh = f"ssh -i {key} -o StrictHostKeyChecking=no replication@receiver"
        sender.succeed(f"runuser -u syncoid -- {ssh} zfs list {copy}")
        sender.fail(f"runuser -u syncoid -- {ssh} zfs destroy -r {copy}")
  '';
}
