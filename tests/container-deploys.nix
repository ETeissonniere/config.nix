{ pkgs, inputs }:
pkgs.testers.runNixOSTest {
  name = "container-deploys";

  nodes.machine =
    {
      config,
      extendModules,
      lib,
      pkgs,
      ...
    }:
    let
      guestVariant =
        module:
        (extendModules { modules = [ { containers.probe.config = module; } ]; })
        .config.containers.probe.activatable;
    in
    {
      imports = [
        ../modules/common/me.nix
        ../modules/nixos/container-host
        { options.deployables = lib.mkOption { type = lib.types.attrsOf lib.types.package; }; }
      ];
      _module.args.inputs = inputs;
      # The VM boots its kernel directly; host deploys must not install a bootloader.
      boot.loader.grub.enable = false;
      containerHost.network.enable = false;
      # Guests inherit this from the host.
      services.journald.settings.Journal.SystemMaxUse = "64M";
      virtualisation.memorySize = 2048;

      # Stands in for an agenix secret.
      environment.etc."container-secrets/token" = {
        text = "secret";
        mode = "0400";
      };

      containers.probe = {
        separateDeploy = true;
        # Deploys register profiles, which needs the writable overlay store, and
        # privateUsers=pick cannot idmap /nix/store on an overlay. The
        # container-in-place-updates test covers the idmapped binds.
        privateUsers = "no";
        persistence = {
          directory = "/persist/probe";
          directories = [ "/var/lib/probe" ];
        };
        secrets = [
          {
            path = "/etc/container-secrets/token";
            file = config.environment.etc."container-secrets/token".source;
          }
        ];
        config =
          { pkgs, ... }:
          {
            environment.etc.probe-version.text = lib.mkDefault "guest-v1";
            # Long-running work that a guest deploy must not interrupt.
            systemd.services.bystander = {
              wantedBy = [ "multi-user.target" ];
              serviceConfig.ExecStart = "${pkgs.coreutils}/bin/sleep infinity";
            };
          };
      };

      specialisation = {
        # The guest as it was declared before it had its own profile, still
        # carrying the machine-id-commit unit that fails on the persisted ID.
        before-migration.configuration.containers.probe = {
          separateDeploy = lib.mkForce false;
          config.systemd.suppressedSystemUnits = lib.mkForce [ ];
        };
        # The same guest, run inline as a host still on the old form would.
        inline.configuration.containers.probe.separateDeploy = lib.mkForce false;
        shell-change.configuration.containers.probe.bindMounts."/srv/shell".hostPath = "/srv";
      };

      # Systems deployed by the test script; nothing here roots them.
      virtualisation.additionalPaths = lib.attrValues config.deployables;
      deployables = {
        guest-v2 = guestVariant { environment.etc.probe-version.text = "guest-v2"; };
        guest-v3 = guestVariant { environment.etc.probe-version.text = "guest-v3"; };
        guest-broken = guestVariant (
          { pkgs, ... }:
          {
            environment.etc.probe-version.text = "guest-broken";
            systemd.services.broken = {
              wantedBy = [ "multi-user.target" ];
              serviceConfig = {
                Type = "oneshot";
                ExecStart = "${pkgs.coreutils}/bin/false";
              };
            };
          }
        );
        # A later host revision whose built-in guest system also changed.
        host-v2 = inputs.deploy-rs.lib.${pkgs.stdenv.hostPlatform.system}.activate.nixos (extendModules {
          modules = [
            {
              environment.etc.host-version.text = "host-v2";
              containers.probe.config.environment.etc.probe-version.text = "guest-from-host-v2";
            }
          ];
        });
      };
    };

  testScript =
    { nodes, ... }:
    let
      host = nodes.machine;
    in
    ''
      import shlex

      base = "${host.system.build.toplevel}"
      guest_v1 = "${host.containers.probe.activatable}"
      guest_v2 = "${host.deployables.guest-v2}"
      guest_v3 = "${host.deployables.guest-v3}"
      guest_broken = "${host.deployables.guest-broken}"
      host_v2 = "${host.deployables.host-v2}"
      guest_profile = "/nix/var/nix/profiles/per-container/probe/system"


      def activation(closure, profile):
          """The activation deploy-rs runs on the target."""
          return (
              # The system PATH a login shell has, where activate-rs finds nix-env.
              f"PATH=/run/current-system/sw/bin:$PATH {closure}/activate-rs activate '{closure}' --profile-path '{profile}'"
              " --temp-path '/tmp' --confirm-timeout 15 --auto-rollback"
          )


      def failing_activation(closure):
          """Activates a guest without waiting for confirmation, which must fail; returns its log."""
          status, output = machine.execute(f"{activation(closure, guest_profile)} 2>&1")
          assert status != 0, output
          return output


      def activate(closure, profile):
          """Activates with magic rollback, as deploy-rs does by default."""
          command = activation(closure, profile) + " --magic-rollback"
          machine.succeed("rm -f /tmp/activate.status")
          # Like deploy-rs, keep activating in the background while waiting and confirming.
          background = f"{command} >/tmp/activate.log 2>&1; echo $? > /tmp/activate.status"
          machine.succeed(f"systemd-run --collect --unit=deploy-activate sh -c {shlex.quote(background)}")
          status, _ = machine.execute(
              f"{closure}/activate-rs wait '{closure}' --temp-path '/tmp' --activation-timeout 60"
          )
          assert status == 0, machine.succeed("cat /tmp/activate.log")


      def confirm(closure):
          lock_hash = closure.removeprefix("/nix/store/").split("-")[0]
          machine.succeed(f"rm /tmp/deploy-rs-canary-{lock_hash}")
          machine.wait_until_succeeds("test -s /tmp/activate.status")
          assert machine.succeed("cat /tmp/activate.status").strip() == "0", machine.succeed("cat /tmp/activate.log")


      def deploy(closure, profile):
          activate(closure, profile)
          confirm(closure)


      def switch(target):
          machine.succeed(f"{target}/bin/switch-to-configuration test")


      def in_guest(command):
          return machine.succeed(f"nixos-container run probe -- {command}").strip()


      def guest_version():
          return in_guest("cat /etc/probe-version")


      def deployed_guest():
          return machine.succeed(f"readlink -f {guest_profile}").strip()


      def container_invocation():
          return machine.succeed("systemctl show -P InvocationID container@probe").strip()


      def wait_for_guest():
          machine.wait_for_unit("container@probe.service")
          machine.wait_until_succeeds("nixos-container run probe -- systemctl is-active bystander")


      machine.start()
      wait_for_guest()

      with subtest("first boot seeds the missing guest profile with the host's built-in guest"):
          assert deployed_guest() == guest_v1
          assert guest_version() == "guest-v1"

      with subtest("deploying a guest applies it in place"):
          invocation = container_invocation()
          bystander = in_guest("systemctl show -P MainPID bystander")
          deploy(guest_v2, guest_profile)
          assert deployed_guest() == guest_v2
          assert guest_version() == "guest-v2"
          assert container_invocation() == invocation, "container restarted"
          assert in_guest("systemctl show -P MainPID bystander") == bystander, "bystander restarted"

      with subtest("garbage collection keeps the deployed guest"):
          dead = machine.succeed("nix-store --gc --print-dead 2>/dev/null")
          assert guest_v2 not in dead
          assert guest_v3 in dead, "check is vacuous: undeployed paths should be collectable"

      with subtest("a guest that fails to switch is rolled back automatically"):
          failing_activation(guest_broken)
          assert deployed_guest() == guest_v2
          assert guest_version() == "guest-v2"

      with subtest("a guest deploy fails while the host runs the guest inline"):
          switch(f"{base}/specialisation/inline")
          assert guest_version() == "guest-v1"
          assert "deploy the host first" in failing_activation(guest_v3)
          assert deployed_guest() == guest_v2
          assert guest_version() == "guest-v1"
          switch(base)
          assert guest_version() == "guest-v2"

      with subtest("a reload that leaves the guest on another system is rolled back"):
          machine.succeed(
              "mkdir -p /run/systemd/system/container@probe.service.d",
              "printf '[Service]\nExecReload=\nExecReload=/run/current-system/sw/bin/true\n'"
              " > /run/systemd/system/container@probe.service.d/no-reload.conf",
              "systemctl daemon-reload",
          )
          assert "instead of" in failing_activation(guest_v3)
          assert deployed_guest() == guest_v2
          assert guest_version() == "guest-v2"
          machine.succeed("rm -r /run/systemd/system/container@probe.service.d", "systemctl daemon-reload")

      with subtest("an unconfirmed guest deploy is rolled back"):
          activate(guest_v3, guest_profile)
          assert guest_version() == "guest-v3"
          machine.wait_until_succeeds("test -s /tmp/activate.status", timeout=60)
          assert machine.succeed("cat /tmp/activate.status").strip() != "0"
          assert deployed_guest() == guest_v2
          assert guest_version() == "guest-v2"

      with subtest("deploying the host leaves the guest system alone"):
          invocation = container_invocation()
          deploy(host_v2, "/nix/var/nix/profiles/system")
          assert machine.succeed("cat /etc/host-version").strip() == "host-v2"
          assert container_invocation() == invocation, "container restarted"
          assert deployed_guest() == guest_v2
          assert guest_version() == "guest-v2"

      with subtest("a host-side change restarts the guest on its deployed system"):
          invocation = container_invocation()
          switch(f"{base}/specialisation/shell-change")
          wait_for_guest()
          assert container_invocation() != invocation, "container kept running"
          in_guest("test -d /srv/shell")
          assert guest_version() == "guest-v2"

      with subtest("the deployed guest survives a host reboot"):
          machine.shutdown()
          machine.start()
          wait_for_guest()
          assert deployed_guest() == guest_v2
          assert guest_version() == "guest-v2"

      with subtest("switching an inline guest to its profile seeds it without a restart"):
          # Reloading into the old guest fails on that unit, so boot it instead.
          machine.execute(f"{base}/specialisation/before-migration/bin/switch-to-configuration test")
          machine.succeed("systemctl restart container@probe")
          wait_for_guest()
          assert in_guest("systemctl is-failed systemd-machine-id-commit") == "failed"
          assert guest_version() == "guest-v1"
          # Keep the directory: the running container binds it.
          machine.succeed("rm /nix/var/nix/profiles/per-container/probe/system*")
          # Deploying the guest first is refused, but deploy-rs has no older generation
          # to roll back to, so the refused one stays and the host would adopt it.
          assert "deploy the host first" in failing_activation(guest_v3)
          assert deployed_guest() == guest_v3
          assert guest_version() == "guest-v1"
          machine.succeed("rm /nix/var/nix/profiles/per-container/probe/system*")
          invocation = container_invocation()
          switch(base)
          assert container_invocation() == invocation, "container restarted"
          assert deployed_guest() == guest_v1
          assert guest_version() == "guest-v1"

      with subtest("deploying a stopped guest starts it on the deployed system"):
          machine.succeed("systemctl stop container@probe")
          deploy(guest_v2, guest_profile)
          assert deployed_guest() == guest_v2
          assert guest_version() == "guest-v2"
    '';
}
