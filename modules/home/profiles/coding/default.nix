{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (pkgs.stdenv.hostPlatform) isDarwin;
  sshKey = "${config.home.homeDirectory}/.ssh/id_ed25519";
  quotedSshDirectory = lib.escapeShellArg (dirOf sshKey);
  quotedSshKey = lib.escapeShellArg sshKey;
in
{
  imports = [
    ./agents.nix
    ./gh.nix
    ./git.nix
    ./scauth.nix
  ];

  home.packages = [ pkgs.python3Packages.huggingface-hub ];

  home.activation.createDeveloperDirectory = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run mkdir -p ${lib.escapeShellArg "${config.home.homeDirectory}/Developer"}
  '';

  home.activation.createSshKey = lib.mkIf (!isDarwin) (
    lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      run mkdir -p ${quotedSshDirectory}
      run chmod 700 ${quotedSshDirectory}
      if [ ! -e ${quotedSshKey} ]; then
        run ${pkgs.openssh}/bin/ssh-keygen -t ed25519 -N "" \
          -C ${lib.escapeShellArg config.home.username} -f ${quotedSshKey}
      fi
    ''
  );

  programs.git.signing.key = lib.mkDefault (
    if isDarwin then config.programs.scauth.identities.default.publicKeyFile else sshKey
  );
}
