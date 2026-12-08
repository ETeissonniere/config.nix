{ lib, pkgs, ... }:
{
  imports = [ ../media-group.nix ];

  systemd.services.dir2opds = {
    description = "Serve the book library as an OPDS catalog";
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      ExecStart = "${lib.getExe pkgs.dir2opds} -dir /books -port 8080 -search -enable-html";
      DynamicUser = true;
      SupplementaryGroups = [ "media" ];
    };
  };
}
