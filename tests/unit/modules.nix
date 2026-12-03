{ inputs }:
let
  lib = inputs.nixpkgs.lib;
  pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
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

  testHomeSshKeyDisabledProducesNoActivationEntry =
    let
      eval = inputs.home-manager.lib.homeManagerConfiguration {
        inherit pkgs;
        modules = [
          inputs.self.homeModules.sshkey
          {
            home = {
              username = "tester";
              homeDirectory = "/home/tester";
              stateVersion = "25.05";
            };
          }
        ];
      };
    in
    {
      expr = eval.config.home.activation ? createSshKey;
      expected = false;
    };

  testHomeSshKeyEscapesCustomPathWithSpaces =
    let
      eval = inputs.home-manager.lib.homeManagerConfiguration {
        inherit pkgs;
        modules = [
          inputs.self.homeModules.sshkey
          {
            home = {
              username = "tester";
              homeDirectory = "/home/tester";
              stateVersion = "25.05";
            };
            sshKey = {
              enable = true;
              path = "/home/tester/my keys/id_ed25519";
            };
          }
        ];
      };
      script = eval.config.home.activation.createSshKey.data;
    in
    {
      expr = {
        escapesDir = lib.hasInfix "'/home/tester/my keys'" script;
        escapesKeyPath = lib.hasInfix "'/home/tester/my keys/id_ed25519'" script;
      };
      expected = {
        escapesDir = true;
        escapesKeyPath = true;
      };
    };
}
