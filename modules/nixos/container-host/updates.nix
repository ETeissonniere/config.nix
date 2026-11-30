{ config, lib, ... }:
{
  # Upstream restarts the whole container whenever its guest system changes,
  # which kills long-running work inside it. Instead, apply guest-only changes
  # in place: switch-to-configuration reloads a unit whose only change is
  # X-Reload-Triggers, and the container's ExecReload runs
  # `switch-to-configuration test` inside the running guest. Anything else that
  # changes (nspawn flags, binds, limits, devices, secrets) still restarts it.
  config = lib.mkIf config.boot.enableContainers {
    systemd.services = lib.mapAttrs' (
      name: container:
      let
        settings = config.environment.etc."nixos-containers/${name}.conf".text;
        # The settings file without the guest system assignment. Its string context
        # must go too, or the trigger file would still change with every guest.
        # Other uses of the guest path, such as a bind source, stay and restart.
        shellSettings = builtins.unsafeDiscardStringContext (
          lib.replaceStrings [ "SYSTEM_PATH=${container.path}\n" ] [ "" ] settings
        );
      in
      # Upstream never restarts manually started containers on activation; keep that.
      lib.nameValuePair "container@${name}" (
        lib.mkIf container.autoStart {
          reloadTriggers = [ container.path ];
          # Forced to drop upstream's guest-path triggers; this replaces every other
          # restartTriggers definition, so secrets are listed here.
          restartTriggers = lib.mkForce ([ shellSettings ] ++ map (secret: secret.file) container.secrets);
        }
      )
    ) config.containers;
  };
}
