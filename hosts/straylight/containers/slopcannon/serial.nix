{ pkgs, ... }:
let
  devices = "/dev/slopcannon-serial";
  ttyACM = ''SUBSYSTEM=="tty", KERNEL=="ttyACM[0-9]*"'';
  run = command: ''RUN+="${pkgs.coreutils}/bin/${command}"'';
in
{
  boot.kernelModules = [ "cdc_acm" ];

  services.udev.extraRules = ''
    ACTION=="add", ${ttyACM}, ${run "mkdir -p ${devices}"}, ${run "mknod -m 0666 ${devices}/%k c %M %m"}
    ACTION=="remove", ${ttyACM}, ${run "rm -f ${devices}/%k"}
  '';

  systemd.services."container@slopcannon".preStart = "${pkgs.coreutils}/bin/mkdir -p ${devices}";

  containers.slopcannon = {
    allowedDevices = [
      {
        node = "char-ttyACM";
        modifier = "rw";
      }
    ];
    bindMounts."/dev/serial" = {
      hostPath = devices;
      isReadOnly = false;
    };
  };
}
