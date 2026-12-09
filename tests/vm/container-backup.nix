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
        (pkgs.writeShellScript "prepare" config.systemd.services.restic-backups-probe.preStart)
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
    restic = "RESTIC_PASSWORD=probe restic -r ${repository}"

    machine.wait_for_unit("multi-user.target")
    machine.succeed(
        f"mkdir -p {state}/home/kept/nested {state}/home/other {state}/srv",
        f"touch {state}/home/kept/note {state}/home/kept/token {state}/home/kept/nested/secret-by-name",
        f"touch {state}/home/other/file {state}/srv/file",
        f"sqlite3 {state}/home/kept/live.sqlite 'pragma journal_mode=wal; create table t(v); insert into t values (42);'",
    )
    # A writer holds the database open, as a running service would.
    machine.succeed(
        f"systemd-run --unit=writer sqlite3 {state}/home/kept/live.sqlite"
        " 'begin; insert into t values (7);' '.shell sleep infinity'"
    )

    machine.succeed("systemctl start restic-backups-probe.service")

    def backed_up(path):
        return machine.succeed(f"{restic} ls latest | grep -cxF {path} || true").strip() == "1"

    with subtest("a directory with subpaths is backed up only through them"):
        assert backed_up(f"{state}/home/kept/note")
        assert not backed_up(f"{state}/home/other/file")

    with subtest("a directory without subpaths is backed up whole"):
        assert backed_up(f"{state}/srv/file")

    with subtest("excluded files stay out, by path or by name"):
        assert not backed_up(f"{state}/home/kept/token")
        assert not backed_up(f"{state}/home/kept/nested/secret-by-name")

    with subtest("an open database is backed up as a consistent snapshot, not as its live files"):
        assert not backed_up(f"{state}/home/kept/live.sqlite")
        assert not backed_up(f"{state}/home/kept/live.sqlite-wal")
        snapshot = "/run/restic-backups-probe/sqlite/home/kept/live.sqlite"
        assert backed_up(snapshot)
        machine.succeed(f"{restic} restore latest --target /restored --include {snapshot}")
        assert machine.succeed(f"sqlite3 /restored{snapshot} 'select v from t'").strip() == "42"
  '';
}
