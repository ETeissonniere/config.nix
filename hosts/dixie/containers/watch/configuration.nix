{
  users.groups.media.gid = 2100;

  services.jellyfin = {
    enable = true;
    hardwareAcceleration = {
      enable = true;
      type = "qsv";
      device = "/dev/dri/renderD128";
    };
  };
  users.users.jellyfin.extraGroups = [ "media" ];
}
