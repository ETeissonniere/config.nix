{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.nas;
  user = config.users.users.${config.system.primaryUser};
  serverEnv = {
    NAS_HOST = cfg.smbServerHost;
    NAS_ACCOUNT = cfg.smbAccount;
  };
  installPassword = pkgs.writeShellApplication {
    name = "nas-install-password";
    runtimeInputs = [
      pkgs.age
      pkgs.age-plugin-se
    ];
    runtimeEnv = serverEnv // {
      AGE_PASSWORD_FILE = "${cfg.agePasswordFile}";
      PASSWORD_PROMPT = "${./password-prompt.exp}";
      CREDENTIAL_REVISION = builtins.hashString "sha256" "${cfg.agePasswordFile} ${cfg.smbServerHost} ${cfg.smbAccount} ${./install-password.sh}";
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
  options.services.nas = {
    enable = lib.mkEnableOption "NAS credentials and share mounts for the primary user";
    smbServerHost = lib.mkOption {
      type = lib.types.str;
      description = "NAS hostname, used for the Keychain item and SMB mounts.";
    };
    smbAccount = lib.mkOption {
      type = lib.types.str;
      description = "SMB account on the NAS.";
    };
    smbShares = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "SMB shares to keep mounted while the NAS is reachable.";
    };
    agePasswordFile = lib.mkOption {
      type = lib.types.path;
      description = "SMB password encrypted to the primary user's Secure Enclave age identity, saved to their login Keychain at activation.";
    };
  };
  config = lib.mkIf cfg.enable {
    system.activationScripts.postActivation.text = lib.mkOrder 900 ''
      echo >&2 "Installing NAS credentials..."
      /bin/launchctl asuser ${toString user.uid} /usr/bin/sudo -H -u ${lib.escapeShellArg user.name} \
        ${lib.getExe installPassword} || exit 1
    '';
    launchd.user.agents.nas = lib.mkIf (cfg.smbShares != [ ]) {
      command = lib.escapeShellArgs (
        [ (lib.getExe mountShares) ]
        ++ map (
          share: "//${lib.escapeURL cfg.smbAccount}@${cfg.smbServerHost}/${lib.escapeURL share}"
        ) cfg.smbShares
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
