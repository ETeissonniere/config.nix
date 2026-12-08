{
  inputs,
  lib,
  pkgs,
  ...
}:
{
  imports = [
    inputs.lanzaboote.nixosModules.lanzaboote
    inputs.preservation.nixosModules.preservation
  ];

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
  preservation.preserveAt."/persist".directories = [ "/var/lib/sbctl" ];
  security.tpm2.enable = true;
  environment.systemPackages = [ pkgs.sbctl ];
}
