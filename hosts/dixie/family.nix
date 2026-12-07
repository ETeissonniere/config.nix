# The same accounts on the host and in the files guest, so both see one owner per folder.
{ lib, ... }:
{
  users.groups.family.gid = 2000;
  users.users = lib.mapAttrs (_: person: {
    inherit (person) uid;
    isSystemUser = true;
    group = "family";
  }) (import ./people.nix);
}
