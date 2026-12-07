{ lib, ... }:
let
  people = import ../../people.nix;
in
{
  storage.datasets."fast/files" = { };
  sso.protected."files.teiss.org" = "B&E";

  containers.files = {
    network.hostnames."files.teiss.org" = 8080;
    persistence.directory = "/fast/files";
    dataMounts = lib.mapAttrs' (
      name: _: lib.nameValuePair "/srv/files/${name}" { hostPath = "/tank/personal/${name}"; }
    ) people;
  };
}
