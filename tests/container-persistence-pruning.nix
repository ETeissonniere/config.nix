{ pkgs, ... }:
let
  state = "/var/lib/probe-state";
in
pkgs.testers.runNixOSTest {
  name = "container-persistence-pruning";

  nodes.machine = {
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

    systemd.tmpfiles.rules = [ "d ${state}/srv/moved 0755 root root -" ];

    containers.probe = {
      persistence = {
        directory = state;
        directories = [
          "/var/lib/kept"
          "/var/lib/parent"
        ];
      };
      # Data that stays in use through a plain bind mount after leaving the list.
      bindMounts."/srv/manual".hostPath = "${state}/srv/moved";
      # The host runs no Nix daemon to share; see above.
      config.nix.enable = false;
    };

    # Specialisations can only add to a list, so the extra directories live here
    # and switching back to the base system is what removes them.
    specialisation.more-directories.configuration.containers.probe.persistence.directories = [
      "/var/lib/dropped"
      "/var/lib/parent/child"
      "/srv/moved"
    ];
  };

  testScript =
    { nodes, ... }:
    let
      system = nodes.machine.system.build.toplevel;
    in
    ''
      state = "${state}"
      base = "${system}"
      files = [
          "var/lib/kept/file",
          "var/lib/dropped/file",
          "var/lib/parent/child/file",
          "srv/moved/file",
          "models/file",
      ]

      def switch(target):
          machine.succeed(f"{target}/bin/switch-to-configuration test")
          machine.wait_for_unit("container@probe.service")

      def persist_more_directories():
          switch(f"{base}/specialisation/more-directories")
          machine.succeed(f"mkdir -p {state}/models")
          for file in files:
              machine.succeed(f"touch {state}/{file}")

      def surviving_files():
          return [file for file in files if machine.succeed(f"ls {state}/{file} || true").strip()]

      machine.start()
      machine.wait_for_unit("container@probe.service")

      with subtest("nothing is deleted when no earlier start recorded the directories"):
          persist_more_directories()
          machine.succeed(f"rm {state}/.persisted-directories")
          switch(base)
          assert surviving_files() == files, surviving_files()

      with subtest("only the data of a directory that is no longer handed to the guest is deleted"):
          persist_more_directories()
          switch(base)
          machine.fail(f"test -e {state}/var/lib/dropped")
          assert surviving_files() == [file for file in files if "dropped" not in file], surviving_files()
    '';
}
