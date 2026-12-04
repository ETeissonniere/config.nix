{ pkgs, ... }:
let
  inherit (pkgs) lib;
  dns = import ../../lib/dns.nix;
  timeServer = "162.159.200.1";
  coredns = ../../hosts/chiba/containers/coredns/configuration.nix;
  hostRoutes = map (address: {
    inherit address;
    prefixLength = 32;
  });

  certificate =
    name: names:
    pkgs.runCommand "test-${name}-certificate" { } ''
      mkdir $out
      ${lib.getExe pkgs.openssl} req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes \
        -keyout $out/key.pem -out $out/cert.pem -days 36500 -subj /CN=${lib.head names} \
        -addext subjectAltName=${lib.concatMapStringsSep "," (n: "DNS:${n}") names}
    '';
  cloudflareCertificate = certificate "cloudflare" [ "time.cloudflare.com" ];
  chibaCertificate = certificate "chiba" [ dns.dotName ];
  renewedCertificate = certificate "chiba-renewed" [ dns.dotName ];
in
{
  globalTimeout = 600;

  # Chiba's real CoreDNS container config, without Caddy, which needs Let's Encrypt.
  nodes.chiba = {
    imports = [ coredns ];
    # The guest reads proxied hostnames from every host; the test needs none.
    _module.args.inputs.self.nixosConfigurations = { };
    services.caddy.enable = lib.mkForce false;
    # The test network is not chiba's LAN.
    services.chrony.extraConfig = "allow 192.168.1.0/24";
    networking.dhcpcd.enable = false;
    networking.interfaces.eth1.ipv4.routes = hostRoutes [ timeServer ];
    security.pki.certificateFiles = [ "${cloudflareCertificate}/cert.pem" ];
  };

  # Straylight's time setup, which reaches chiba only.
  nodes.client = {
    imports = [ ../../modules/nixos/lan-time ];
    networking.interfaces.eth1.ipv4.routes = hostRoutes [ dns.address ];
    security.pki.certificateFiles = [
      "${chibaCertificate}/cert.pem"
      "${renewedCertificate}/cert.pem"
    ];
    environment.systemPackages = [ pkgs.openssl ];
  };

  # A fake time.cloudflare.com that only serves NTS.
  nodes.cloudflare = {
    networking = {
      interfaces.eth1.ipv4 = {
        addresses = [
          {
            address = timeServer;
            prefixLength = 32;
          }
        ];
        routes = hostRoutes [ dns.address ];
      };
      firewall.allowedTCPPorts = [ 4460 ];
      firewall.allowedUDPPorts = [ 123 ];
    };
    services.chrony = {
      enable = true;
      servers = [ ];
      extraConfig = ''
        local stratum 1
        allow all
        ntsservercert ${cloudflareCertificate}/cert.pem
        ntsserverkey ${cloudflareCertificate}/key.pem
      '';
    };
    # Boot cloudflare in parallel, but hold chronyd back until the "synced" subtest.
    systemd.services.chronyd.wantedBy = lib.mkForce [ ];
  };

  testScript =
    { nodes, ... }:
    let
      certificates = "${nodes.chiba.services.caddy.settings.storage.root}/certificates/acme-v02.api.letsencrypt.org-directory/${dns.dotName}";
    in
    ''
      fingerprint = "openssl x509 -noout -fingerprint -sha256"

      def issue(certificate):
          """Stores a certificate the way Caddy does: key first, each file renamed into place."""
          chiba.succeed("mkdir -p ${certificates}")
          for source, name in [("key.pem", "${dns.dotName}.key"), ("cert.pem", "${dns.dotName}.crt")]:
              chiba.succeed(
                  f"cp {certificate}/{source} ${certificates}/.{name}.tmp",
                  f"mv ${certificates}/.{name}.tmp ${certificates}/{name}",
              )

      def assert_served(certificate):
          expected = client.succeed(f"{fingerprint} -in {certificate}/cert.pem").strip()
          client.wait_until_succeeds(
              "openssl s_client -connect ${dns.address}:4460 -servername ${dns.dotName} -alpn ntske/1 </dev/null"
              f" | {fingerprint} | grep -Fx '{expected}'",
              timeout=60,
          )

      start_all()
      chiba.wait_for_unit("multi-user.target")
      client.wait_for_unit("chronyd.service")

      with subtest("chrony waits for Caddy's first certificate"):
          chiba.succeed("systemctl show -P ActiveState chronyd.service | grep -x inactive")
          issue("${chibaCertificate}")
          chiba.wait_for_unit("chronyd.service")
          chiba.wait_for_open_port(4460, "${dns.address}")

      with subtest("an unsynced chiba does not hand out time"):
          # Chiba answers over NTS, but marks its time as unusable.
          client.wait_until_succeeds("chronyc -n ntpdata ${dns.address} | grep -E '^Leap status +: Not synchronised'", timeout=120)
          client.wait_until_succeeds("chronyc -n authdata | grep -E '^${lib.escapeRegex dns.address} +NTS'", timeout=60)
          client.succeed("chronyc tracking | grep -E '^Leap status +: Not synchronised'")
          client.fail("chronyc -n sources | grep '^\\^\\*'")

      with subtest("clients get NTS-verified time from chiba once it is synced"):
          cloudflare.succeed("systemctl start chronyd.service")
          cloudflare.wait_for_unit("chronyd.service")
          chiba.wait_until_succeeds("chronyc -n sources | grep '^\\^\\* ${timeServer}'", timeout=180)
          client.wait_until_succeeds("chronyc burst 4/4 >/dev/null; chronyc -n sources | grep '^\\^\\* ${dns.address}'", timeout=180)
          client.succeed("chronyc tracking | grep -E '^Leap status +: Normal'")

      with subtest("a renewed certificate is served without manual steps"):
          assert_served("${chibaCertificate}")
          issue("${renewedCertificate}")
          assert_served("${renewedCertificate}")
    '';
}
