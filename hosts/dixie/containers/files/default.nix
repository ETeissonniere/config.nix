{ inputs, lib, ... }:
let
  people = import ../../people.nix;
  secrets = import ../../secrets.nix { inherit inputs lib; };
in
{
  storage.datasets."fast/files" = { };

  containers.files = {
    network.hostnames."files.teiss.org" = 8080;
    stateDirectory = "/fast/files";
    secrets = secrets.forContainer { "files.env" = "files-environment"; };
    volumes = {
      "/var/lib/files" = { };
    }
    // lib.mapAttrs' (name: _: lib.nameValuePair "/srv/files/${name}" "/tank/personal/${name}") people;
  };
}
