{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  hostConfig = config;
  systemctl = "${config.systemd.package}/bin/systemctl";
  machinectl = "${config.systemd.package}/bin/machinectl";
  flock = "${pkgs.util-linux}/bin/flock";
  profileDirectory = name: "/nix/var/nix/profiles/per-container/${name}";
  lockFile = "/run/container-profiles.lock";
  separatelyDeployed = lib.filterAttrs (_: container: container.separateDeploy) config.containers;

  # Also runs for the previous generation on rollback; failing here makes deploy-rs roll back.
  activateGuest =
    name: container:
    let
      system = container.config.system.build.toplevel;
      driver = hostConfig.hardware.nvidia.package.version;
    in
    ''
      exec 9>${lockFile}
      ${flock} 9
      # Otherwise the reload would re-apply the host's built-in guest and pass.
      if ! grep -qxF SYSTEM_PATH=/nix/var/nix/profiles/system /etc/nixos-containers/${name}.conf; then
        echo "The host does not run ${name} from ${profileDirectory name}; deploy the host first." >&2
        exit 1
      fi
    ''
    + lib.optionalString container.nvidia.enable ''
      running_driver=$(cat /sys/module/nvidia/version 2>/dev/null || echo none)
      if [ "$running_driver" != ${driver} ]; then
        echo "${name} needs NVIDIA driver ${driver} but the host runs $running_driver; deploy and reboot the host first." >&2
        exit 1
      fi
    ''
    + ''
      ${systemctl} reload-or-restart container@${name}
      leader=$(${machinectl} show --property=Leader --value ${name})
      running_system=$(readlink /proc/"$leader"/root/run/current-system)
      if [ "$running_system" != ${system} ]; then
        echo "${name} runs $running_system instead of ${system}." >&2
        exit 1
      fi
    '';
in
{
  options.containers = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule (
        { name, config, ... }:
        {
          options = {
            separateDeploy = lib.mkEnableOption ''
              running the guest system from its own profile on the host,
              ${profileDirectory name}/system, which is deployed independently
              of the host. The host only seeds that profile when it is missing'';
            activatable = lib.mkOption {
              type = lib.types.package;
              readOnly = true;
              description = "The guest system wrapped for deploy-rs, which applies it in the running container.";
              default =
                inputs.deploy-rs.lib.${pkgs.stdenv.hostPlatform.system}.activate.custom
                  config.config.system.build.toplevel
                  (activateGuest name config);
            };
          };

          # Upstream binds the per-container profiles over the guest's, so this is the guest system.
          config.path = lib.mkIf config.separateDeploy (lib.mkForce "/nix/var/nix/profiles/system");
        }
      )
    );
  };

  config = lib.mkIf (config.boot.enableContainers && separatelyDeployed != { }) {
    # Never touch an existing profile: host deploys must not downgrade deployed guests.
    system.activationScripts.container-profiles.text = ''
      (
        ${flock} 9
    ''
    + lib.concatStrings (
      lib.mapAttrsToList (name: container: ''
        if [ ! -e ${profileDirectory name}/system ]; then
          mkdir -p ${profileDirectory name}
          # The generation links nix-env would create, without needing the Nix database.
          ln -sfn ${container.activatable} ${profileDirectory name}/system-1-link
          ln -sfn system-1-link ${profileDirectory name}/system
        fi
      '') separatelyDeployed
    )
    + ''
      ) 9>${lockFile}
    '';
  };
}
