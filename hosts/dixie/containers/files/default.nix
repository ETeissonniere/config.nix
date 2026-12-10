{ lib, ... }:
let
  people = import ../../people.nix;
in
{
  storage.datasets."fast/files" = { };
  sso.protected."files.teiss.org" = "B&E";

  containers.files = {
    network.hostnames."files.teiss.org" = 8080;
    stateDirectory = "/fast/files";
    volumes = {
      "/var/lib/files" = { };
    }
    // lib.mapAttrs' (name: _: lib.nameValuePair "/srv/files/${name}" "/tank/personal/${name}") people;
  };
}
