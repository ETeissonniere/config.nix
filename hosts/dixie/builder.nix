# Dixie is always on, so it builds every NixOS host each night and serves the
# results as a binary cache. Nothing is activated here: deploying stays manual.
{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  repository = "https://github.com/ETeissonniere/config.nix";
  hosts = lib.attrNames inputs.self.nixosConfigurations;
  cachePort = 5000;
in
{
  imports = [ inputs.self.nixosModules.nix-builder ];

  # Chiba is an ARM board with 2 GB of RAM; its system is built here under emulation.
  boot.binfmt.emulatedSystems = [ "aarch64-linux" ];

  # Builds give way to the services.
  nix.daemonCPUSchedPolicy = "idle";
  nix.daemonIOSchedClass = "idle";

  users.groups.nightly-builds = { };
  users.users.nightly-builds = {
    isSystemUser = true;
    group = "nightly-builds";
  };
  preservation.preserveAt."/persist".directories = [
    {
      directory = "/var/lib/nightly-builds";
      user = "nightly-builds";
      group = "nightly-builds";
    }
  ];

  systemd.services.nightly-builds = {
    description = "Build every NixOS host from master and from pending update branches";
    # After the update workflows have opened their pull requests.
    startAt = "*-*-* 05:30:00 UTC";
    path = [
      config.nix.package
      pkgs.git
    ];
    environment.HOME = "/var/lib/nightly-builds";
    serviceConfig = {
      Type = "oneshot";
      User = "nightly-builds";
      WorkingDirectory = "/var/lib/nightly-builds";
    };
    # Each result stays linked, and so out of the garbage collector's reach, until
    # the next build of the same branch replaces it or the branch is gone.
    script = ''
      branches="master $(git ls-remote --heads ${repository} 'automation/update-*' | sed 's#.*refs/heads/##')"
      failed=0
      for branch in $branches; do
        mkdir -p "''${branch//\//-}"
        for host in ${lib.escapeShellArgs hosts}; do
          nix build --refresh --out-link "''${branch//\//-}/$host" \
            "git+${repository}?ref=$branch#nixosConfigurations.$host.config.system.build.toplevel" || failed=1
        done
      done
      for kept in */; do
        case " ''${branches//\//-} " in
          *" ''${kept%/} "*) ;;
          *) rm -rf -- "$kept" ;;
        esac
      done
      exit "$failed"
    '';
  };

  services.harmonia.cache = {
    enable = true;
    signKeyPaths = [ "${config.age.secretsDir}/cache-signing-key" ];
    settings.bind = "127.0.0.1:${toString cachePort}";
  };
  services.caddy.virtualHosts."cache.teiss.org".extraConfig =
    "reverse_proxy 127.0.0.1:${toString cachePort}";
}
