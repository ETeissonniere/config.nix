{ config, lib, ... }:
let
  renderNode = "/dev/dri/renderD128";
  enabled = lib.filterAttrs (_: container: container.intelGpu.enable) config.containers;
in
{
  options.containers = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule (
        { config, ... }:
        {
          options.intelGpu.enable = lib.mkEnableOption "video transcoding on the host's Intel GPU";

          config = lib.mkIf config.intelGpu.enable {
            allowedDevices = [
              {
                node = renderNode;
                modifier = "rw";
              }
            ];
            bindMounts.${renderNode}.isReadOnly = false;
          };
        }
      )
    );
  };

  config = lib.mkIf (enabled != { }) {
    hardware.graphics.enable = true;
    # Guests run in their own user namespace, where the host's render group does not exist.
    services.udev.extraRules = ''
      SUBSYSTEM=="drm", KERNEL=="renderD*", MODE="0666"
    '';
  };
}
