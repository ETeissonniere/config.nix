{
  config,
  inputs,
  hostName,
  lib,
  ...
}:
let
  inherit (import ../../../../lib/crypto.nix) ssh;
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
    user = config.me.username;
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
      autoUpdate = true;
      upgrade = true;
    };
  };

  # fseventsd skips volumes with .fseventsd/ignore, which stops Finder burning a core on every
  # /nix/store change. A no_log marker takes precedence and does not stop live events.
  system.activationScripts.postActivation.text = ''
    mkdir -p /nix/.fseventsd
    rm -f /nix/.fseventsd/no_log
    touch /nix/.fseventsd/ignore
  '';

  home-manager = {
    backupFileExtension = "before-nix";
  };
}
