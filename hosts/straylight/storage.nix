{
  networking.hostId = "7374726c";

  storage.pools.data = {
    disks = [ "/dev/mapper/cryptdata" ];
    encrypted = false;
  };
  storage.replication.target = "replication@dixie.lan.teiss.org:tank/backups/straylight";
  preservation.preserveAt."/persist".directories = [
    {
      directory = "/var/lib/syncoid";
      user = "syncoid";
      group = "syncoid";
      mode = "0700";
    }
  ];
}
