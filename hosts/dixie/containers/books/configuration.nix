{
  imports = [ ../media-group.nix ];

  persistence.directories = [
    "/var/lib/grimmory"
    "/var/lib/mysql"
  ];

  # Sign-in through Pocket ID is set in Grimmory's own settings.
  services.grimmory = {
    enable = true;
    host = "0.0.0.0";
    booksDir = "/books";
    bookdropDir = "/bookdrop";
  };
  users.users.grimmory.extraGroups = [ "media" ];
}
