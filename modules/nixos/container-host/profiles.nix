{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  systemctl = "${config.systemd.package}/bin/systemctl";
  profileDirectory = name: "/nix/var/nix/profiles/per-container/${name}";
  separatelyDeployed = lib.filterAttrs (_: container: container.separateDeploy) config.containers;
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
              # The container's ExecReload runs switch-to-configuration from the profile
              # inside the guest; starting an inactive container boots it from there.
              default =
                inputs.deploy-rs.lib.${pkgs.stdenv.hostPlatform.system}.activate.custom
                  config.config.system.build.toplevel
                  "${systemctl} reload-or-restart container@${name}";
            };
          };

          # Upstream binds the host's per-container profile directory over the guest's
          # /nix/var/nix/profiles, so this path resolves to the deployed guest system.
          config.path = lib.mkIf config.separateDeploy (lib.mkForce "/nix/var/nix/profiles/system");
        }
      )
    );
  };

  config = lib.mkIf (config.boot.enableContainers && separatelyDeployed != { }) {
    # Runs before units are started or reloaded, so a fresh install, a reboot
    # and the switch from an inline guest all find a system to run. An existing
    # profile is never touched: host deploys must not downgrade deployed guests.
    system.activationScripts.container-profiles.text = lib.concatStrings (
      lib.mapAttrsToList (name: container: ''
        if [ ! -e ${profileDirectory name}/system ]; then
          mkdir -p ${profileDirectory name}
          # The generation links nix-env would create, without needing the Nix database.
          ln -sfn ${container.activatable} ${profileDirectory name}/system-1-link
          ln -sfn system-1-link ${profileDirectory name}/system
        fi
      '') separatelyDeployed
    );
  };
}
