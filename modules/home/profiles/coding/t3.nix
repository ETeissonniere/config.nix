{
  config,
  lib,
  pkgs,
  ...
}:
{
  home.activation.t3Settings = lib.hm.dag.entryAfter [ "writeBoundary" ] (
    import ../../../../lib/merge-json.nix { inherit lib pkgs; }
      "${config.home.homeDirectory}/.t3/userdata/settings.json"
      {
        defaultThreadEnvMode = "worktree";
        storageCleanup = {
          worktreeSettledAfterDays = 3;
          worktreeAfterDays = 7;
          worktreeOnMerge = true;
          worktreeOnDelete = true;
        };
      }
  );
}
