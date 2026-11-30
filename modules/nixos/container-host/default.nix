{
  config,
  inputs,
  lib,
  options,
  ...
}:
let
  network = config.containerHost.network;
in
{
  imports = [
    ./limits.nix
    ./persistence.nix
    ./nvidia.nix
    ./secrets.nix
    ./profiles.nix
    ./updates.nix
  ];

  options.containerHost.network = {
    enable = lib.mkEnableOption "LAN bridging with DHCP and mDNS for native containers" // {
      default = true;
    };
    mainNetworkInterface = lib.mkOption {
      type = lib.types.str;
      description = "Physical LAN interface to attach to br-lan.";
    };
  };

  options.containers = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule {
        config = {
          specialArgs = { inherit inputs; };
          autoStart = lib.mkDefault true;
          # Guests boot from a clean root every time; state lives in persistence.
          ephemeral = lib.mkDefault true;
          privateUsers = lib.mkDefault "pick";
          privateNetwork = lib.mkDefault true;
          hostBridge = lib.mkIf network.enable (lib.mkDefault "br-lan");
          config = {
            imports = [ ../../common/me.nix ];
            # Guests trust the same primary user as their host.
            me = lib.mkIf (options ? me) {
              username = lib.mkDefault config.me.username;
              sshKeys = lib.mkDefault config.me.sshKeys;
            };
            system.stateVersion = lib.mkDefault config.system.stateVersion;
            # Containers share the host store, so only the host schedules garbage collection.
            nix.gc.automatic = lib.mkForce false;
            services.journald.settings.Journal.SystemMaxUse =
              lib.mkDefault config.services.journald.settings.Journal.SystemMaxUse;
            networking = lib.mkIf network.enable {
              useHostResolvConf = false;
              interfaces.eth0.useDHCP = lib.mkDefault true;
            };
            services.avahi = lib.mkIf network.enable {
              enable = lib.mkDefault true;
              openFirewall = lib.mkDefault true;
              settings.publish = {
                disable-publishing = lib.mkDefault false;
                publish-addresses = lib.mkDefault true;
              };
            };
          };
        };
      }
    );
  };

  config = lib.mkIf network.enable {
    networking = {
      # Disable global DHCP and enable it only on the LAN bridge below.
      # The host gets its lease on br-lan; native containers request their own leases.
      useDHCP = lib.mkForce false;
      bridges.br-lan.interfaces = [ network.mainNetworkInterface ];
      interfaces.br-lan.useDHCP = true;
    };
    # Keep container interfaces from changing the bridge's DHCP identity.
    systemd.services.br-lan-netdev.postStart = ''
      read -r macAddress < "/sys/class/net/${network.mainNetworkInterface}/address"
      ip link set dev br-lan address "$macAddress"
    '';
    # Docker must not drop forwarding for the native containers' LAN bridge.
    virtualisation.docker.daemon.settings = lib.mkIf config.virtualisation.docker.enable {
      "ip-forward-no-drop" = true;
    };
  };
}
