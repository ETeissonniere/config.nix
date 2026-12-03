{ pkgs, ... }:
let
  inherit (pkgs) lib;
  tlsGroups = lib.concatStringsSep ":" (import ../lib/crypto.nix).tls.opensslGroups;
  coredns = import ../hosts/chiba/containers/coredns/configuration.nix;
  # The guest reads proxied hostnames from every host; the test needs none.
  inputs.self = {
    outPath = ../.;
    nixosConfigurations = { };
  };
  resolverAddress =
    (lib.head (coredns { inherit inputs lib pkgs; }).networking.interfaces.eth0.ipv4.addresses).address;
  upstreams = [
    "1.1.1.1"
    "1.0.0.1"
  ];
  hostRoutes = map (address: {
    inherit address;
    prefixLength = 32;
  });

  # Trusted by every node, so strict DoT can verify both chiba and the fake Cloudflare.
  certificate = pkgs.runCommand "test-dns-certificate" { } ''
    mkdir $out
    ${lib.getExe pkgs.openssl} req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes \
      -keyout $out/key.pem -out $out/cert.pem -days 36500 -subj /CN=cloudflare-dns.com \
      -addext subjectAltName=DNS:cloudflare-dns.com,DNS:dns.teiss.org
  '';
in
pkgs.testers.runNixOSTest {
  name = "dns-over-tls";
  globalTimeout = 300;

  # Runs chiba's real CoreDNS container config against a fake Cloudflare.
  nodes.resolver = {
    imports = [ coredns ];
    _module.args.inputs = inputs;
    # The VM has no secrets and cannot reach Let's Encrypt, so Caddy serves the test certificate.
    services.caddy.environmentFile = lib.mkForce null;
    services.caddy.settings.apps.tls = lib.mkForce {
      certificates.load_files = [
        {
          certificate = "${certificate}/cert.pem";
          key = "${certificate}/key.pem";
        }
      ];
    };
    networking.interfaces.eth1.ipv4.routes = hostRoutes upstreams;
    security.pki.certificateFiles = [ "${certificate}/cert.pem" ];
    environment.systemPackages = [
      pkgs.dig
      pkgs.knot-dns
      pkgs.openssl
    ];
  };

  # A Caddy host, which resolves through chiba over strict DoT.
  nodes.client = {
    imports = [ ../modules/nixos/encrypted-dns ];
    networking.interfaces.eth1.ipv4.routes = hostRoutes [ resolverAddress ];
    security.pki.certificateFiles = [ "${certificate}/cert.pem" ];
    environment.systemPackages = [ pkgs.curlHTTP3 ];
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

    with subtest("clients can query over post-quantum DNS-over-TLS"):
        resolver.wait_for_open_port(853, "${resolverAddress}")
        for name, expected in [("public.example", "203.0.113.7"), ("dns.teiss.org", "${resolverAddress}")]:
            answer = resolver.wait_until_succeeds(f"kdig +short +tls @${resolverAddress} {name} A").strip()
            assert answer == expected, f"{name}: expected {expected}, got {answer!r}"
        resolver.succeed("openssl s_client -connect ${resolverAddress}:853 -groups ${tlsGroups} </dev/null")

    with subtest("clients can query over DNS-over-HTTPS, including internal names"):
        resolver.wait_for_open_port(443, "${resolverAddress}")
        for name, expected in [("public.example", "203.0.113.7"), ("dns.teiss.org", "${resolverAddress}")]:
            answer = resolver.wait_until_succeeds(f"kdig +short +https=/dns-query +tls-hostname=dns.teiss.org @${resolverAddress} {name} A").strip()
            assert answer == expected, f"{name}: expected {expected}, got {answer!r}"
        # From another machine, so the firewall is in the path.
        h3 = client.succeed(
            "curl --http3-only -sS -o /dev/null -w '%{http_version} %{http_code}' "
            "--resolve dns.teiss.org:443:${resolverAddress} "
            "'https://dns.teiss.org/dns-query?dns=AAABAAABAAAAAAAAA2RucwV0ZWlzcwNvcmcAAAEAAQ'"
        )
        assert h3 == "3 200", f"expected an HTTP/3 DoH answer, got {h3!r}"
        # Probe from the resolver itself, so the firewall cannot hide a LAN listener.
        resolver.succeed("bash -c '</dev/tcp/127.0.0.1/8053'")
        resolver.fail("bash -c '</dev/tcp/${resolverAddress}/8053'")

    def system_lookup(machine, name):
        return machine.succeed(f"getent ahostsv4 {name}").split()[0]

    with subtest("chiba's own lookups go to Cloudflare over DoT"):
        answer = system_lookup(resolver, "public.example")
        assert answer == "203.0.113.7", f"expected the TLS upstream's answer, got {answer!r}"

    with subtest("Caddy hosts resolve through chiba over DoT"):
        client.wait_for_unit("systemd-resolved.service")
        for name, expected in [("public.example", "203.0.113.7"), ("dns.teiss.org", "${resolverAddress}")]:
            answer = system_lookup(client, name)
            assert answer == expected, f"{name}: expected {expected}, got {answer!r}"

    with subtest("plain DNS does not depend on the DoT proxy, and Caddy hosts fail closed"):
        resolver.succeed("systemctl stop caddy.service")
        answer = resolver.succeed("dig +short @${resolverAddress} public.example A").strip()
        assert answer == "203.0.113.7", f"expected the upstream's answer, got {answer!r}"
        # Give resolved every chance to downgrade to chiba's still-working plain port 53.
        client.succeed("resolvectl flush-caches", "resolvectl reset-server-features")
        client.fail("for i in $(seq 10); do getent ahostsv4 public.example && exit 0; sleep 1; done; exit 1")
  '';
}
