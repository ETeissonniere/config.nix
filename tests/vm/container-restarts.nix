{ inputs, ... }:
{
  nodes.machine =
    { lib, ... }:
    let
      guest =
        { pkgs, ... }:
        {
          nix.enable = false;
          systemd.services.bystander = {
            wantedBy = [ "multi-user.target" ];
            serviceConfig.ExecStart = "${pkgs.coreutils}/bin/sleep infinity";
          };
        };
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

      containers = {
        probe = {
          persistence = {
            directory = "/var/lib/probe-state";
            directories = [ "/var/lib/kept" ];
          };
          config = guest;
        };
        pinned = {
          restartIfChanged = false;
          config = guest;
        };
      };

      specialisation.shell-change.configuration.containers = lib.genAttrs [ "probe" "pinned" ] (_: {
        bindMounts."/srv/shell".hostPath = "/srv/shell";
      });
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

      def wait_for_guest(name):
          machine.wait_for_unit(f"container@{name}.service")
          machine.wait_until_succeeds(f"nixos-container run {name} -- systemctl is-active bystander")

      base = "${system}"
      machine.start()
      wait_for_guest("probe")
      wait_for_guest("pinned")

      with subtest("host-side change restarts the container so it takes effect, keeping persisted data"):
          invocation = container_invocation("probe")
          pinned_invocation = container_invocation("pinned")
          in_guest("probe", "touch /var/lib/kept/file /root/discarded")
          switch(f"{base}/specialisation/shell-change")
          wait_for_guest("probe")
          assert container_invocation("probe") != invocation, "container kept running"
          in_guest("probe", "test -d /srv/shell")
          in_guest("probe", "test -e /var/lib/kept/file -a ! -e /root/discarded")

      with subtest("a container that opts out keeps running until restarted by hand"):
          assert container_invocation("pinned") == pinned_invocation, "container restarted"
          in_guest("pinned", "test ! -e /srv/shell")
          machine.succeed("systemctl restart container@pinned")
          wait_for_guest("pinned")
          in_guest("pinned", "test -d /srv/shell")
    '';
}
