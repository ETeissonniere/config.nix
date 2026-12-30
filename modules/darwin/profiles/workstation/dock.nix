{
  config,
  ...
}:
{
  system.defaults.dock = {
    autohide = true;
    tilesize = 64;

    # No hot corners.
    wvous-tl-corner = 1;
    wvous-tr-corner = 1;
    wvous-bl-corner = 1;
    wvous-br-corner = 1;

    persistent-apps = [
      "/System/Cryptexes/App/System/Applications/Safari.app"
      "/System/Applications/Mail.app"
      "/System/Applications/Messages.app"
      "/System/Applications/Notes.app"
      "/System/Applications/Calendar.app"
      "/System/Applications/Reminders.app"
      "/Applications/Nix Apps/Ghostty.app"
      "/Applications/T3 Code (Beta).app"
      "/Applications/Claude Duet.app"
    ];

    persistent-others = [
      { folder = "${config.users.users.${config.me.username}.home}/Downloads"; }
    ];
  };
}
