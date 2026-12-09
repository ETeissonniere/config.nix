{ inputs, pkgs }:
let
  # The build sandbox's working directory: the one writable path known at evaluation time.
  state = "/build/state";
  database = "${state}/home/kept/live.sqlite";
  # The job stages database copies under /run, which the sandbox does not have.
  relocate = builtins.replaceStrings [ "/run/restic-backups-probe" ] [ "/build/staged" ];
  snapshot = "/build/staged/sqlite/home/kept/live.sqlite";

  system = pkgs.nixos (
    { lib, ... }:
    {
      imports = [
        ../../modules/nixos/container-host
        inputs.agenix.nixosModules.default
      ];
      _module.args.inputs = inputs;
      containerHost.network.enable = false;
      age.secrets = lib.mkForce { };
      services.nas-backups = {
        nasCredentials = "/dev/null";
        encryptionKeyFile = "/dev/null";
      };
      containers.probe = {
        persistence = {
          directory = state;
          directories = [ "/home" ];
        };
        backup = {
          paths = [
            "/home/kept"
            "/home/absent"
          ];
          sqlite = [ "/home/kept/*.sqlite" ];
          exclude = [
            "/home/kept/token"
            "secret-by-name"
          ];
        };
      };
    }
  );
  job = system.config.services.restic.backups.probe;
in
pkgs.runCommand "container-backup"
  {
    nativeBuildInputs = [
      pkgs.restic
      pkgs.sqlite
    ];
    RESTIC_PASSWORD = "probe";
    RESTIC_REPOSITORY = "/build/repository";
    RESTIC_CACHE_DIR = "/build/cache";
    paths = pkgs.writeText "paths" (relocate (pkgs.lib.concatLines job.paths));
    exclude = pkgs.writeText "exclude" (pkgs.lib.concatLines job.exclude);
    prepare = pkgs.writeShellScript "prepare" (relocate job.backupPrepareCommand);
  }
  ''
    mkdir -p ${state}/home/kept/nested ${state}/home/other
    touch ${state}/home/kept/note ${state}/home/kept/token ${state}/home/kept/nested/secret-by-name
    touch ${state}/home/other/file
    sqlite3 ${database} 'pragma journal_mode=wal; create table t(v);'

    # A writer keeps the database open with its only row still in the write-ahead log.
    mkfifo writer
    sqlite3 ${database} < writer &
    exec 3> writer
    echo 'pragma wal_autocheckpoint=0; insert into t values (42);' >&3
    until [ -s ${database}-wal ]; do sleep 0.1; done

    $prepare
    restic init --quiet
    restic backup --quiet --exclude-file=$exclude --files-from=$paths
    restic ls latest > stored
    restic restore latest --quiet --target restored --include ${snapshot}

    expect() { grep -qxF "$1" stored || { echo "missing from the backup: $1" >&2; exit 1; }; }
    reject() { ! grep -qxF "$1" stored || { echo "should not be in the backup: $1" >&2; exit 1; }; }
    expect ${state}/home/kept/note
    expect ${snapshot}
    reject ${state}/home/other/file
    reject ${state}/home/kept/token
    reject ${state}/home/kept/nested/secret-by-name
    reject ${database}
    reject ${database}-wal
    [ "$(sqlite3 restored${snapshot} 'select v from t')" = 42 ]

    touch $out
  ''
