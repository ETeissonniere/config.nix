{ config, inputs, ... }:
let
  inherit (config.me) username;
in
{
  imports = [
    inputs.self.lib.commonModules.profiles.base
    inputs.self.nixosModules.ssh-server
    inputs.self.nixosModules.profiles.reverse-proxy
    # The Codex sandbox needs a workaround to run in the systemd-nspawn container.
    ./codex-fixes.nix
    ./microvm-network-tests.nix
    ./t3-browser.nix
  ];
  users.users.${username} = {
    isNormalUser = true;
    uid = 1000;
    homeMode = "700";
    # So the T3 Code server runs even without an SSH session.
    linger = true;
  };
  # Agents do not need sudo; change the environment through a Nix deploy.
  security.sudo.enable = false;
  services.caddy = {
    environmentFile = "/run/secrets/slopcannon-caddy-environment";
    virtualHosts."t3.teiss.org".extraConfig = ''
      # T3's default port; the T3 user service listens only on loopback.
      reverse_proxy 127.0.0.1:3773
    '';
  };
  # Let LAN clients reach development servers without per-project port rules.
  networking.firewall.trustedInterfaces = [ "eth0" ];
  # Prevent inadvertent access to the client laptop's SSH agent from the container.
  services.openssh.settings.AllowAgentForwarding = false;
  # Support Zed's downloaded language servers and other Linux binaries.
  programs.nix-ld.enable = true;
  users.mutableUsers = false;
  users.allowNoPasswordLogin = true;
}
