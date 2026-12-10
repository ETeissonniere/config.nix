{
  services.immich = {
    enable = true;
    host = "0.0.0.0";
    # The database records files under this path.
    mediaLocation = "/data";
    accelerationDevices = [ "/dev/dri/renderD128" ];
  };
}
