{ config, ... }:
{
  systemd.services."container@slopcannon".reloadIfChanged = true;

  containers.slopcannon = {
    network = {
      role = "lan";
      hostnames."t3.teiss.org" = 3773;
    };
    # Also bounds in-place switches, and home-manager activation can outlast the default minute.
    timeoutStartSec = "5min";
    limits = {
      MemoryMax = "48G";
      CPUQuota = "800%";
      TasksMax = 4096;
    };
    nvidia.enable = true;
    allowedDevices = [
      {
        node = "/dev/kvm";
        modifier = "rw";
      }
    ];
    bindMounts = {
      "/dev/kvm".isReadOnly = false;
      "/models" = config.containers.slopkiddy.bindMounts."/models";
    };
    persistence = {
      directory = "/data/slopcannon";
      directories = [
        "/etc/ssh"
        "/var/log"
      ];
    };
    # Backed up live: stopping slopcannon would kill long-lived agent sessions and T3 Code.
    backup.enable = true;
  };
}
