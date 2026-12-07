{
  storage.datasets = {
    "fast/photos" = {
      snapshots = "hourly";
      backup = true;
    };
    "tank/photos" = {
      snapshots = "daily";
      backup = true;
    };
  };

  containers.photos = {
    network.hostnames."photos.teiss.org" = 2283;
    stateDirectory = "/fast/photos";
    volumes = {
      "/data" = "/tank/photos";
      "/var/cache/immich" = { };
      "/var/lib/postgresql" = { };
      # Thumbnails and transcodes are read constantly; keeping them off the
      # hard drives lets those sleep.
      "/data/encoded-video" = { };
      "/data/thumbs" = { };
    };
    devices = [ "/dev/dri/renderD128" ];
  };
}
