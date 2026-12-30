{
  config,
  lib,
  pkgs,
  ...
}:
let
  user = lib.escapeShellArg config.system.primaryUser;
  asUser = ''/bin/launchctl asuser "$(id -u ${user})" sudo -H -u ${user}'';
  safariPreferences = lib.escapeShellArg "${
    config.users.users.${config.system.primaryUser}.home
  }/Library/Containers/com.apple.Safari/Data/Library/Preferences/com.apple.Safari";
  safariWebsiteSettings = lib.escapeShellArg "file:${
    config.users.users.${config.system.primaryUser}.home
  }/Library/Safari/PerSitePreferences.db?mode=rw";
  enableAdaptiveDarkMode = lib.escapeShellArg ''
    UPDATE default_preferences SET default_value = 1
      WHERE preference = 'PerSitePreferencesAutoDarkMode' AND default_value <> 1;
    INSERT INTO default_preferences (preference, default_value)
      SELECT 'PerSitePreferencesAutoDarkMode', 1
      WHERE NOT EXISTS (SELECT 1 FROM default_preferences WHERE preference = 'PerSitePreferencesAutoDarkMode');
  '';
  shift = 131072;
  command = 1048576;
  screenshotSelectionToClipboard = lib.generators.toPlist { escape = true; } {
    enabled = true;
    value = {
      type = "standard";
      parameters = [
        (lib.strings.charToInt "s")
        1
        (shift + command)
      ];
    };
  };
in
{
  system.defaults = {
    screensaver = {
      askForPassword = true;
      askForPasswordDelay = 0;
    };
    loginwindow.GuestEnabled = false;
    SoftwareUpdate.AutomaticallyInstallMacOSUpdates = true;

    NSGlobalDomain = {
      AppleMeasurementUnits = "Centimeters";
      AppleMetricUnits = 1;
      AppleTemperatureUnit = "Celsius";
      AppleInterfaceStyle = "Dark";
      AppleInterfaceStyleSwitchesAutomatically = false;
      AppleShowScrollBars = "WhenScrolling";
      KeyRepeat = 2;
      InitialKeyRepeat = 30;
      "com.apple.trackpad.scaling" = 3.0;
      "com.apple.mouse.tapBehavior" = 1;
    };

    ".GlobalPreferences"."com.apple.mouse.scaling" = 5.0;
    trackpad = {
      Clicking = true;
      TrackpadThreeFingerDrag = false;
      TrackpadThreeFingerHorizSwipeGesture = 2;
      TrackpadThreeFingerVertSwipeGesture = 2;
    };
    magicmouse.MouseButtonMode = "TwoButton";
    hitoolbox.AppleFnUsageType = "Start Dictation";
    iCal."first day of week" = "Monday";

    finder = {
      FXPreferredViewStyle = "clmv";
      ShowExternalHardDrivesOnDesktop = false;
      ShowHardDrivesOnDesktop = false;
      ShowMountedServersOnDesktop = false;
      ShowRemovableMediaOnDesktop = false;
      NewWindowTarget = "Home";
    };

    CustomUserPreferences = {
      "com.apple.Siri".StatusMenuVisible = false;
      "com.apple.systemuiserver" = {
        menuExtras = [ ];
        "NSStatusItem VisibleCC com.apple.menuextra.TimeMachine" = false;
      };
      NSGlobalDomain = {
        AppleLocale = "en_US@currency=usd";
        AppleFirstWeekday.gregorian = 2;
      };
      "com.apple.finder" = {
        ShowSidebar = true;
        ShowRecentTags = false;
      };
    };
  };
  power.sleep.display = 10;

  system.activationScripts.postActivation.text = ''
    ${asUser} ${lib.getExe pkgs.defaultbrowser} safari
    ${asUser} /usr/bin/defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys \
      -dict-add 31 ${lib.escapeShellArg screenshotSelectionToClipboard}
    ${asUser} /usr/bin/defaults write ${safariPreferences} WBSEnableGlobalPrivacyControl -bool true \
      && ${asUser} /usr/bin/defaults write ${safariPreferences} TabClusteringPolicy -int 2 \
      && ${asUser} /usr/bin/defaults write ${safariPreferences} AlwaysRestoreSessionAtLaunch -bool true \
      || echo >&2 "warning: grant Full Disk Access to this terminal to set Safari Global Privacy Control, tab topics, and session restore"
    ${asUser} /usr/bin/sqlite3 -bail ${safariWebsiteSettings} ${enableAdaptiveDarkMode} \
      || echo >&2 "warning: open Safari once, quit it, and grant Full Disk Access to this terminal to turn on Safari Adaptive Dark Mode"
    echo >&2 "Setting up wallpaper..."
    ${asUser} ${lib.getExe pkgs.desktoppr} ${../../../../assets/wallpaper-robot.jpg}
  '';
}
