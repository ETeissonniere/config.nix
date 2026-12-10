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
in
{
  options.storage = {
    replication = {
      target = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        example = "replication@dixie.lan.teiss.org:tank/backups/straylight";
        description = "Where datasets marked `backup` are sent every night, as `user@host:dataset`; null sends nothing.";
      };
    };
    received = {
      dataset = lib.mkOption {
        type = lib.types.str;
        example = "tank/backups";
        description = "Dataset under which each sending host gets its own child.";
      };
      from = lib.mkOption {
        type = lib.types.attrsOf lib.types.str;
        default = { };
        description = "Sending hosts, each with the public half of its ${key}.";
      };
    };
  };

  config = lib.mkMerge [
    (lib.mkIf (send.target != null) {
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
          "--no-sync-snap"
          # The receiver's host key is pinned on first contact, in the persisted /var/lib/syncoid.
          "--sshoption=StrictHostKeyChecking=accept-new"
        ];
        commands = lib.mapAttrs (dataset: _: {
          target = "${send.target}/${lib.replaceStrings [ "/" ] [ "-" ] dataset}";
          recvOptions = "u";
        }) (lib.filterAttrs (_: dataset: dataset.backup) cfg.datasets);
      };
    })

    (lib.mkIf (receive.from != { }) {
      storage.datasets = {
        ${receive.dataset} = { };
      }
      // lib.mapAttrs' (host: _: lib.nameValuePair "${receive.dataset}/${host}" { }) receive.from;
      services.sanoid = {
        enable = true;
        datasets = lib.mapAttrs' (
          host: _:
          lib.nameValuePair "${receive.dataset}/${host}" {
            autosnap = false;
            autoprune = true;
            recursive = true;
            hourly = 24;
            daily = 14;
            weekly = 8;
            monthly = 12;
          }
        ) receive.from;
      };

      users.groups.replication = { };
      users.users.replication = {
        isSystemUser = true;
        group = "replication";
        useDefaultShell = true;
        openssh.authorizedKeys.keys = map (publicKey: "restrict ${publicKey}") (
          lib.attrValues receive.from
        );
      };
      systemd.services.replication-permissions = {
        description = "Let sending hosts add datasets and snapshots";
        wantedBy = [ "multi-user.target" ];
        unitConfig.RequiresMountsFor = [ "/${receive.dataset}" ];
        serviceConfig.Type = "oneshot";
        path = [ config.boot.zfs.package ];
        script = "zfs allow -u replication create,mount,receive ${receive.dataset}";
      };
    })
  ];
}
