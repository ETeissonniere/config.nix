{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  # Unix account, its fixed ID, and the age secret holding its SMB password.
  people = {
    eliott = {
      uid = 2001;
      label = "Eliott";
      passwordSecret = "personal-nas-password";
    };
    blaire = {
      uid = 2002;
      label = "Blaire";
      passwordSecret = "blaire-nas-password";
    };
  };
  # A host can only declare secrets once it has an age recipient.
  enrolled = builtins.pathExists ../../secrets/recipients/dixie.pub;
  withPassword = lib.filterAttrs (_: person: config.age.secrets ? ${person.passwordSecret}) people;
in
{
  age.secrets.personal-nas-password = lib.mkIf enrolled {
    rekeyFile = inputs.self.lib.secrets.shared.personal-nas-password;
  };

  users.groups.family.gid = 2000;
  users.users = lib.mapAttrs (_: person: {
    inherit (person) uid;
    isSystemUser = true;
    group = "family";
  }) people;

  storage.datasets = lib.concatMapAttrs (name: _: {
    "tank/personal/${name}".snapshots = "daily";
    # Time Machine keeps its own history.
    "tank/timemachine/${name}" = { };
  }) people;
  services.usb-backup.datasets = map (name: "tank/personal/${name}") (lib.attrNames people);
  systemd.tmpfiles.rules = lib.concatLists (
    lib.mapAttrsToList (name: _: [
      "d /tank/personal/${name} 0700 ${name} family -"
      "d /tank/timemachine/${name} 0700 ${name} family -"
    ]) people
  );

  persistence.directories = [ "/var/lib/samba" ];
  services.samba = {
    enable = true;
    openFirewall = true;
    nmbd.enable = false;
    winbindd.enable = false;
    settings = {
      global = {
        "server min protocol" = "SMB3_11";
        "server smb encrypt" = "required";
        "map to guest" = "never";
        "vfs objects" = "catia fruit streams_xattr";
        "fruit:metadata" = "stream";
      };
      # Each person sees their own folder under the share name the Ugreen NAS used.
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
