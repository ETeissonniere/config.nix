{ lib, pkgs, ... }:
{
  boot.kernelModules = [ "i2c-dev" ];

  systemd.services.front-leds = {
    description = "Hold the front LEDs at a steady dim white";
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${lib.getExe pkgs.ugreen-leds-cli} all -on -color 255 255 255 -brightness 32";
    };
  };
}
