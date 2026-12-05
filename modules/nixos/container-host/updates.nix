{ config, lib, ... }:
{
  config = lib.mkIf config.boot.enableContainers {
    systemd.services = lib.mapAttrs' (
      name: container:
      let
        settings = config.environment.etc."nixos-containers/${name}.conf".text;
        # Discard string context so the trigger file does not still change with every guest.
        shellSettings = builtins.unsafeDiscardStringContext (
          lib.replaceStrings [ "SYSTEM_PATH=${container.path}\n" ] [ "" ] settings
        );
      in
      # Upstream never restarts manually started containers on activation; keep that.
      lib.nameValuePair "container@${name}" (
        lib.mkIf container.autoStart {
          # mkForce drops upstream's guest-path triggers and all other restartTriggers, so secrets are listed here.
          restartTriggers = lib.mkForce (
            [ shellSettings ]
            ++ lib.mapAttrsToList (
              file: source:
              "${file}=${
                config.age.secrets.${lib.removeSuffix ".age" (builtins.unsafeDiscardStringContext (baseNameOf source))}.file
              }"
            ) container.secrets
          );
        }
      )
    ) config.containers;
  };
}
