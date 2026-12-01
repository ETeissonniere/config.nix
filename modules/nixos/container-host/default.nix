{
  config,
  inputs,
  lib,
  options,
  ...
}:
let
  hostConfig = config;
  hostNetwork = config.containerHost.network;
  # The host's end of every private link; each guest's end is a /32 route on its own veth.
  hostAddress = "10.250.0.1";
  # Derived from the name alone, so adding or removing a guest never moves another.
  # The fourth octet skips 0, 1 and 255, so no guest takes the host's address.
  privateAddress =
    name:
    let
      hash = builtins.hashString "sha256" name;
      byte = offset: lib.fromHexString (builtins.substring offset 2 hash);
    in
    "10.250.${toString (byte 0)}.${toString (2 + lib.mod (byte 2) 253)}";
  proxiedHosts = lib.concatMapAttrs (
    name: container:
    lib.mapAttrs (_: port: {
      extraConfig = "reverse_proxy ${privateAddress name}:${toString port}";
    }) container.network.hostnames
  ) config.containers;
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
    enable =
      lib.mkEnableOption "LAN bridging, private links and the reverse proxy for native containers"
      // {
        default = true;
      };
    mainNetworkInterface = lib.mkOption {
      type = lib.types.str;
      description = "Physical LAN interface to attach to br-lan.";
    };
  };

  options.containers = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule (
        { name, config, ... }:
        let
          network = config.network;
          lan = network.role == "lan";
          ports = builtins.attrValues network.hostnames;
          address = privateAddress name;
          # One socket and forwarder per proxied port, both named after it.
          perPort =
            unit: lib.genAttrs' ports (port: lib.nameValuePair "proxied-${toString port}" (unit port));
        in
        {
          options.network = {
            role = lib.mkOption {
              type = lib.types.enum [
                "service"
                "lan"
              ];
              default = "service";
              description = ''
                `service`: reachable only through the host's reverse proxy, over a
                private link to the host that also gives it NAT access to the LAN
                and internet. `lan`: bridged onto the LAN with its own DHCP lease
                and mDNS name; it gets a private link only to serve `hostnames`,
                which it must serve on loopback.
              '';
            };
            hostnames = lib.mkOption {
              type = lib.types.attrsOf lib.types.port;
              default = { };
              description = "Public hostnames the host's Caddy serves, each mapped to the guest port behind it.";
            };
          };

          config = {
            specialArgs = { inherit inputs; };
            autoStart = lib.mkDefault true;
            # Guests boot from a clean root every time; state lives in persistence.
            ephemeral = lib.mkDefault true;
            privateUsers = lib.mkDefault "pick";
            privateNetwork = lib.mkDefault true;
            hostBridge = lib.mkIf (hostNetwork.enable && lan) "br-lan";
            hostAddress = lib.mkIf (hostNetwork.enable && !lan) hostAddress;
            localAddress = lib.mkIf (hostNetwork.enable && !lan) address;
            # A LAN guest reaches the host's proxy over a second link.
            extraVeths = lib.mkIf (hostNetwork.enable && lan && ports != [ ]) {
              "ve-${name}" = {
                inherit hostAddress;
                localAddress = address;
              };
            };
            config = lib.mkMerge [
              {
                imports = [
                  ../../common/me.nix
                  # A LAN guest may trust its LAN interface, and then no firewall rule keeps
                  # a proxied port off the LAN while the firewall restarts. So the service
                  # stays on loopback, and a forwarder bound to the private link device
                  # alone carries the host's proxy to it. The container's init adds that
                  # link's address before systemd starts.
                  (
                    guest:
                    lib.mkIf (hostNetwork.enable && lan) {
                      systemd.sockets = perPort (port: {
                        wantedBy = [ "sockets.target" ];
                        listenStreams = [ "${address}:${toString port}" ];
                        socketConfig.BindToDevice = "ve-${name}";
                      });
                      systemd.services = perPort (port: {
                        serviceConfig.ExecStart = "${guest.config.systemd.package}/lib/systemd/systemd-socket-proxyd 127.0.0.1:${toString port}";
                      });
                    }
                  )
                ];
                # Guests trust the same primary user as their host.
                me = lib.mkIf (options ? me) {
                  username = lib.mkDefault hostConfig.me.username;
                  sshKeys = lib.mkDefault hostConfig.me.sshKeys;
                };
                system.stateVersion = lib.mkDefault hostConfig.system.stateVersion;
                # Containers share the host store, so only the host schedules garbage collection.
                nix.gc.automatic = lib.mkForce false;
                services.journald.settings.Journal.SystemMaxUse =
                  lib.mkDefault hostConfig.services.journald.settings.Journal.SystemMaxUse;
              }
              (lib.mkIf (hostNetwork.enable && lan) {
                networking = {
                  useHostResolvConf = false;
                  interfaces.eth0.useDHCP = lib.mkDefault true;
                };
                services.avahi = {
                  enable = lib.mkDefault true;
                  openFirewall = lib.mkDefault true;
                  # The private link must never answer for the guest's LAN name.
                  settings.server.allow-interfaces = [ "eth0" ];
                  settings.publish = {
                    disable-publishing = lib.mkDefault false;
                    publish-addresses = lib.mkDefault true;
                  };
                };
              })
              {
                # Services may trust the proxy's forwarded headers, so only the host may
                # reach these ports, even while a newer service guest still runs in an
                # older, LAN-bridged shell. Loopback stays open to local tools.
                # Conditions stay inside the guest: shells may read a port from its config.
                networking.firewall = {
                  allowedTCPPorts = ports;
                  extraCommands = lib.mkIf (ports != [ ]) (
                    lib.concatMapStrings (port: ''
                      iptables -w -I nixos-fw ! -i lo -p tcp --dport ${toString port} ! -s ${hostAddress} -j nixos-fw-refuse
                      ip6tables -w -I nixos-fw ! -i lo -p tcp --dport ${toString port} -j nixos-fw-refuse
                    '') ports
                  );
                };
              }
            ];
          };
        }
      )
    );
  };

  config = lib.mkIf hostNetwork.enable {
    assertions = [
      {
        assertion = lib.allUnique (map privateAddress (lib.attrNames config.containers));
        message = "Two container names hash to the same private link address; rename one.";
      }
      {
        assertion = lib.allUnique (
          lib.concatMap (container: lib.attrNames container.network.hostnames) (
            lib.attrValues config.containers
          )
        );
        message = "Two containers declare the same network.hostnames entry.";
      }
    ];

    networking = {
      # Disable global DHCP and enable it only on the LAN bridge below.
      # The host gets its lease on br-lan; LAN-role containers request their own leases.
      useDHCP = lib.mkForce false;
      bridges.br-lan.interfaces = [ hostNetwork.mainNetworkInterface ];
      interfaces.br-lan.useDHCP = true;
      # Private links reach the LAN and the internet through the host, never each
      # other, and nothing reaches them unasked. This isolates private links from
      # each other, not from the LAN: a service guest can open connections to LAN
      # guests like any LAN client can. Bridged LAN traffic is not routed, so the
      # forward filter leaves LAN-role containers alone.
      nftables.enable = true;
      firewall.filterForward = true;
      nat = {
        enable = true;
        internalInterfaces = [ "ve-*" ];
        externalInterface = "br-lan";
      };
      firewall.allowedTCPPorts = lib.mkIf (proxiedHosts != { }) [
        80
        443
      ];
    };
    # The host's LAN name must never resolve to its end of a private link.
    services.avahi.settings.server.allow-interfaces = [ "br-lan" ];
    services.caddy = lib.mkIf (proxiedHosts != { }) {
      enable = true;
      virtualHosts = proxiedHosts;
    };

    systemd.services = {
      # Keep container interfaces from changing the bridge's DHCP identity.
      br-lan-netdev.postStart = ''
        read -r macAddress < "/sys/class/net/${hostNetwork.mainNetworkInterface}/address"
        ip link set dev br-lan address "$macAddress"
      '';
    }
    # Service containers copy the host's resolv.conf when they start, which on
    # a DHCP host is only complete once the lease is in.
    // lib.mapAttrs' (
      name: _:
      lib.nameValuePair "container@${name}" {
        wants = [ "network-online.target" ];
        after = [ "network-online.target" ];
      }
    ) (lib.filterAttrs (_: container: container.network.role == "service") config.containers);
  };
}
