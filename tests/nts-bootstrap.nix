{ pkgs, ... }:
let
  inherit (pkgs) lib;
  timeServer = "162.159.200.1";

  # Only valid from build time, so a client stuck in 2001 sees it as not yet valid.
  certificate = pkgs.runCommand "test-nts-certificate" { } ''
    mkdir $out
    ${lib.getExe pkgs.openssl} req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes \
      -keyout $out/key.pem -out $out/cert.pem -days 36500 -subj /CN=time.cloudflare.com \
      -addext subjectAltName=DNS:time.cloudflare.com
  '';
in
pkgs.testers.runNixOSTest {
  name = "nts-bootstrap";
  globalTimeout = 300;
  defaults.virtualisation.memorySize = 512;

  # Chiba's real time setup, booting with no DNS and a clock far in the past.
  nodes.chiba = {
    imports = [ ../hosts/chiba/time.nix ];
    networking.interfaces.eth1.ipv4.routes = [
      {
        address = timeServer;
        prefixLength = 32;
      }
    ];
    networking.nameservers = lib.mkForce [ ];
    security.pki.certificateFiles = [ "${certificate}/cert.pem" ];
    virtualisation.qemu.options = [ "-rtc base=2001-01-01T00:00:00" ];
  };

  # A fake time.cloudflare.com that only serves NTS.
  nodes.cloudflare = {
    networking = {
      interfaces.eth1.ipv4.addresses = [
        {
          address = timeServer;
          prefixLength = 32;
        }
      ];
      firewall.allowedTCPPorts = [ 4460 ];
      firewall.allowedUDPPorts = [ 123 ];
    };
    services.chrony = {
      enable = true;
      servers = [ ];
      extraConfig = ''
        local stratum 1
        allow all
        ntsservercert ${certificate}/cert.pem
        ntsserverkey ${certificate}/key.pem
      '';
    };
  };

  testScript = ''
    cloudflare.start()
    cloudflare.wait_for_unit("chronyd.service")
    cloudflare.wait_for_open_port(4460)

    chiba.start()
    chiba.wait_for_unit("chronyd.service")

    with subtest("a clock far in the past is corrected over NTS without DNS"):
        chiba.wait_until_succeeds("test $(date +%Y) -ge 2026", timeout=120)
        # Proves the clock really started out wrong, before the certificate's validity.
        step = chiba.succeed("journalctl -u chronyd -o cat | grep -oP 'System clock wrong by -?\\K[0-9.e+]+'").split()[0]
        assert float(step) > 365 * 86400, f"expected a step of years, got {step} seconds"
        auth = chiba.succeed("chronyc -n authdata")
        assert "NTS" in auth, f"expected an NTS source, got {auth!r}"
  '';
}
