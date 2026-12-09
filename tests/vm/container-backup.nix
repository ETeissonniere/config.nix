{ inputs, pkgs, ... }:
let
  state = "/var/lib/probe-state";
  repository = "/var/lib/probe-repository";
in
{
  nodes.machine =
    { config, lib, ... }:
    {
      imports = [
        ../../modules/nixos/container-host
        inputs.agenix.nixosModules.default
      ];
      _module.args.inputs = inputs;
      containerHost.network.enable = false;
      services.journald.settings.Journal.SystemMaxUse = "64M";
      environment.systemPackages = [
        pkgs.restic
        pkgs.sqlite
      ];

      age.secrets = lib.mkForce { };
      environment.etc.restic-password.text = "probe";
      fileSystems."/mnt/nas-backups" = lib.mkForce {
        device = "none";
        fsType = "tmpfs";
      };
      services.nas-backups = {
        nasCredentials = "/dev/null";
        encryptionKeyFile = "/etc/restic-password";
        jobs.probe.repository = repository;
      };
      # The share is not a NAS here, so only the check that it is mounted over SMB is left out.
      systemd.services.restic-backups-probe.serviceConfig.ExecStartPre = lib.mkForce [
        (pkgs.writeShellScript "prepare" "set -e\n${config.systemd.services.restic-backups-probe.preStart}")
      ];

      containers.probe = {
        autoStart = false;
        persistence = {
          directory = state;
          directories = [
            "/home"
            "/srv"
          ];
        };
        backup = {
          enable = true;
          subpaths = [
            "/home/kept"
            "/home/absent"
          ];
          sqlite = [ "/home/kept/*.sqlite" ];
          exclude = [
            "/home/kept/token"
            "secret-by-name"
          ];
        };
        config.nix.enable = false;
      };
    };

  testScript = ''
    state = "${state}"
    database = f"{state}/home/kept/live.sqlite"
    snapshot = "/run/restic-backups-probe/sqlite/home/kept/live.sqlite"
    restic = "RESTIC_PASSWORD=probe restic -r ${repository}"

    machine.wait_for_unit("multi-user.target")
    machine.succeed(
        f"mkdir -p {state}/home/kept/nested {state}/home/other {state}/srv",
        f"touch {state}/home/kept/note {state}/home/kept/token {state}/home/kept/nested/secret-by-name",
        f"touch {state}/home/other/file {state}/srv/file",
        f"sqlite3 {database} 'pragma journal_mode=wal; create table t(v);'",
        # A writer keeps the database open with its only row still in the write-ahead log.
        f"systemd-run sqlite3 {database} 'pragma wal_autocheckpoint=0; insert into t values (42);' '.shell sleep infinity'",
    )
    machine.wait_until_succeeds(f"test -s {database}-wal")

    machine.succeed("systemctl start restic-backups-probe.service")
    stored = set(machine.succeed(f"{restic} ls latest").splitlines())
    expected = {f"{state}/home/kept/note", f"{state}/srv/file", snapshot}
    unwanted = {
        f"{state}/home/other/file",
        f"{state}/home/kept/token",
        f"{state}/home/kept/nested/secret-by-name",
        database,
        f"{database}-wal",
    }
    assert expected <= stored, f"missing from the backup: {expected - stored}"
    assert not unwanted & stored, f"should not be in the backup: {unwanted & stored}"

    machine.succeed(f"{restic} restore latest --target /restored --include {snapshot}")
    assert machine.succeed(f"sqlite3 /restored{snapshot} 'select v from t'").strip() == "42"
  '';
}
