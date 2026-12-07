{ inputs, lib, ... }:
let
  secrets = import ../../secrets.nix { inherit inputs lib; };
in
{
  storage.datasets."fast/git".snapshots = "hourly";
  services.usb-backup.datasets = [ "fast/git" ];

  containers.git = {
    network.hostnames."git.teiss.org" = 3000;
    persistence.directory = "/fast/git";
    secrets = secrets.forContainer {
      github-token = "github-token";
      forgejo-token = "forgejo-mirror-token";
      "forgejo-sso.env" = "forgejo-sso-environment";
    };
  };
}
