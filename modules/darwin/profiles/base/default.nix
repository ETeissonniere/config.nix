{
  config,
  inputs,
  hostName,
  lib,
  ...
}:
let
  inherit (import ../../../../lib/crypto.nix) ssh;
  inherit (config.me) username;
in
{
  imports = [
    inputs.nix-homebrew.darwinModules.nix-homebrew
  ];

  nixpkgs.hostPlatform = lib.mkDefault "aarch64-darwin";

  nix.settings.sandbox = true;

  networking = {
    inherit hostName;
    computerName = lib.strings.toSentenceCase hostName;
    localHostName = hostName;
  };

  services.openssh.hostKeys = [ ];

  # Apple's 100-macos.conf puts ecdh-sha2-nistp256 first, and ssh keeps the first KexAlgorithms it reads.
  environment.etc."ssh/ssh_config.d/000-crypto.conf".text = ''
    KexAlgorithms ^${lib.concatStringsSep "," ssh.kexAlgorithms}
  '';

  networking.applicationFirewall = {
    enable = true;
    blockAllIncoming = false;
    allowSigned = true;
    allowSignedApp = true;
    enableStealthMode = false;
  };

  nix-homebrew = {
    enable = true;
    autoMigrate = true;
    user = username;
    extraEnv.HOMEBREW_NO_ANALYTICS = "1";
    taps = {
      "homebrew/homebrew-core" = inputs.homebrew-core;
      "homebrew/homebrew-cask" = inputs.homebrew-cask;
    };
    mutableTaps = false;
  };

  homebrew = {
    enable = true;
    taps = builtins.attrNames config.nix-homebrew.taps;
    onActivation = {
      cleanup = "zap";
      upgrade = true;
    };
  };

  # https://sandydoo.me/writing/2026-12-finder-on-macos-is-slowing-down-your-nix-builds/
  system.activationScripts.postActivation.text = ''
    mkdir -p /nix/.fseventsd
    rm -f /nix/.fseventsd/no_log
    touch /nix/.fseventsd/ignore
  '';
  home-manager.backupFileExtension = "before-nix";

  system.primaryUser = username;
  users.knownUsers = [ username ];
  users.users.${username} = {
    home = "/Users/${username}";
    uid = lib.mkDefault 501;
  };

  security.pam.services.sudo_local.touchIdAuth = true;
}
