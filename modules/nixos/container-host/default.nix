{
  config,
  inputs,
  lib,
  options,
  pkgs,
  ...
}:
let
  inherit (import ../../../lib/crypto.nix) tls;
  hostConfig = config;
  hostNetwork = config.containerHost.network;
  # Picked to avoid conflict with LAN
  hostAddress = "10.250.0.1";
  containerAddress =
    name:
    let
      hash = builtins.hashString "sha256" name;
      byte = offset: lib.fromHexString (builtins.substring offset 2 hash);
    in
    "10.250.${toString (byte 0)}.${toString (2 + lib.mod (byte 2) 253)}";
  proxiedHosts = lib.concatMapAttrs (
    name: container:
    lib.mapAttrs (_: port: {
      extraConfig = "reverse_proxy ${containerAddress name}:${toString port}";
    }) container.network.hostnames
  ) config.containers;
in
{
  imports = [
    ./backup.nix
    ./devices.nix
    ./volumes.nix
    ./nvidia.nix
    ./secrets.nix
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

  options.services.caddy.virtualHosts = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule {
        config.extraConfig = lib.mkOrder 400 ''
          tls {
            protocols ${tls.caddyProtocols}
          }
        '';
      }
    );
  };

  options.containers = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule (
        { name, config, ... }:
        let
          network = config.network;
          lan = network.role == "lan";
          ports = builtins.attrValues network.hostnames;
          address = containerAddress name;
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
            ephemeral = lib.mkDefault true;
            privateUsers = lib.mkDefault "pick";
            privateNetwork = lib.mkDefault true;
            hostBridge = lib.mkIf (hostNetwork.enable && lan) "br-lan";
            hostAddress = lib.mkIf (hostNetwork.enable && !lan) hostAddress;
            localAddress = lib.mkIf (hostNetwork.enable && !lan) address;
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
                  # Services stay on loopback: a trusted eth0 would expose them while the firewall restarts.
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
                me = lib.mkIf (options ? me) {
                  username = lib.mkDefault hostConfig.me.username;
                  sshKeys = lib.mkDefault hostConfig.me.sshKeys;
                };
                system.stateVersion = lib.mkDefault hostConfig.system.stateVersion;
                time.timeZone = lib.mkDefault hostConfig.time.timeZone;
                # Containers share the host store, so only the host schedules garbage collection.
                nix.gc.automatic = lib.mkForce false;
                services.journald.settings.Journal.SystemMaxUse =
                  lib.mkDefault hostConfig.services.journald.settings.Journal.SystemMaxUse;
              }
              (lib.mkIf (hostNetwork.enable && !lan && hostConfig.services.resolved.enable) (
                lib.mkMerge [
                  (import ../encrypted-dns)
                  { networking.useHostResolvConf = false; }
                ]
              ))
              (lib.mkIf (hostNetwork.enable && lan) {
                networking = {
                  useHostResolvConf = false;
                  interfaces.eth0.useDHCP = lib.mkDefault true;
                };
                services.avahi = {
                  enable = lib.mkDefault true;
                  openFirewall = lib.mkDefault true;
                  settings.server.allow-interfaces = [ "eth0" ];
                  settings.publish = {
                    disable-publishing = lib.mkDefault false;
                    publish-addresses = lib.mkDefault true;
                  };
                };
              })
              {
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

  config = lib.mkIf hostNetwork.enable (
    {
      assertions = [
        {
          assertion = lib.allUnique (map containerAddress (lib.attrNames config.containers));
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
      services.avahi.settings.server.allow-interfaces = [ "br-lan" ];
      services.caddy = lib.mkIf (proxiedHosts != { }) {
        enable = true;
        package = pkgs.callPackage ../../../packages/caddy-cloudflare { };
        globalConfig = ''
          email {$ACME_EMAIL}
          cert_issuer acme {
            dns cloudflare {env.CF_API_TOKEN}
            # Internal DNS shadows teiss.org; ACME must query public DNS.
            resolvers 1.1.1.1 1.0.0.1
          }
        '';
        virtualHosts = proxiedHosts;
      };

      systemd.services = {
        # Keep container interfaces from changing the bridge's DHCP identity.
        br-lan-netdev.postStart = ''
          read -r macAddress < "/sys/class/net/${hostNetwork.mainNetworkInterface}/address"
          ip link set dev br-lan address "$macAddress"
        '';
      }
      // lib.mapAttrs' (
        name: _:
        lib.nameValuePair "container@${name}" {
          wants = [ "network-online.target" ];
          after = [ "network-online.target" ];
        }
      ) (lib.filterAttrs (_: container: container.network.role == "service") config.containers);
    }
    // lib.optionalAttrs (options ? preservation) {
      preservation.preserveAt."/persist".directories = lib.mkIf (proxiedHosts != { }) [
        {
          directory = "/var/lib/caddy";
          user = "caddy";
          group = "caddy";
          mode = "0700";
        }
      ];
    }
  );
}
