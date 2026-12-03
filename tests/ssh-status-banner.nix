{ pkgs, ... }:
pkgs.testers.runNixOSTest {
  name = "ssh-status-banner";

  nodes.machine =
    { pkgs, ... }:
    {
      imports = [ ../modules/nixos/profiles/server/status-banner.nix ];

      programs.fish.enable = true;
      services.openssh.enable = true;

      environment.systemPackages = [ pkgs.expect ];

      users.users.tester = {
        isNormalUser = true;
        shell = pkgs.fish;
      };

      systemd.services."container@demo" = {
        description = "Mock container demo";
        wantedBy = [ "multi-user.target" ];
        serviceConfig.ExecStart = "${pkgs.coreutils}/bin/sleep infinity";
      };

      systemd.services.restic-backups-ok = {
        description = "Mock healthy backup";
        serviceConfig = {
          Type = "oneshot";
          ExecStart = "${pkgs.coreutils}/bin/true";
        };
      };
      systemd.timers.restic-backups-ok = {
        wantedBy = [ "timers.target" ];
        timerConfig.OnCalendar = "daily";
      };

      systemd.services.restic-backups-broken = {
        description = "Mock failing backup";
        serviceConfig = {
          Type = "oneshot";
          ExecStart = "${pkgs.coreutils}/bin/false";
        };
      };
      systemd.timers.restic-backups-broken = {
        wantedBy = [ "timers.target" ];
        timerConfig.OnCalendar = "daily";
      };

      systemd.services.restic-backups-idle = {
        description = "Mock unrun backup";
        serviceConfig = {
          Type = "oneshot";
          ExecStart = "${pkgs.coreutils}/bin/true";
        };
      };
      systemd.timers.restic-backups-idle = {
        wantedBy = [ "timers.target" ];
        timerConfig.OnCalendar = "daily";
      };
    };

  testScript = ''
    import re

    def strip_ansi(text):
        return re.sub(r"\x1b\[[0-9;?]*[A-Za-z]", "", text)

    def ssh_login():
        raw = machine.succeed(
            """expect -c '
              set timeout 15
              spawn ssh -tt -o StrictHostKeyChecking=no -i /tmp/test_key tester@localhost
              expect {
                -re "tester@machine" { send "exit\\r" }
                timeout { exit 1 }
              }
              expect eof
            '"""
        )
        return strip_ansi(raw)

    machine.start()
    machine.wait_for_unit("sshd.service")
    machine.wait_for_unit("container@demo.service")

    machine.succeed(
        'ssh-keygen -q -t ed25519 -N "" -f /tmp/test_key && '
        "install -d -m 0700 -o tester -g users /home/tester/.ssh && "
        "install -m 0600 -o tester -g users /tmp/test_key.pub /home/tester/.ssh/authorized_keys && "
        "mkdir -p /persist && mount -t tmpfs none /persist"
    )

    with subtest("non-interactive SSH does not print the banner"):
        out = machine.succeed(
            "ssh -o StrictHostKeyChecking=no -i /tmp/test_key tester@localhost 'echo clean-output'"
        )
        assert out.strip() == "clean-output", f"Unexpected non-interactive output: {out!r}"

    with subtest("interactive SSH prints healthy status before backups run"):
        out = ssh_login()
        assert "machine" in out and "up " in out and "load " in out, out
        assert "all healthy" in out, out
        assert "demo" in out and "running" in out, out
        assert "/persist" in out, out
        assert "/data" not in out, out
        assert re.search(r"ok\s+never run", out), out
        assert re.search(r"idle\s+never run", out), out

    with subtest("banner reflects mounted /data, backup results, and failed units"):
        machine.succeed("mkdir -p /data && mount -t tmpfs none /data")
        machine.succeed("systemctl start restic-backups-ok.service")
        machine.fail("systemctl start restic-backups-broken.service")

        out = ssh_login()
        assert "1 failed unit" in out and "restic-backups-broken.service" in out, out
        assert "demo" in out and "running" in out, out
        assert "/persist" in out and "/data" in out, out
        assert re.search(r"ok\s+ok · <1m ago", out), out
        assert re.search(r"broken\s+failed \(exit-code\) · <1m ago", out), out
        assert re.search(r"idle\s+never run", out), out
  '';
}
