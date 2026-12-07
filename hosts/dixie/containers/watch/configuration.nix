{
  imports = [ ../media-group.nix ];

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
