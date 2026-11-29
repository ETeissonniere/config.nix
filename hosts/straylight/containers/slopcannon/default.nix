{
  config,
  inputs,
  ...
}:
let
  inherit (config.me) username sshKeys;
in
{
  containers.slopcannon = {
    limits = {
      MemoryMax = "48G";
      CPUQuota = "800%";
      TasksMax = 4096;
    };
    ephemeral = true;
    nvidia.enable = true;
    allowedDevices = [
      {
        node = "/dev/kvm";
        modifier = "rw";
      }
    ];
    bindMounts."/dev/kvm".isReadOnly = false;
    persistence = {
      directory = "/data/slopcannon";
      directories = [
        "/home"
        "/etc/ssh"
        "/var/lib/caddy"
        "/var/log"
      ];
    };
    # Match the container's private UID mapping, including root-owned secret files.
    extraFlags = [
      "--bind-ro=${builtins.dirOf config.age.secrets.slopcannon-caddy-environment.path}:/run/secrets:idmap"
    ];
    config = {
      imports = [
        inputs.self.lib.commonModules.profiles.base
        inputs.self.nixosModules.ssh-server
        inputs.self.nixosModules.profiles.reverse-proxy
        inputs.home-manager.nixosModules.home-manager
        # The Codex sandbox needs a workaround to run in the systemd-nspawn container.
        ./codex-fixes.nix
        ./microvm-network-tests.nix
      ];
      me = { inherit username sshKeys; };
      users.users.${username} = {
        isNormalUser = true;
        uid = 1000;
        homeMode = "700";
        # So the T3 Code server runs even without an SSH session.
        linger = true;
      };
      # Agents do not need sudo; change the environment through a host Nix rebuild.
      security.sudo.enable = false;
      services.caddy = {
        environmentFile = "/run/secrets/slopcannon-caddy-environment";
        virtualHosts."t3.teiss.org".extraConfig = ''
          # T3's default port; the T3 user service listens only on loopback.
          reverse_proxy 127.0.0.1:3773
        '';
      };
      # Let LAN clients reach development servers without per-project port rules.
      networking.firewall.trustedInterfaces = [ "eth0" ];
      # Prevent inadvertent access to the client laptop's SSH agent from the container.
      services.openssh.settings.AllowAgentForwarding = false;
      # Support Zed's downloaded language servers and other Linux binaries.
      programs.nix-ld.enable = true;
      users.mutableUsers = false;
      users.allowNoPasswordLogin = true;

      home-manager.users.${username} =
        {
          config,
          lib,
          pkgs,
          ...
        }:
        {
          imports = [ inputs.self.homeModules.profiles.coding ];
          services.t3-remote-control.enable = true;

          # Finished threads' worktrees, each with a large cargo target/, filled the shared /data disk.
          # Merged rather than linked because T3 rewrites settings.json and reloads it on change.
          # worktreeKeepWhen keeps its default, so worktrees with uncommitted changes stay.
          home.activation.t3StorageCleanup = lib.hm.dag.entryAfter [ "writeBoundary" ] (
            lib.hm.generators.mkImpureConfigMerger {
              inherit pkgs;
              format = "json";
              empty = "{}";
              path = "${config.home.homeDirectory}/.t3/userdata/settings.json";
              staticSettings = pkgs.writeText "t3-storage-cleanup.json" (
                builtins.toJSON {
                  storageCleanup = {
                    worktreeSettledAfterDays = 3;
                    worktreeAfterDays = 7;
                    worktreeOnMerge = true;
                    worktreeOnDelete = true;
                  };
                }
              );
              jqOperation = "$dynamic * $static";
              mode = "600";
            }
          );

          home.stateVersion = "26.05";
        };
      system.stateVersion = "26.05";
    };
  };
  systemd.services."container@slopcannon".restartTriggers = [
    config.age.secrets.slopcannon-caddy-environment.file
  ];
}
