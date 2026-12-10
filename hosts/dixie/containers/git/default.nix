{ inputs, lib, ... }:
let
  secrets = import ../../secrets.nix { inherit inputs lib; };
in
{
  storage.datasets."fast/git" = {
    snapshots = "hourly";
    backup = true;
  };

  containers.git = {
    network.hostnames."git.teiss.org" = 3000;
    stateDirectory = "/fast/git";
    volumes."/var/lib/forgejo" = { };
    secrets = secrets.forContainer {
      github-token = "github-token";
      forgejo-token = "forgejo-mirror-token";
      "forgejo-sso.env" = "forgejo-sso-environment";
    };
  };
}
