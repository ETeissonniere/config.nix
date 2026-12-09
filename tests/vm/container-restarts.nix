{ inputs, ... }:
{
  nodes.machine =
    { lib, ... }:
    let
      bothContainers = lib.genAttrs [
        "probe"
        "in-place"
      ];
    in
    {
      imports = [
        ../../modules/nixos/container-host
        inputs.agenix.nixosModules.default
      ];
      _module.args.inputs = inputs;
      containerHost.network.enable = false;
      services.journald.settings.Journal.SystemMaxUse = "64M";
      # privateUsers=pick cannot idmap /nix/store on virtiofs/overlay, and a read-only store image cannot run Nix.
      virtualisation.useNixStoreImage = true;
      nix.enable = false;

      systemd.tmpfiles.rules = [ "d /srv/shell 0755 root root -" ];
      systemd.services."container@in-place".reloadIfChanged = true;

      containers = bothContainers (name: {
        persistence = {
          directory = "/var/lib/${name}-state";
          directories = [ "/var/lib/kept" ];
        };
        config =
          { pkgs, ... }:
          {
            nix.enable = false;
            environment.etc.guest-version.text = lib.mkDefault "guest-v1";
            systemd.services.bystander = {
              wantedBy = [ "multi-user.target" ];
              serviceConfig.ExecStart = "${pkgs.coreutils}/bin/sleep infinity";
            };
          };
      });

      specialisation = {
        guest-change.configuration.containers = bothContainers (_: {
          config.environment.etc.guest-version.text = "guest-v2";
        });
        shell-change.configuration.containers = bothContainers (_: {
          config.environment.etc.guest-version.text = "guest-v2";
          bindMounts."/srv/shell".hostPath = "/srv/shell";
        });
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

      def in_guest(name, command):
          return machine.succeed(f"nixos-container run {name} -- {command}").strip()

      def container_invocation(name):
          return machine.succeed(f"systemctl show -P InvocationID container@{name}").strip()

      def bystander(name):
          return in_guest(name, "systemctl show -P MainPID bystander")

      def wait_for_guest(name):
          machine.wait_for_unit(f"container@{name}.service")
          machine.wait_until_succeeds(f"nixos-container run {name} -- systemctl is-active bystander")

      base = "${system}"
      machine.start()
      wait_for_guest("probe")
      wait_for_guest("in-place")

      with subtest("a guest change restarts a container, and switches a reloading one in place"):
          probe_invocation = container_invocation("probe")
          in_place_invocation = container_invocation("in-place")
          in_place_bystander = bystander("in-place")
          switch(f"{base}/specialisation/guest-change")
          wait_for_guest("probe")
          assert container_invocation("probe") != probe_invocation, "container kept running"
          assert in_guest("probe", "cat /etc/guest-version") == "guest-v2"
          assert container_invocation("in-place") == in_place_invocation, "container restarted"
          assert bystander("in-place") == in_place_bystander, "bystander restarted"
          assert in_guest("in-place", "cat /etc/guest-version") == "guest-v2"

      with subtest("a host-side change restarts a container, keeping persisted data"):
          probe_invocation = container_invocation("probe")
          in_guest("probe", "touch /var/lib/kept/file /root/discarded")
          switch(f"{base}/specialisation/shell-change")
          wait_for_guest("probe")
          assert container_invocation("probe") != probe_invocation, "container kept running"
          in_guest("probe", "test -d /srv/shell")
          in_guest("probe", "test -e /var/lib/kept/file -a ! -e /root/discarded")
          assert machine.succeed("stat -c %u /var/lib/probe-state/var/lib/kept/file").strip() == "0", "guest root did not map to host root"

      with subtest("a reloading container takes a host-side change only when restarted by hand"):
          assert container_invocation("in-place") == in_place_invocation, "container restarted"
          in_guest("in-place", "test ! -e /srv/shell")
          machine.succeed("systemctl restart container@in-place")
          wait_for_guest("in-place")
          in_guest("in-place", "test -d /srv/shell")
    '';
}
