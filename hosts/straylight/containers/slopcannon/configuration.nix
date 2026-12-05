{
  config,
  inputs,
  pkgs,
  ...
}:
let
  inherit (config.me) username;
in
{
  imports = [
    inputs.self.lib.commonModules.profiles.base
    inputs.self.nixosModules.ssh-server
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
  systemd.tmpfiles.rules =
    let
      home = config.users.users.${username}.home;
    in
    [
      # nspawn creates the parents of persisted directories as root.
      "d ${home}/.local 0755 ${username} users -"
      "d ${home}/.local/share 0755 ${username} users -"
      # Claude Code follows the link, so its global config lives in the persisted ~/.claude.
      "L ${home}/.claude.json - - - - ${home}/.claude/.claude.json"
      # Caches go here: on disk, never backed up, and cleared on every restart.
      "d /var/tmp/${username} 0700 ${username} users -"
    ];
  # Home is wiped on restart, so Ghostty's ssh-terminfo copy would not last.
  environment.systemPackages = [ pkgs.ghostty.terminfo ];
  # Agents do not need sudo; change the environment through a Nix deploy.
  security.sudo.enable = false;
  # Let LAN clients reach development servers without per-project port rules.
  networking.firewall.trustedInterfaces = [ "eth0" ];
  # Prevent inadvertent access to the client laptop's SSH agent from the container.
  services.openssh.settings.AllowAgentForwarding = false;
  # Support Zed's downloaded language servers and other Linux binaries.
  programs.nix-ld.enable = true;
  users.mutableUsers = false;
  users.allowNoPasswordLogin = true;
}
