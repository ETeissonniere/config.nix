{ inputs }:
let
  lib = inputs.nixpkgs.lib;
  self = inputs.self;
  crypto = import ../../lib/crypto.nix;

  isPqRecipient =
    recipient: lib.any (prefix: lib.hasPrefix prefix recipient) crypto.age.recipientPrefixes;

  allHosts = self.nixosConfigurations // self.darwinConfigurations;
in
{
  testAllHostRecipientsArePostQuantum = {
    expr = lib.mapAttrs (
      _: host:
      let
        hasSecrets = host.config.age.secrets != { };
        rekey = host.config.age.rekey;
      in
      {
        hostPubkeyValid = !hasSecrets || isPqRecipient rekey.hostPubkey;
        extraPubkeysCount = builtins.length rekey.extraEncryptionPubkeys;
        allExtraPubkeysPq = lib.all isPqRecipient rekey.extraEncryptionPubkeys;
      }
    ) allHosts;
    expected = lib.mapAttrs (_: _: {
      hostPubkeyValid = true;
      # Every registered Mac workstation plus the offline recovery key.
      extraPubkeysCount = builtins.length (lib.attrNames self.lib.keys.macs) + 1;
      allExtraPubkeysPq = true;
    }) allHosts;
  };

  testNixosHostsUsePersistedAgeIdentity = {
    expr = lib.mapAttrs (hostName: host: {
      identityPaths = host.config.age.identityPaths;
      hasTmpfilesRule = builtins.elem "d /persist/agenix 0700 root root -" host.config.systemd.tmpfiles.rules;
    }) self.nixosConfigurations;
    expected = lib.mapAttrs (hostName: _: {
      identityPaths = [ "/persist/agenix/${hostName}.key" ];
      hasTmpfilesRule = true;
    }) self.nixosConfigurations;
  };
}
