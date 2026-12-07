{
  storage.datasets = {
    "fast/photos".snapshots = "hourly";
    "tank/photos".snapshots = "daily";
  };
  services.usb-backup.datasets = [
    "fast/photos"
    "tank/photos"
  ];

  containers.photos = {
    network.hostnames."photos.teiss.org" = 2283;
    persistence.directory = "/fast/photos";
    intelGpu.enable = true;
    dataMounts."/data".hostPath = "/tank/photos";
  };
}
