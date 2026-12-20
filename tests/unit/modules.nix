{ inputs }:
let
  lib = inputs.nixpkgs.lib;
  dns = import ../../lib/dns.nix;
in
{
  testEncryptedDnsAndLanTimeBootstrapContract =
    let
      eval = lib.nixosSystem {
        system = "x86_64-linux";
        modules = [
          inputs.self.nixosModules.encrypted-dns
          inputs.self.nixosModules.lan-time
        ];
      };
    in
    {
      expr = {
        nameservers = eval.config.networking.nameservers;
        dotEnabled = eval.config.services.resolved.settings.Resolve.DNSOverTLS;
        resolvedEnabled = eval.config.services.resolved.enable;
        pinnedDnsHost = eval.config.networking.hosts.${dns.address};
        pinnedCloudflareTime = eval.config.networking.hosts."162.159.200.1";
        chronyNts = eval.config.services.chrony.enableNTS;
        chronyPrefersLanNts = lib.hasInfix "server ${dns.dotName} iburst nts prefer" eval.config.services.chrony.extraConfig;
      };
      expected = {
        nameservers = [ "${dns.address}#${dns.dotName}" ];
        dotEnabled = true;
        resolvedEnabled = true;
        pinnedDnsHost = [ dns.dotName ];
        pinnedCloudflareTime = [ "time.cloudflare.com" ];
        chronyNts = true;
        chronyPrefersLanNts = true;
      };
    };

  testChibaNtsBootstrapWithoutDns =
    let
      cfg = inputs.self.nixosConfigurations.chiba.config;
    in
    {
      expr = {
        timeServers = cfg.networking.timeServers;
        pinnedCloudflareTime = cfg.networking.hosts."162.159.200.1";
        chronyEnabled = cfg.services.chrony.enable;
        chronyNts = cfg.services.chrony.enableNTS;
        skipsInitialCertTimeCheck = lib.hasInfix "nocerttimecheck 1" cfg.services.chrony.extraConfig;
      };
      expected = {
        timeServers = [ "time.cloudflare.com" ];
        pinnedCloudflareTime = [ "time.cloudflare.com" ];
        chronyEnabled = true;
        chronyNts = true;
        skipsInitialCertTimeCheck = true;
      };
    };

  testStraylightContainerBackupsSerialize =
    let
      services = inputs.self.nixosConfigurations.straylight.config.systemd.services;
    in
    {
      expr = {
        singleTriggerWants = lib.sort lib.lessThan services.container-backups.wants;
        slopcannonWaitsForHermes = builtins.elem "restic-backups-hermes.service" services.restic-backups-slopcannon.after;
      };
      expected = {
        singleTriggerWants = [
          "restic-backups-hermes.service"
          "restic-backups-slopcannon.service"
        ];
        slopcannonWaitsForHermes = true;
      };
    };
}
