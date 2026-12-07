# One file browser per person, each running as that person and seeing only
# their folder. The host's Caddy has already signed the visitor in; the Caddy
# here sends them to their own browser by username.
{ lib, pkgs, ... }:
let
  people = import ../../people.nix;
  port = person: 6000 + person.uid;
in
{
  users.groups.family.gid = 2000;
  users.users = lib.mapAttrs (_: person: {
    inherit (person) uid;
    isSystemUser = true;
    group = "family";
  }) people;

  persistence.directories = [ "/var/lib/files" ];

  systemd.services = lib.mapAttrs' (
    name: person:
    lib.nameValuePair "files-${name}" {
      description = "${person.label}'s files";
      wantedBy = [ "multi-user.target" ];
      serviceConfig = {
        User = name;
        StateDirectory = "files/${name}";
        ExecStart = lib.concatStringsSep " " [
          (lib.getExe pkgs.filebrowser)
          "--noauth"
          "--address 127.0.0.1"
          "--port ${toString (port person)}"
          "--root /srv/files/${name}"
          "--database /var/lib/files/${name}/filebrowser.db"
        ];
      };
    }
  ) people;

  services.caddy = {
    enable = true;
    virtualHosts."http://:8080".extraConfig = ''
      ${lib.concatStrings (
        lib.mapAttrsToList (name: person: ''
          @${name} header X-Auth-Request-Preferred-Username ${name}
          handle @${name} {
            reverse_proxy 127.0.0.1:${toString (port person)}
          }
        '') people
      )}
      handle {
        respond "No folder for this account." 403
      }
    '';
  };
}
