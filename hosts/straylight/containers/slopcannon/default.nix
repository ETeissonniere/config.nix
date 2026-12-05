{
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
    bindMounts."/dev/kvm".isReadOnly = false;
    persistence = {
      directory = "/data/slopcannon";
      # Users' home.persistence adds the home directories that survive restarts.
      directories = [
        "/etc/ssh"
        "/var/log"
      ];
    };
    backup = {
      enable = true;
      # Backed up live: stopping slopcannon would kill long-lived agent sessions and T3 Code.
      # Users' home.persistence adds home paths, excludes and SQLite snapshots.
    };
  };
}
