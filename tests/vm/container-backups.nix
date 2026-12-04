{ ... }:
{
  nodes.machine =
    { pkgs, ... }:
    {
      imports = [ ../../modules/nixos/container-host ];
      _module.args.inputs = { };
      containerHost.network.enable = false;
      services.journald.settings.Journal.SystemMaxUse = "64M";
      # privateUsers=pick can idmap /nix/store on the read-only store image, not virtiofs or overlay.
      virtualisation.useNixStoreImage = true;
      nix.enable = false;

      environment.systemPackages = [ pkgs.sqlite ];
      environment.etc."test-restic-password" = {
        text = "test-password";
        mode = "0400";
      };
      environment.etc."test-nas-credentials" = {
        text = ''
          username=backup
          password=test-password
        '';
        mode = "0400";
      };
      systemd.tmpfiles.rules = [
        "d /persist 0755 root root -"
        "d /srv/nas 0700 backup users -"
      ];

      # The test VM replaces the module's mount table, so the share is declared again here.
      virtualisation.fileSystems."/mnt/nas-backups" = {
        device = "//127.0.0.1/backups";
        fsType = "cifs";
        options = [
          "credentials=/etc/test-nas-credentials"
          "nofail"
          "x-systemd.automount"
        ];
      };

      # Stands in for the NAS so the jobs run against a real SMB mount.
      users.users.backup.isNormalUser = true;
      services.samba = {
        enable = true;
        settings.backups = {
          path = "/srv/nas";
          "read only" = "no";
          "valid users" = "backup";
        };
      };

      services.nas-backups = {
        nasShare = "//127.0.0.1/backups";
        nasCredentials = "/etc/test-nas-credentials";
        encryptionKeyFile = "/etc/test-restic-password";
        jobs.cold.backupPrepareCommand = "test ! -e /persist/backup-staging/cold/persist/cold/var/lib/db/cache";
      };

      containers.live = {
        persistence = {
          directory = "/persist/live";
          directories = [
            "/var/lib/app"
            "/var/log"
          ];
        };
        backup = {
          enable = true;
          sqlite = [ "/var/lib/app/*.sqlite" ];
          exclude = [
            "/var/lib/app/cache"
            "/var/lib/app/*.key"
          ];
        };
        config = {
          nix.enable = false;
          environment.systemPackages = [ pkgs.sqlite ];
          systemd.services.writer = {
            path = [ pkgs.sqlite ];
            script = ''
              while true; do
                echo "INSERT INTO chats SELECT hex(randomblob(1024));"
                sleep 0.05
              done | sqlite3 -bail /var/lib/app/state.sqlite
            '';
          };
          systemd.services.bystander = {
            wantedBy = [ "multi-user.target" ];
            serviceConfig.ExecStart = "${pkgs.coreutils}/bin/sleep infinity";
          };
        };
      };

      containers.cold = {
        persistence = {
          directory = "/persist/cold";
          directories = [
            "/var/lib/db"
            "/var/lib/skip-dir"
          ];
        };
        backup = {
          enable = true;
          stopWhileCopying = true;
          exclude = [
            "/var/lib/skip-dir"
            "/var/lib/db/cache"
          ];
        };
        config = {
          nix.enable = false;
          systemd.services.bystander = {
            wantedBy = [ "multi-user.target" ];
            serviceConfig.ExecStart = "${pkgs.coreutils}/bin/sleep infinity";
          };
        };
      };
    };

  testScript = ''
    def in_guest(name, command):
        return machine.succeed(f"nixos-container run {name} -- {command}").strip()

    def container_invocation(name):
        return machine.succeed(f"systemctl show -P InvocationID container@{name}").strip()

    def wait_for_guest(name):
        machine.wait_for_unit(f"container@{name}.service")
        machine.wait_until_succeeds(f"nixos-container run {name} -- systemctl is-active bystander")

    def snapshot_files(tag):
        out = machine.succeed(
            f"restic-{tag} ls --no-lock latest --tag {tag}"
        )
        return set(out.splitlines())

    machine.start()
    wait_for_guest("live")
    wait_for_guest("cold")
    machine.wait_for_unit("samba-smbd.service")
    machine.succeed("printf 'test-password\\ntest-password\\n' | smbpasswd -s -a backup")

    in_guest(
        "live",
        "sh -c 'mkdir -p /var/lib/app/cache && "
        "echo keep > /var/lib/app/data.txt && "
        "echo drop > /var/lib/app/cache/drop.txt && "
        "echo secret > /var/lib/app/session.key && "
        "echo log > /var/log/app.log && "
        "echo tmp > /tmp/scratch.txt && "
        "echo vartmp > /var/tmp/scratch2.txt'",
    )
    in_guest(
        "cold",
        "sh -c 'mkdir -p /var/lib/db/cache && "
        "echo db > /var/lib/db/state.db && "
        "echo drop > /var/lib/db/cache/drop.txt && "
        "echo skip > /var/lib/skip-dir/ignored.txt'",
    )

    in_guest("live", """sqlite3 /var/lib/app/state.sqlite "PRAGMA journal_mode=WAL; CREATE TABLE chats(message); INSERT INTO chats VALUES ('saved chat');" """)
    in_guest("live", "systemctl start writer")
    in_guest("live", "systemctl is-active writer")
    machine.wait_until_succeeds("test -s /persist/live/var/lib/app/state.sqlite-wal", timeout=30)

    with subtest("live container backs up persisted state without stopping"):
        invocation = container_invocation("live")
        bystander = in_guest("live", "systemctl show -P MainPID bystander")
        machine.succeed("systemctl start restic-backups-live.service")
        assert container_invocation("live") == invocation, "live container restarted"
        assert in_guest("live", "systemctl show -P MainPID bystander") == bystander, "bystander restarted"

        files = snapshot_files("live")
        assert not any(path.startswith("/persist/live/var/lib/app/state.sqlite") for path in files), files
        machine.succeed("restic-live restore latest --tag live --target /tmp/restore")
        machine.succeed("test \"$(cat /tmp/restore/persist/live/var/lib/app/data.txt)\" = keep")
        db = "/tmp/restore/run/restic-backups-live/sqlite/var/lib/app/state.sqlite"
        assert machine.succeed(f"sqlite3 {db} 'PRAGMA integrity_check'").strip() == "ok"
        assert machine.succeed(f"sqlite3 {db} 'SELECT message FROM chats ORDER BY rowid LIMIT 1'").strip() == "saved chat"
        assert int(machine.succeed(f"sqlite3 {db} 'SELECT count(*) FROM chats'")) > 1
        in_guest("live", "systemctl is-active writer")
        machine.fail("test -e /run/restic-backups-live/sqlite")
        assert "/persist/live/var/lib/app/data.txt" in files, f"missing persisted data: {files}"
        assert "/persist/live/var/lib/nixos" in files, f"missing /var/lib/nixos: {files}"
        assert "/persist/live/var/lib/app/cache/drop.txt" not in files, "excluded dir backed up"
        assert "/persist/live/var/lib/app/session.key" not in files, "excluded glob backed up"
        assert "/persist/live/var/log/app.log" not in files, "transient /var/log backed up"
        assert "/persist/live/tmp/scratch.txt" not in files, "transient /tmp backed up"
        assert "/persist/live/var/tmp/scratch2.txt" not in files, "transient /var/tmp backed up"

    with subtest("stopWhileCopying container stops, copies, restarts, and applies excludes"):
        invocation = container_invocation("cold")
        machine.succeed("systemctl start restic-backups-cold.service")
        wait_for_guest("cold")
        assert container_invocation("cold") != invocation, "cold container did not stop"
        machine.fail("test -e /persist/backup-staging/cold")

        files = snapshot_files("cold")
        assert (
            "/persist/backup-staging/cold/persist/cold/var/lib/db/state.db" in files
        ), f"missing persisted db: {files}"
        assert (
            "/persist/backup-staging/cold/persist/cold/var/lib/nixos" in files
        ), f"missing /var/lib/nixos: {files}"
        assert (
            "/persist/backup-staging/cold/persist/cold/var/lib/db/cache/drop.txt" not in files
        ), "excluded subdir backed up"
        assert (
            "/persist/backup-staging/cold/persist/cold/var/lib/skip-dir/ignored.txt" not in files
        ), "excluded persisted dir backed up"
  '';
}
