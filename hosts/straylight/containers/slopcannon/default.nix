{
  containers.slopcannon = {
    network = {
      # SSH and development servers on arbitrary ports, straight from the LAN.
      role = "lan";
      # T3's default port.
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
      directories = [
        "/home"
        "/etc/ssh"
        "/var/log"
      ];
    };
  };
}
