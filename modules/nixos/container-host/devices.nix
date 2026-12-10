{ lib, ... }:
{
  options.containers = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule (
        { config, ... }:
        {
          options.devices = lib.mkOption {
            type = lib.types.listOf lib.types.path;
            default = [ ];
            example = [ "/dev/kvm" ];
            description = "Host device nodes the container may read and write.";
          };

          config = {
            allowedDevices = map (node: {
              inherit node;
              modifier = "rw";
            }) config.devices;
            bindMounts = lib.genAttrs config.devices (_: {
              isReadOnly = false;
            });
          };
        }
      )
    );
  };
}
