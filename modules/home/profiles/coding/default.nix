{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
{
  imports = [
    ./agents.nix
    ./gh.nix
    ./git.nix
    ./scauth.nix
    inputs.self.homeModules.sshkey
  ];

  home.packages = [ pkgs.python3Packages.huggingface-hub ];

  home.activation.createDeveloperDirectory = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run mkdir -p ${lib.escapeShellArg "${config.home.homeDirectory}/Developer"}
  '';

  sshKey.enable = lib.mkDefault pkgs.stdenv.hostPlatform.isLinux;
  programs.git.signing.key = lib.mkDefault (
    if pkgs.stdenv.hostPlatform.isDarwin then
      config.programs.scauth.identities.default.publicKeyFile
    else
      config.sshKey.path
  );
}
