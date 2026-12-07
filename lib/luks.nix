# A LUKS container the TPM unlocks at boot, for disko.
{
  name,
  # Supplied only at install time; delete afterward. Never put it in the Nix store.
  passwordFile,
  content,
}:
let
  inherit (import ./crypto.nix) disk;
in
{
  type = "luks";
  inherit name passwordFile content;
  extraFormatArgs = disk.luksFormatArgs;
  settings = {
    crypttabExtraOpts = [ "tpm2-device=auto" ];
    # Allow fstrim to do its job.
    allowDiscards = true;
  };
}
