{ inputs, ... }:
{
  imports = [
    inputs.self.darwinModules.profiles.workstation
  ];

  services.nas.enable = true;
  services.time-machine.enable = true;
  services.linux-builder.enable = true;
  nix.remoteBuilders.enable = true;

  homebrew.casks = [
    "tailscale-app"
    "utm"
  ];

  launchd.user.agents.tailscale.serviceConfig = {
    ProgramArguments = [
      "/usr/bin/open"
      "-a"
      "/Applications/Tailscale.app"
    ];
    RunAtLoad = true;
  };

  # Compatibility baseline for this installation; do not bump during updates.
  system.stateVersion = 6;
}
