{ pkgs, ... }:
let
  inherit (pkgs) lib;
  tlsGroups = lib.concatStringsSep ":" (import ../lib/crypto.nix).tls.opensslGroups;
  coredns = (import ../hosts/chiba/containers/coredns { inherit lib; }).containers.coredns.config;
  resolverAddress = (lib.head coredns.networking.interfaces.eth0.ipv4.addresses).address;
  upstreams = [
    "1.1.1.1"
    "1.0.0.1"
  ];
  hostRoutes = map (address: {
    inherit address;
    prefixLength = 32;
  });

  certificate = pkgs.runCommand "fake-cloudflare-dns-certificate" { } ''
    mkdir $out
    ${lib.getExe pkgs.openssl} req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes \
      -keyout $out/key.pem -out $out/cert.pem -days 36500 \
      -subj /CN=cloudflare-dns.com -addext subjectAltName=DNS:cloudflare-dns.com
  '';
in
pkgs.testers.runNixOSTest {
  name = "dns-over-tls";

  # Runs chiba's real CoreDNS container config against a fake Cloudflare.
  nodes.resolver = {
    imports = [ coredns ];
    networking.interfaces.eth1.ipv4.routes = hostRoutes upstreams;
    security.pki.certificateFiles = [ "${certificate}/cert.pem" ];
    environment.systemPackages = [
      pkgs.dig
      pkgs.openssl
    ];
  };

  nodes.cloudflare = {
    networking = {
      interfaces.eth1.ipv4 = {
        addresses = map (address: {
          inherit address;
          prefixLength = 32;
        }) upstreams;
        routes = hostRoutes [ resolverAddress ];
      };
      firewall.allowedTCPPorts = [
        53
        853
      ];
      firewall.allowedUDPPorts = [ 53 ];
    };

    # Only TLS 1.3 with ML-KEM reaches the real answers; plaintext port 53 returns a decoy.
    services.nginx = {
      enable = true;
      streamConfig = ''
        server {
          listen 853 ssl;
          ssl_certificate ${certificate}/cert.pem;
          ssl_certificate_key ${certificate}/key.pem;
          ssl_protocols TLSv1.3;
          ssl_ecdh_curve ${tlsGroups};
          proxy_pass 127.0.0.1:5300;
        }
      '';
    };
    services.coredns = {
      enable = true;
      config = ''
        .:5300 {
          bind 127.0.0.1
          hosts {
            203.0.113.7 public.example public.teiss.org
          }
        }
        .:53 {
          hosts {
            203.0.113.66 public.example public.teiss.org
          }
        }
      '';
    };
  };

  testScript = ''
    start_all()
    cloudflare.wait_for_unit("nginx.service")
    cloudflare.wait_for_unit("coredns.service")
    resolver.wait_for_unit("coredns.service")
    resolver.wait_for_open_port(53, "127.0.0.1")

    with subtest("the fake upstream only accepts post-quantum TLS"):
        tls = "openssl s_client -connect 1.1.1.1:853 -servername cloudflare-dns.com -verify_return_error </dev/null"
        resolver.succeed(f"{tls} -groups ${tlsGroups}")
        resolver.fail(f"{tls} -groups X25519:P-256")

    for name in ["public.example", "public.teiss.org"]:
        with subtest(f"{name} resolves through post-quantum DNS-over-TLS"):
            answer = resolver.succeed(f"dig +short @127.0.0.1 {name} A").strip()
            assert answer == "203.0.113.7", f"expected the TLS upstream's answer, got {answer!r}"
  '';
}
