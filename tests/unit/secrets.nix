{ inputs }:
let
  lib = inputs.nixpkgs.lib;
  self = inputs.self;
  crypto = import ../../lib/crypto.nix;

  isPqRecipient =
    recipient: lib.any (prefix: lib.hasPrefix prefix recipient) crypto.age.recipientPrefixes;

  allHosts = self.nixosConfigurations // self.darwinConfigurations;

  containersWithSecrets =
    host: lib.filterAttrs (_: container: container.secrets != { }) host.config.containers;
  secretsBindSource =
    container:
    lib.head (
      lib.concatMap (
        flag:
        lib.optionals (builtins.match "--bind-ro=([^:]+):/run/secrets.*" flag != null) (
          builtins.match "--bind-ro=([^:]+):/run/secrets.*" flag
        )
      ) container.extraFlags
    );
  restartTriggers = host: name: host.config.systemd.services."container@${name}".restartTriggers;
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

  testContainersSeeOnlyTheirOwnSecrets = {
    expr = lib.mapAttrs (
      _: host:
      lib.mapAttrs (
        _: container:
        let
          source = secretsBindSource container;
          exposed = lib.filter (secret: dirOf secret.path == source) (lib.attrValues host.config.age.secrets);
        in
        {
          files = lib.sort lib.lessThan (map (secret: baseNameOf secret.path) exposed);
          symlinked = lib.any (secret: secret.symlink) exposed;
        }
      ) (containersWithSecrets host)
    ) self.nixosConfigurations;
    expected = lib.mapAttrs (
      _: host:
      lib.mapAttrs (_: container: {
        files = lib.sort lib.lessThan (lib.attrNames container.secrets);
        symlinked = false;
      }) (containersWithSecrets host)
    ) self.nixosConfigurations;
  };

  testChangedSecretRestartsOnlyItsContainer =
    let
      chiba = self.nixosConfigurations.chiba;
      changed = chiba.extendModules {
        modules = [
          { age.secrets.caddy-environment.file = lib.mkForce (builtins.toFile "changed.age" "changed"); }
        ];
      };
    in
    {
      expr = {
        coredns = restartTriggers changed "coredns" == restartTriggers chiba "coredns";
        pocket-id = restartTriggers changed "pocket-id" == restartTriggers chiba "pocket-id";
      };
      expected = {
        coredns = false;
        pocket-id = true;
      };
    };
}
