{
  storage.datasets."fast/watch".snapshots = "hourly";

  containers.watch = {
    network.hostnames."watch.teiss.org" = 8096;
    persistence.directory = "/fast/watch";
    intelGpu.enable = true;
    dataMounts."/media" = {
      hostPath = "/tank/media";
      isReadOnly = true;
    };
  };
}
