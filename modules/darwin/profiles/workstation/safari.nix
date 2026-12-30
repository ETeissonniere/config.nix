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
  preferences = lib.escapeShellArg "${home}/Library/Containers/com.apple.Safari/Data/Library/Preferences/com.apple.Safari";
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
  system.activationScripts.postActivation.text = ''
    ${asUser} ${lib.getExe pkgs.defaultbrowser} safari
    ${asUser} /usr/bin/defaults write ${preferences} WBSEnableGlobalPrivacyControl -bool true \
      && ${asUser} /usr/bin/defaults write ${preferences} TabClusteringPolicy -int 2 \
      && ${asUser} /usr/bin/defaults write ${preferences} AlwaysRestoreSessionAtLaunch -bool true \
      || echo >&2 "warning: grant Full Disk Access to this terminal to set Safari Global Privacy Control, tab topics, and session restore"
    ${asUser} /usr/bin/sqlite3 -bail ${websiteSettings} ${enableAdaptiveDarkMode} \
      || echo >&2 "warning: open Safari once, quit it, and grant Full Disk Access to this terminal to turn on Safari Adaptive Dark Mode"
  '';
}
