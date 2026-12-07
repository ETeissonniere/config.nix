{
  imports = [ ../media-group.nix ];

  persistence.directories = [
    "/var/cache/jellyfin"
    "/var/lib/jellyfin"
  ];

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
