{ config, lib, ... }:
let
  dns = import ../../../../lib/dns.nix;
  staticAddress = dns.address;
  inherit (dns) dotName;
  # CoreDNS serves DNS-over-HTTPS without TLS here for Caddy; the firewall keeps it off the LAN.
  dohBackendPort = 8053;
  publicResolvers = ''
    forward . tls://1.1.1.1 tls://1.0.0.1 {
      tls_servername cloudflare-dns.com
    }
  '';
  slopkiddyAliases = [ "openwebui" ];
  slopcannonAliases = [ "t3" ];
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
  containers.coredns = {
    limits = {
      MemoryMax = "256M";
      TasksMax = 128;
    };
    ephemeral = true;
    # Keeps Caddy's ACME account and certificate so restarts don't reissue.
    persistence = {
      directory = "/persist/coredns";
      directories = [ "/var/lib/caddy" ];
    };
    extraFlags = [
      "--bind-ro=${builtins.dirOf config.age.secrets.caddy-environment.path}:/run/secrets:idmap"
    ];
    config = { pkgs, ... }: {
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
          allowedUDPPorts = [ 53 ];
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
      services.caddy = {
        enable = true;
        package = pkgs.callPackage ../../../../packages/caddy-cloudflare { };
        environmentFile = "/run/secrets/caddy.env";
        settings.apps = {
          tls = {
            certificates.automate = [ dotName ];
            automation.policies = [
              {
                subjects = [ dotName ];
                issuers = [
                  {
                    module = "acme";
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
            # HTTP/3 would also need UDP 443.
            protocols = [
              "h1"
              "h2"
            ];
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
                    upstreams = [ { dial = "127.0.0.1:${toString dohBackendPort}"; } ];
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
          teiss.org https://teiss.org:${toString dohBackendPort} {
            # Leave 127.0.0.53 available for systemd-resolved's mDNS-capable stub.
            bind ${staticAddress} 127.0.0.1
            hosts {
              ${staticAddress} ${dotName}
              fallthrough
            }
            rewrite stop {
              name regex ^(${lib.concatStringsSep "|" slopkiddyAliases})[.]teiss[.]org[.]$ slopkiddy.local.
              answer auto
            }
            rewrite stop {
              name regex ^(${lib.concatStringsSep "|" slopcannonAliases})[.]teiss[.]org[.]$ slopcannon.local.
              answer auto
            }
            rewrite stop {
              name regex ^(${lib.concatStringsSep "|" nasAliases})[.]teiss[.]org[.]$ gollum.local.
              answer auto
            }
            rewrite stop {
              name exact auth.teiss.org reverse-proxy.local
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
          }

          . https://.:${toString dohBackendPort} {
            bind ${staticAddress} 127.0.0.1
            ${publicResolvers}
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
      system.stateVersion = "26.05";
    };
  };
  systemd.services."container@coredns".restartTriggers = [
    config.age.secrets.caddy-environment.file
  ];
}
