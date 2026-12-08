# Sends snapshotted datasets to another host, and receives them from others.
# The sender can add snapshots on the receiver but never delete them; the
# receiver prunes them on the sender's schedule.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.storage;
  send = cfg.replication;
  receive = cfg.received;
  key = "/var/lib/syncoid/id_ed25519";
  sources = lib.filterAttrs (_: publicKey: publicKey != null) receive.from;
in
{
  options.storage = {
    replication = {
      target = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        example = "replication@dixie.lan.teiss.org:tank/backups/straylight";
        description = "Where to send the datasets, as `user@host:dataset`; null sends nothing.";
      };
      datasets = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = "Snapshotted datasets sent every night, with their snapshot history.";
      };
    };
    received = {
      dataset = lib.mkOption {
        type = lib.types.str;
        example = "tank/backups";
        description = "Dataset under which each sending host gets its own child.";
      };
      from = lib.mkOption {
        type = lib.types.attrsOf (lib.types.nullOr lib.types.str);
        default = { };
        description = ''
          Sending hosts, each with the public half of its ${key},
          or null until the host has generated it.
        '';
      };
    };
  };

  config = lib.mkMerge [
    (lib.mkIf (send.target != null) {
      assertions = map (dataset: {
        assertion = (cfg.datasets.${dataset}.snapshots or null) != null;
        message = "storage.replication.datasets: ${dataset} must be a declared dataset with snapshots.";
      }) send.datasets;

      persistence.directories = [
        {
          directory = "/var/lib/syncoid";
          user = "syncoid";
          group = "syncoid";
          mode = "0700";
        }
      ];
      systemd.services.replication-key = {
        description = "Create the key this host replicates with";
        wantedBy = [ "multi-user.target" ];
        unitConfig.ConditionPathExists = "!${key}";
        serviceConfig = {
          Type = "oneshot";
          User = "syncoid";
          StateDirectory = "syncoid";
          StateDirectoryMode = "0700";
          ExecStart = "${pkgs.openssh}/bin/ssh-keygen -t ed25519 -N \"\" -C ${config.networking.hostName}-replication -f ${key}";
        };
      };
      services.syncoid = {
        enable = true;
        interval = "*-*-* 02:30:00";
        sshKey = key;
        commonArgs = [
          # Sends the snapshots sanoid takes instead of adding its own.
          "--no-sync-snap"
          # The receiver's host key is pinned on first contact, in the persisted /var/lib/syncoid.
          "--sshoption=StrictHostKeyChecking=accept-new"
        ];
        commands = lib.genAttrs send.datasets (dataset: {
          target = "${send.target}/${lib.replaceStrings [ "/" ] [ "-" ] dataset}";
          recvOptions = "u";
        });
      };
    })

    (lib.mkIf (receive.from != { }) {
      storage.datasets = {
        ${receive.dataset} = { };
      }
      // lib.mapAttrs' (
        host: _: lib.nameValuePair "${receive.dataset}/${host}" { snapshots = "received"; }
      ) receive.from;

      users.groups.replication = { };
      users.users.replication = {
        isSystemUser = true;
        group = "replication";
        useDefaultShell = true;
        openssh.authorizedKeys.keys = map (publicKey: "restrict ${publicKey}") (lib.attrValues sources);
      };
      systemd.services.replication-permissions = {
        description = "Let sending hosts add datasets and snapshots";
        wantedBy = [ "multi-user.target" ];
        unitConfig.RequiresMountsFor = [ cfg.datasets.${receive.dataset}.mountpoint ];
        serviceConfig.Type = "oneshot";
        path = [ config.boot.zfs.package ];
        script = "zfs allow -u replication create,mount,receive ${receive.dataset}";
      };
    })
  ];
}
