{
  persistence.directories = [
    "/var/cache/immich"
    "/var/lib/postgresql"
    # Thumbnails and transcodes are read constantly; keeping them off the
    # hard drives lets those sleep.
    "/data/encoded-video"
    "/data/thumbs"
  ];

  # Sign-in, transcoding and the rest stay as configured in Immich's own
  # settings, which live in its database.
  services.immich = {
    enable = true;
    host = "0.0.0.0";
    # The database records files under this path.
    mediaLocation = "/data";
    accelerationDevices = [ "/dev/dri/renderD128" ];
  };
}
