{
  storage.datasets."fast/watch".snapshots = "hourly";

  containers.watch = {
    network.hostnames."watch.teiss.org" = 8096;
    stateDirectory = "/fast/watch";
    volumes = {
      "/var/cache/jellyfin" = { };
      "/var/lib/jellyfin" = { };
      "/media" = {
        hostPath = "/tank/media";
        isReadOnly = true;
      };
    };
    devices = [ "/dev/dri/renderD128" ];
  };
}
