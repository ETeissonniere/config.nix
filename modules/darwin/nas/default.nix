{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  server = import ./server.nix;
  shares = [ "personal_folder" ];
  user = config.users.users.${config.system.primaryUser};
  passwordFile = config.age.secrets.personal-nas-password.file;
  serverEnv = {
    NAS_HOST = server.host;
    NAS_ACCOUNT = server.account;
  };
  installPassword = pkgs.writeShellApplication {
    name = "nas-install-password";
    runtimeInputs = [
      pkgs.age
      pkgs.age-plugin-se
    ];
    runtimeEnv = serverEnv // {
      AGE_PASSWORD_FILE = "${passwordFile}";
      PASSWORD_PROMPT = "${./password-prompt.exp}";
      CREDENTIAL_REVISION = builtins.hashString "sha256" "${passwordFile} ${server.host} ${server.account} ${./install-password.sh}";
    };
    text = builtins.readFile ./install-password.sh;
  };
  mountShares = pkgs.writeShellApplication {
    name = "nas-mount";
    runtimeEnv = serverEnv;
    text = builtins.readFile ./mount.sh;
  };
in
{
  options.services.nas.enable = lib.mkEnableOption "NAS credentials and share mounts for the primary user";

  config = lib.mkIf config.services.nas.enable {
    age = {
      # NAS setup decrypts the host ciphertext as the user with its Secure Enclave key.
      enable = false;
      secrets.personal-nas-password.rekeyFile = inputs.self.lib.secrets.shared.personal-nas-password;
    };
    system.activationScripts.postActivation.text = lib.mkOrder 900 ''
      echo >&2 "Installing NAS credentials..."
      /bin/launchctl asuser ${toString user.uid} /usr/bin/sudo -H -u ${lib.escapeShellArg user.name} \
        ${lib.getExe installPassword} || exit 1
    '';
    launchd.user.agents.nas = {
      command = lib.escapeShellArgs (
        [ (lib.getExe mountShares) ]
        ++ map (share: "//${lib.escapeURL server.account}@${server.host}/${lib.escapeURL share}") shares
      );
      serviceConfig = {
        RunAtLoad = true;
        LaunchEvents."com.apple.notifyd.matching".network-change.Notification =
          "com.apple.system.config.network_change";
        ProcessType = "Background";
      };
    };
  };
}
