{
  config,
  lib,
  pkgs,
  ...
}:
let
  user = lib.escapeShellArg config.system.primaryUser;
  asUser = ''/bin/launchctl asuser "$(id -u ${user})" sudo -H -u ${user}'';
  inherit (config.users.users.${config.system.primaryUser}) home;
  websiteSettings = lib.escapeShellArg "file:${home}/Library/Safari/PerSitePreferences.db?mode=rw";
  enableAdaptiveDarkMode = lib.escapeShellArg ''
    UPDATE default_preferences SET default_value = 1
      WHERE preference = 'PerSitePreferencesAutoDarkMode' AND default_value <> 1;
    INSERT INTO default_preferences (preference, default_value)
      SELECT 'PerSitePreferencesAutoDarkMode', 1
      WHERE NOT EXISTS (SELECT 1 FROM default_preferences WHERE preference = 'PerSitePreferencesAutoDarkMode');
  '';
in
{
  system.defaults.CustomUserPreferences."com.apple.Safari" = {
    AlwaysRestoreSessionAtLaunch = true;
    TabClusteringPolicy = 2;
    WBSEnableGlobalPrivacyControl = true;
  };

  system.activationScripts.postActivation.text = ''
    ${asUser} ${lib.getExe pkgs.defaultbrowser} safari
    ${asUser} /usr/bin/sqlite3 -bail ${websiteSettings} ${enableAdaptiveDarkMode} \
      || echo >&2 "warning: open Safari once, quit it, and grant Full Disk Access to this terminal to turn on Safari Adaptive Dark Mode"
  '';
}
