{
  config,
  lib,
  pkgs,
  ...
}:
let
  user = lib.escapeShellArg config.system.primaryUser;
  shift = 131072;
  command = 1048576;
  disabled.enabled = false;
  previousInputSource = disabled;
  nextInputSource = disabled;
  dictation = disabled;
  screenshotSelectionToClipboard = {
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
      "com.apple.symbolichotkeys".AppleSymbolicHotKeys = {
        "31" = screenshotSelectionToClipboard;
        "60" = previousInputSource;
        "61" = nextInputSource;
        "164" = dictation;
      };
      "com.apple.finder" = {
        ShowSidebar = true;
        ShowRecentTags = false;
      };
    };
  };
  power.sleep.display = 10;

  system.activationScripts.postActivation.text = ''
    echo >&2 "Setting up wallpaper..."
    /bin/launchctl asuser "$(id -u ${user})" sudo -H -u ${user} ${lib.getExe pkgs.desktoppr} ${../../../../assets/wallpaper-robot.jpg}
  '';
}
