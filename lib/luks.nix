# A LUKS container the TPM unlocks at boot, for disko.
{
  hostName,
  name,
  content,
}:
let
  inherit (import ./crypto.nix) disk;
in
{
  type = "luks";
  inherit name content;
  # Supplied only at install time; delete afterward. Never put it in the Nix store.
  passwordFile = "/tmp/${hostName}-disk-password";
  extraFormatArgs = disk.luksFormatArgs;
  settings = {
    crypttabExtraOpts = [ "tpm2-device=auto" ];
    # Allow fstrim to do its job.
    allowDiscards = true;
  };
}
