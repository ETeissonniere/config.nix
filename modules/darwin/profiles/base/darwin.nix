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
  assertions =
    let
      setsKex = text: text != null && lib.hasInfix "KexAlgorithms" text;
      systemFiles = lib.attrNames (
        lib.filterAttrs (
          name: file: lib.hasPrefix "ssh/ssh_config" name && setsKex (file.text or null)
        ) config.environment.etc
      );
      userFiles = lib.filterAttrs (
        _: user: setsKex (user.home.file.".ssh/config".text or null)
      ) config.home-manager.users;
    in
    [
      {
        assertion = systemFiles == [ "ssh/ssh_config.d/000-crypto.conf" ] && userFiles == { };
        message = "KexAlgorithms must be set only in ssh_config.d/000-crypto.conf: a file sorting after Apple's 100-macos.conf is ignored, and a second definition hides this one.";
      }
    ];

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

  home-manager = {
    backupFileExtension = "before-nix";
  };
}
