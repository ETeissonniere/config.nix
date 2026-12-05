{ inputs, ... }:
{
  nodes.machine =
    {
      encryptTestSecret,
      lib,
      pkgs,
      ...
    }:
    {
      imports = [
        ../../modules/nixos/container-host
        inputs.agenix.nixosModules.default
        ./support/test-age-key.nix
      ];
      _module.args.inputs = inputs;
      containerHost.network.enable = false;
      services.journald.settings.Journal.SystemMaxUse = "64M";
      # privateUsers=pick cannot idmap /nix/store on virtiofs/overlay, and a read-only store image cannot run Nix.
      virtualisation.useNixStoreImage = true;
      nix.enable = false;

      age.secrets.token.file = lib.mkDefault (encryptTestSecret "token" "secret-v1");
      systemd.tmpfiles.rules = [ "d /srv/shell 0755 root root -" ];

      containers.probe = {
        persistence = {
          directory = "/var/lib/probe-state";
          directories = [ "/var/lib/kept" ];
        };
        secrets.token = "token";
        config =
          { pkgs, ... }:
          {
            nix.enable = false;
            environment.etc.probe-version.text = lib.mkDefault "guest-v1";
            systemd.services.bystander = {
              wantedBy = [ "multi-user.target" ];
              serviceConfig.ExecStart = "${pkgs.coreutils}/bin/sleep infinity";
            };
          };
      };

      specialisation = {
        shell-change.configuration.containers.probe.bindMounts."/srv/shell".hostPath = "/srv/shell";
        secret-change.configuration.age.secrets.token.file = encryptTestSecret "token" "secret-v2";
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

      with subtest("host-side change restarts the container so it takes effect, keeping persisted data"):
          invocation = container_invocation()
          in_guest("touch /var/lib/kept/file /root/discarded")
          switch(f"{base}/specialisation/shell-change")
          wait_for_guest()
          assert container_invocation() != invocation, "container kept running"
          in_guest("test -d /srv/shell")
          in_guest("test -e /var/lib/kept/file -a ! -e /root/discarded")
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
