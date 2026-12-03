{ inputs, lib, ... }:
{
  imports = [
    inputs.self.nixosModules.profiles.server
    inputs.self.nixosModules.container-host
    inputs.self.nixosModules.ephemeral-root
    inputs.self.nixosModules.nas-backups
    inputs.nixos-hardware.nixosModules.raspberry-pi-5
    ./backup.nix
    ./containers
    ./sd-image.nix
    ./secrets.nix
  ];

  nixpkgs.hostPlatform = "aarch64-linux";
  hardware.enableAllHardware = lib.mkForce false;
  hardware.raspberry-pi.firmware.uboot.enable = true;
  # Chiba has no TPM; the Pi kernel does not provide the default TPM CRB driver.
  boot.initrd.systemd.tpm2.enable = false;
  containerHost.network.mainNetworkInterface = "eth0";
  networking = {
    usePredictableInterfaceNames = false;
    # Keep host resolution independent of the DNS service it runs.
    nameservers = lib.mkForce [
      "1.1.1.1#cloudflare-dns.com"
      "1.0.0.1#cloudflare-dns.com"
    ];
    # DoT needs a correct clock, and the tmpfs root forgets it on reboot, so NTP
    # must not need DNS. These are time.cloudflare.com's addresses.
    timeServers = [
      "162.159.200.1"
      "162.159.200.123"
    ];
  };

  # Leave RAM for DNS and avoid parallel builds on the 2 GB board.
  nix.settings = {
    max-jobs = 1;
    cores = 1;
  };
  # Keep tmpfs use low to avoid exhausting the limited available RAM.
  fileSystems."/".options = lib.mkForce [
    "size=256M"
    "mode=755"
  ];
  services.journald.settings.Journal = {
    SystemMaxUse = "64M";
    RuntimeMaxUse = "16M";
  };

  # Compatibility baseline for this installation; do not bump during updates.
  system.stateVersion = "26.05";
}
