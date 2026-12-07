{
  inputs,
  lib,
  pkgs,
  ...
}:
let
  dns = import ../../../../lib/dns.nix;
  inherit (import ../../../../lib/crypto.nix) tls;
  staticAddress = dns.address;
  inherit (dns) dotName;
  # Plain-HTTP DoH backend that Caddy proxies to, bound to loopback only.
  dohInternalPort = 8053;
  publicResolvers = ''
    forward . tls://1.1.1.1 tls://1.0.0.1 {
      tls_servername cloudflare-dns.com
    }
  '';
  proxiedHostnames = lib.concatMapAttrs (
    hostName: system:
    lib.genAttrs (lib.attrNames system.config.services.caddy.virtualHosts) (_: "${hostName}.local")
  ) inputs.self.nixosConfigurations;
  teissOrgZone = ''
    hosts {
      ${staticAddress} ${dotName}
      fallthrough
    }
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
    ${publicResolvers}
    log
  '';
  publicZone = ''
    ${publicResolvers}
    cache 30
    log
  '';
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
  imports = [
    ./nts-server.nix
    # The DNS VM tests import this config outside container-host, which normally supplies the option.
    ../../../../modules/nixos/persistence
  ];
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
      "1.1.1.1#cloudflare-dns.com"
      "1.0.0.1#cloudflare-dns.com"
    ];
    firewall = {
      allowedTCPPorts = [
        53
        443
        853
      ];
      allowedUDPPorts = [
        53
        443
      ];
    };
  };
  services.resolved = {
    enable = true;
    settings.Resolve = {
      MulticastDNS = "resolve";
      LLMNR = false;
      DNSOverTLS = true;
    };
  };
  # Caddy terminates DNS-over-TLS and DNS-over-HTTPS and hands plain queries to
  # CoreDNS, so port 53 never depends on the certificate. Until one is issued,
  # TLS handshakes just fail.
  # Keeps Caddy's ACME account and certificate so restarts don't reissue.
  persistence.directories = [ "/var/lib/caddy" ];
  services.caddy = {
    enable = true;
    # The DNS VM tests import this config with plain nixpkgs, without the flake overlay.
    package = pkgs.callPackage ../../../../packages/caddy-cloudflare { };
    environmentFile = "/run/secrets/caddy.env";
    settings.storage = {
      module = "file_system";
      # Caddy's default, pinned because chrony reads the certificate from it.
      root = "/var/lib/caddy/.local/share/caddy";
    };
    settings.apps = {
      tls = {
        certificates.automate = [ dotName ];
        automation.policies = [
          {
            subjects = [ dotName ];
            issuers = [
              {
                module = "acme";
                # Also names the storage directory chrony reads the certificate from.
                ca = "https://acme-v02.api.letsencrypt.org/directory";
                email = "{env.ACME_EMAIL}";
                challenges.dns = {
                  provider = {
                    name = "cloudflare";
                    api_token = "{env.CF_API_TOKEN}";
                  };
                  # Query public DNS; this container's own CoreDNS shadows teiss.org.
                  resolvers = [
                    "1.1.1.1"
                    "1.0.0.1"
                  ];
                };
              }
            ];
          }
        ];
      };
      http.servers.doh = {
        listen = [ "${staticAddress}:443" ];
        automatic_https.disable_redirects = true;
        routes = [
          {
            match = [
              {
                host = [ dotName ];
                path = [ "/dns-query" ];
              }
            ];
            handle = [
              {
                handler = "reverse_proxy";
                upstreams = [ { dial = "127.0.0.1:${toString dohInternalPort}"; } ];
              }
            ];
          }
        ];
      };
      layer4.servers.dot = {
        listen = [ "${staticAddress}:853" ];
        routes = [
          {
            handle = [
              {
                handler = "tls";
                connection_policies = [
                  {
                    alpn = [ "dot" ];
                    protocol_min = tls.caddyProtocols;
                    default_sni = dotName;
                  }
                ];
              }
              {
                handler = "proxy";
                upstreams = [ { dial = [ "tcp/127.0.0.1:53" ]; } ];
              }
            ];
          }
        ];
      };
    };
  };
  services.coredns = {
    enable = true;
    config = ''
      teiss.org {
        # Leave 127.0.0.53 available for systemd-resolved's mDNS-capable stub.
        bind ${staticAddress} 127.0.0.1
        ${teissOrgZone}
      }

      https://teiss.org:${toString dohInternalPort} {
        bind 127.0.0.1
        ${teissOrgZone}
      }

      . {
        bind ${staticAddress} 127.0.0.1
        ${publicZone}
      }

      https://.:${toString dohInternalPort} {
        bind 127.0.0.1
        ${publicZone}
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
