{ config, pkgs, ... }:
let
  inherit ((import ../../../../lib/dns.nix)) dotName;
  caddyCertificates = "${config.services.caddy.settings.storage.root}/certificates/acme-v02.api.letsencrypt.org-directory/${dotName}";
  # Caddy writes the key before the certificate, and only rewrites the metadata between renewals.
  caddyCertificate = "${caddyCertificates}/${dotName}.crt";
  stateDir = config.services.chrony.directory;
  install = "${pkgs.coreutils}/bin/install -m 0440 -g chrony";
in
{
  # Serves the LAN NTS under the name Caddy already holds a certificate for, so
  # clients verify chiba the same way they verify its DNS-over-TLS.
  imports = [ ../../../../modules/nixos/nts-time ];

  networking.firewall = {
    allowedTCPPorts = [ 4460 ];
    allowedUDPPorts = [ 123 ];
  };

  services.chrony = {
    # nspawn withholds CAP_SYS_TIME. The host's chrony disciplines the shared clock,
    # and this one tracks it against its own NTS source, so it only serves verified time.
    extraFlags = [ "-x" ];
    enableRTCTrimming = false;
    extraConfig = ''
      allow 192.168.86.0/24
      ntsservercert ${stateDir}/nts.crt
      ntsserverkey ${stateDir}/nts.key
    '';
  };

  systemd.services.chronyd = {
    # Until Caddy has a certificate, the path unit below starts chrony once it does.
    unitConfig.ConditionPathExists = caddyCertificate;
    # chrony reads these after dropping root, and Caddy keeps them private to itself.
    serviceConfig.ExecStartPre = [
      "${install} ${caddyCertificates}/${dotName}.crt ${stateDir}/nts.crt"
      "${install} ${caddyCertificates}/${dotName}.key ${stateDir}/nts.key"
    ];
  };

  # chrony only loads the certificate at start.
  systemd.paths.nts-certificate-renewal = {
    wantedBy = [ "paths.target" ];
    pathConfig.PathChanged = caddyCertificate;
  };
  systemd.services.nts-certificate-renewal = {
    serviceConfig.Type = "oneshot";
    script = "systemctl restart chronyd.service";
  };
}
