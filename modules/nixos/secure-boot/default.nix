{
  inputs,
  lib,
  options,
  pkgs,
  ...
}:
{
  imports = [ inputs.lanzaboote.nixosModules.lanzaboote ];

  config = {
    boot = {
      loader = {
        systemd-boot.enable = lib.mkForce false;
        efi.canTouchEfiVariables = true;
      };
      lanzaboote = {
        enable = true;
        pkiBundle = "/var/lib/sbctl";
        configurationLimit = 5;
      };
    };
    security.tpm2.enable = true;
    environment.systemPackages = [ pkgs.sbctl ];
  }
  // lib.optionalAttrs (options ? preservation) {
    preservation.preserveAt."/persist".directories = [ "/var/lib/sbctl" ];
  };
}
