{ ... }:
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

    ".GlobalPreferences"."com.apple.mouse.scaling" = 3.0;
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

  # Cmd+Shift+S copies a screenshot selection to the clipboard.
  system.keyboard.symbolicHotkeys."31" = {
    characterCode = 115;
    keyCode = 1;
    modifiers = [
      "command"
      "shift"
    ];
  };
}
