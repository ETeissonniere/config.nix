{ inputs, lib, ... }:
let
  staticAddress = "192.168.86.51";
  # Hostnames each container host's Caddy serves, answered with that host's LAN address.
  # Guests appear in nixosConfigurations too, but only hosts can run containers.
  hostSystems = lib.filterAttrs (
    name: _: builtins.pathExists (inputs.self + "/hosts/${name}/configuration.nix")
  ) inputs.self.nixosConfigurations;
  proxiedHostnames = lib.concatMapAttrs (
    hostName: system:
    lib.genAttrs (lib.attrNames system.config.services.caddy.virtualHosts) (_: "${hostName}.local")
  ) hostSystems;
  nasAliases = [
    "grimmory"
    "shelfmark"
    "dockhand"
    "nas"
    "immich"
    "gitea"
    "sonarr"
    "radarr"
    "prowlarr"
    "qbit"
    "jellyfin"
    "bazarr"
  ];
in
{
  networking = {
    interfaces.eth0 = {
      useDHCP = false;
      ipv4.addresses = [
        {
          address = staticAddress;
          prefixLength = 24;
        }
      ];
    };
    defaultGateway = "192.168.86.1";
    nameservers = [
      "1.1.1.1"
      "1.0.0.1"
    ];
    firewall = {
      allowedTCPPorts = [ 53 ];
      allowedUDPPorts = [ 53 ];
    };
  };
  services.resolved = {
    enable = true;
    settings.Resolve = {
      MulticastDNS = "resolve";
      LLMNR = false;
    };
  };
  services.coredns = {
    enable = true;
    config = ''
      teiss.org {
        # Leave 127.0.0.53 available for systemd-resolved's mDNS-capable stub.
        bind ${staticAddress} 127.0.0.1
        ${lib.concatMapAttrsStringSep "\n" (hostname: target: ''
          rewrite stop {
            name exact ${hostname} ${target}
            answer auto
          }'') proxiedHostnames}
        rewrite stop {
          name regex ^(${lib.concatStringsSep "|" nasAliases})[.]teiss[.]org[.]$ gollum.local.
          answer auto
        }
        rewrite stop {
          name regex ^([a-z0-9-]+)[.]lan[.]teiss[.]org[.]$ {1}.local.
          answer auto
        }
        forward local 127.0.0.53
        # Names without a local alias still resolve publicly.
        forward . 1.1.1.1 1.0.0.1
        log
      }

      . {
        bind ${staticAddress} 127.0.0.1
        forward . 1.1.1.1 1.0.0.1
        cache 30
        log
      }
    '';
  };
  systemd.services.coredns = {
    wants = [ "systemd-resolved.service" ];
    after = [ "systemd-resolved.service" ];
    serviceConfig = {
      ProtectSystem = "strict";
      ProtectHome = true;
      PrivateTmp = true;
      PrivateDevices = true;
      ProtectKernelTunables = true;
      ProtectKernelModules = true;
      ProtectControlGroups = true;
      RestrictSUIDSGID = true;
      RestrictAddressFamilies = [
        "AF_INET"
        "AF_INET6"
        "AF_UNIX"
      ];
    };
  };
}
