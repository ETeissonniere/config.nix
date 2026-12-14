{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (pkgs.stdenv.hostPlatform) isDarwin;
  sshDirectory = "${config.home.homeDirectory}/.ssh";
  sshKey = "${sshDirectory}/id_ed25519";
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
      run mkdir -p ${sshDirectory}
      run chmod 700 ${sshDirectory}
      if [ ! -e ${sshKey} ]; then
        run ${pkgs.openssh}/bin/ssh-keygen -t ed25519 -N "" \
          -C ${lib.escapeShellArg config.home.username} -f ${sshKey}
      fi
    ''
  );

  programs.git.signing.key = lib.mkDefault (
    if isDarwin then config.programs.scauth.identities.default.publicKeyFile else sshKey
  );
}
