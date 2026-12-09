{ inputs }:
let
  lib = inputs.nixpkgs.lib;
  hosts = inputs.self.nixosConfigurations;
  slopcannon = hosts.straylight.config.services.restic.backups.slopcannon;
  withProbe = hosts.straylight.extendModules {
    modules = [
      {
        containers.probe = {
          config.persistence.directories = [ "/declared-in-guest" ];
          persistence = {
            directory = "/data/probe";
            directories = [
              "/narrowed"
              "/whole"
              "/var/log"
            ];
          };
          backup = {
            enable = true;
            subpaths = [
              "/narrowed/kept"
              "/narrowed/also-kept"
            ];
          };
        };
      }
    ];
  };
in
{
  testSubpathsNarrowOnlyThePersistedDirectoryThatContainsThem = {
    expr = withProbe.config.services.restic.backups.probe.paths;
    expected = [
      "/data/probe/var/lib/nixos"
      "/data/probe/declared-in-guest"
      "/data/probe/narrowed/kept"
      "/data/probe/narrowed/also-kept"
      "/data/probe/whole"
    ];
  };

  testAFolderDeclaredInsideAGuestIsMountedFromItsBackingDirectory = {
    expr = lib.elem "--bind=/data/probe/declared-in-guest:/declared-in-guest:idmap" withProbe.config.containers.probe.extraFlags;
    expected = true;
  };

  testBackupsOfOneHostShareARepositoryButPruneOnlyTheirOwnSnapshots = {
    expr = {
      inherit (slopcannon) repository extraBackupArgs;
      prunesOwnTag = lib.elem "--tag slopcannon" slopcannon.pruneOpts;
    };
    expected = {
      repository = "/mnt/nas-backups/straylight/restic";
      extraBackupArgs = [
        "--retry-lock 30m"
        "--tag slopcannon"
      ];
      prunesOwnTag = true;
    };
  };
}
