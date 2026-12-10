{ config, pkgs, ... }:
let
  key = "/var/lib/syncoid/id_ed25519";
in
{
  networking.hostId = "7374726c";

  preservation.preserveAt."/persist".directories = [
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
      "--no-sync-snap"
      # The receiver's host key is pinned on first contact, in the persisted /var/lib/syncoid.
      "--sshoption=StrictHostKeyChecking=accept-new"
    ];
    commands."data/slopkiddy" = {
      target = "replication@dixie.lan.teiss.org:tank/backups/straylight/slopkiddy";
      recvOptions = "u";
    };
  };
}
