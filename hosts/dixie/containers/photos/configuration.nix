{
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
