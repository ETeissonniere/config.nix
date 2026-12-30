{
  config,
  lib,
  pkgs,
  ...
}:
let
  user = lib.escapeShellArg config.system.primaryUser;
in
{
  system.defaults.CustomUserPreferences."com.apple.Safari" = {
    AlwaysRestoreSessionAtLaunch = true;
    TabClusteringPolicy = 2;
    WBSAutoDarkModeEnabled = true;
    WBSEnableGlobalPrivacyControl = true;
  };

  system.activationScripts.postActivation.text = ''
    /bin/launchctl asuser "$(id -u ${user})" sudo -H -u ${user} ${lib.getExe pkgs.defaultbrowser} safari
  '';
}
