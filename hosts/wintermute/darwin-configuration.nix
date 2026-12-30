{ inputs, ... }:
{
  imports = [
    inputs.self.darwinModules.profiles.workstation
  ];

  homebrew.casks = [ "monitorcontrol" ];
  system.defaults.CustomUserPreferences."app.monitorcontrol.MonitorControl" =
    let
      disabled = 3;
    in
    {
      keyboardBrightness = disabled;
      keyboardVolume = disabled;
    };

  services.nas.enable = true;
  services.time-machine.enable = true;
  nix.linux-builder.enable = true;
  nix.remoteBuilders.enable = true;

  # Compatibility baseline for this installation; do not bump during updates.
  system.stateVersion = 6;
}
