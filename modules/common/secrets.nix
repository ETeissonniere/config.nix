{
  config,
  inputs,
  hostName,
  lib,
  options,
  pkgs,
  ...
}:
let
  crypto = import ../../lib/crypto.nix;
  isDarwin = options ? environment.darwinConfig;
  readRecipient =
    name:
    let
      recipient = lib.removeSuffix "\n" (builtins.readFile (../../secrets/recipients + "/${name}.pub"));
    in
    assert lib.assertMsg (lib.any (
      prefix: lib.hasPrefix prefix recipient
    ) crypto.age.recipientPrefixes) "The ${name} age recipient must be post-quantum.";
    recipient;
in
{
  config = {
    age = {
      secrets = lib.mapAttrs (_: file: { rekeyFile = file; }) (
        inputs.self.lib.secrets.${hostName} or { }
      );
      rekey = {
        # A first activation without secrets does not need a registered recipient.
        hostPubkey = lib.mkIf (config.age.secrets != { }) (readRecipient hostName);
        # Every Mac workstation can edit and rekey secrets, though the recovery key is kept offline.
        extraEncryptionPubkeys = map readRecipient (
          builtins.attrNames inputs.self.lib.keys.macs ++ [ "recovery" ]
        );
        storageMode = "local";
        localStorageDir = inputs.self.outPath + "/secrets/rekeyed/${hostName}";
      };
    }
    // (
      if isDarwin then
        # Macs decrypt their host ciphertext as the user, with a Secure Enclave key.
        { enable = false; }
      else
        { identityPaths = [ "/persist/agenix/${hostName}.key" ]; }
    );
  }
  // lib.optionalAttrs (!isDarwin) {
    environment.systemPackages = lib.mkBefore [ pkgs.age ];
    systemd.tmpfiles.rules = lib.mkBefore [ "d /persist/agenix 0700 root root -" ];
  };
}
