{ pkgs, ... }:
pkgs.testers.runNixOSTest {
  name = "container-in-place-updates";

  nodes.machine =
    { config, lib, ... }:
    {
      imports = [ ../modules/nixos/container-host ];
      _module.args.inputs = { };
      containerHost.network.enable = false;
      # Guests inherit this from the host.
      services.journald.settings.Journal.SystemMaxUse = "64M";
      # privateUsers=pick idmaps /nix/store, which works on the read-only store image
      # but not on the default virtiofs or writable overlay store. Nix cannot register
      # paths in a read-only store, and nothing here needs it.
      virtualisation.useNixStoreImage = true;
      nix.enable = false;

      # Stands in for an agenix secret: a host file whose source changes with its contents.
      environment.etc."container-secrets/token" = {
        text = lib.mkDefault "secret-v1";
        mode = "0400";
      };
      systemd.tmpfiles.rules = [ "d /srv/shell 0755 root root -" ];

      containers.probe = {
        secrets = [
          {
            path = "/etc/container-secrets/token";
            file = config.environment.etc."container-secrets/token".source;
          }
        ];
        config =
          { pkgs, ... }:
          {
            # The host runs no Nix daemon to share; see above.
            nix.enable = false;
            environment.etc.probe-version.text = lib.mkDefault "guest-v1";
            # Long-running work that a guest-only change must not interrupt.
            systemd.services.bystander = {
              wantedBy = [ "multi-user.target" ];
              serviceConfig.ExecStart = "${pkgs.coreutils}/bin/sleep infinity";
            };
          };
      };

      specialisation = {
        guest-change.configuration.containers.probe.config.environment.etc.probe-version.text = "guest-v2";
        shell-change.configuration.containers.probe.bindMounts."/srv/shell".hostPath = "/srv/shell";
        secret-change.configuration.environment.etc."container-secrets/token".text = "secret-v2";
      };
    };

  testScript =
    { nodes, ... }:
    let
      system = nodes.machine.system.build.toplevel;
    in
    ''
      def switch(target):
          machine.succeed(f"{target}/bin/switch-to-configuration test")

      def in_guest(command):
          return machine.succeed(f"nixos-container run probe -- {command}").strip()

      def container_invocation():
          return machine.succeed("systemctl show -P InvocationID container@probe").strip()

      def wait_for_guest():
          machine.wait_for_unit("container@probe.service")
          machine.wait_until_succeeds("nixos-container run probe -- systemctl is-active bystander")

      base = "${system}"
      machine.start()
      wait_for_guest()

      with subtest("guest-only change is applied without restarting the container"):
          invocation = container_invocation()
          bystander = in_guest("systemctl show -P MainPID bystander")
          switch(f"{base}/specialisation/guest-change")
          assert container_invocation() == invocation, "container restarted"
          assert in_guest("systemctl show -P MainPID bystander") == bystander, "bystander restarted"
          assert in_guest("cat /etc/probe-version") == "guest-v2"
          switch(base)
          assert container_invocation() == invocation, "container restarted"
          assert in_guest("cat /etc/probe-version") == "guest-v1"

      with subtest("host-side change restarts the container so it takes effect"):
          invocation = container_invocation()
          switch(f"{base}/specialisation/shell-change")
          wait_for_guest()
          assert container_invocation() != invocation, "container kept running"
          in_guest("test -d /srv/shell")
          switch(base)
          wait_for_guest()

      with subtest("changed secret restarts the container with the new value"):
          invocation = container_invocation()
          assert in_guest("cat /run/secrets/token") == "secret-v1"
          switch(f"{base}/specialisation/secret-change")
          wait_for_guest()
          assert container_invocation() != invocation, "container kept running"
          assert in_guest("cat /run/secrets/token") == "secret-v2"
    '';
}
