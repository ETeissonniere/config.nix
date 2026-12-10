{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  people = import ./people.nix;
  enrolled = builtins.pathExists ../../secrets/recipients/dixie.pub;
  withPassword = lib.filterAttrs (_: person: config.age.secrets ? ${person.passwordSecret}) people;
in
{
  imports = [ ./family.nix ];

  age.secrets.personal-nas-password = lib.mkIf enrolled {
    rekeyFile = inputs.self.lib.secrets.shared.personal-nas-password;
  };

  storage.datasets = lib.concatMapAttrs (name: _: {
    "tank/personal/${name}" = {
      snapshots = "daily";
      backup = true;
    };
    # Time Machine keeps its own history.
    "tank/timemachine/${name}" = { };
  }) people;
  systemd.tmpfiles.rules = lib.concatLists (
    lib.mapAttrsToList (name: _: [
      "d /tank/personal/${name} 0700 ${name} family -"
      "d /tank/timemachine/${name} 0700 ${name} family -"
    ]) people
  );

  preservation.preserveAt."/persist".directories = [ "/var/lib/samba" ];
  services.samba = {
    enable = true;
    openFirewall = true;
    nmbd.enable = false;
    winbindd.enable = false;
    settings = {
      global = {
        "server min protocol" = "SMB3_11";
        "server smb encrypt" = "required";
        "username map" = "${config.age.secretsDir}/samba-username-map";
        "vfs objects" = "catia fruit streams_xattr";
        "fruit:metadata" = "stream";
      };
      personal_folder = {
        path = "/tank/personal/%u";
        "valid users" = lib.attrNames people;
        "read only" = "no";
      };
    }
    // lib.mapAttrs' (
      name: person:
      lib.nameValuePair "${person.label}'s Time Machine" {
        path = "/tank/timemachine/${name}";
        "valid users" = [ name ];
        "read only" = "no";
        "fruit:time machine" = "yes";
      }
    ) people;
  };

  systemd.services.samba-passwords = lib.mkIf (withPassword != { }) {
    description = "Set SMB passwords from secrets";
    wantedBy = [ "multi-user.target" ];
    before = [ "samba-smbd.service" ];
    serviceConfig.Type = "oneshot";
    script = lib.concatStrings (
      lib.mapAttrsToList (name: person: ''
        password=$(< ${config.age.secrets.${person.passwordSecret}.path})
        printf '%s\n%s\n' "$password" "$password" | ${pkgs.samba}/bin/smbpasswd -s -a ${name}
      '') withPassword
    );
  };
}
