{ inputs }:
let
  lib = inputs.nixpkgs.lib;
  pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;

  # Minimal NixOS container option stubs so persistence.nix and limits.nix can be
  # evaluated in isolation without booting a full NixOS configuration.
  containerStub = {
    options = {
      boot.enableContainers = lib.mkOption {
        type = lib.types.bool;
        default = true;
      };
      assertions = lib.mkOption {
        type = lib.types.listOf lib.types.unspecified;
        default = [ ];
      };
      systemd.tmpfiles.rules = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
      };
      systemd.services = lib.mkOption {
        type = lib.types.attrsOf (
          lib.types.submodule {
            options = {
              serviceConfig = lib.mkOption {
                type = lib.types.attrsOf lib.types.unspecified;
                default = { };
              };
              unitConfig = lib.mkOption {
                type = lib.types.attrsOf lib.types.unspecified;
                default = { };
              };
              preStart = lib.mkOption {
                type = lib.types.lines;
                default = "";
              };
            };
          }
        );
        default = { };
      };
      containers = lib.mkOption {
        type = lib.types.attrsOf (
          lib.types.submodule {
            options = {
              ephemeral = lib.mkOption {
                type = lib.types.bool;
                default = false;
              };
              privateUsers = lib.mkOption {
                type = lib.types.str;
                default = "pick";
              };
              extraFlags = lib.mkOption {
                type = lib.types.listOf lib.types.str;
                default = [ ];
              };
              bindMounts = lib.mkOption {
                type = lib.types.attrsOf lib.types.unspecified;
                default = { };
              };
              config = lib.mkOption {
                type = lib.types.deferredModule;
                default = { };
              };
            };
          }
        );
        default = { };
      };
    };
  };

  evalContainerHost =
    extraModule:
    lib.evalModules {
      specialArgs = { inherit pkgs; };
      modules = [
        containerStub
        ../../modules/nixos/container-host/limits.nix
        ../../modules/nixos/container-host/persistence.nix
        ../../modules/nixos/container-host/secrets.nix
        extraModule
      ];
    };
in
{
  testPersistenceBindsAndTmpfilesWithIdmap =
    let
      eval = evalContainerHost {
        containers.app = {
          ephemeral = true;
          persistence = {
            directory = "/persist/containers/app";
            directories = [ "/var/lib/app" ];
          };
        };
      };
    in
    {
      expr = {
        assertionsOk = lib.all (a: a.assertion) eval.config.assertions;
        extraFlags = eval.config.containers.app.extraFlags;
        tmpfiles = eval.config.systemd.tmpfiles.rules;
        mounts = eval.config.systemd.services."container@app".unitConfig.RequiresMountsFor;
        hasMachineIdPreStart =
          lib.hasInfix "systemd-id128 new > /persist/containers/app/etc/machine-id"
            eval.config.systemd.services."container@app".preStart;
      };
      expected = {
        assertionsOk = true;
        extraFlags = [
          "--bind=/persist/containers/app/var/lib/nixos:/var/lib/nixos:idmap"
          "--bind=/persist/containers/app/tmp:/tmp:idmap"
          "--bind=/persist/containers/app/var/tmp:/var/tmp:idmap"
          "--bind=/persist/containers/app/var/lib/app:/var/lib/app:idmap"
          "--bind=/persist/containers/app/etc/machine-id:/etc/machine-id:idmap"
        ];
        tmpfiles = [
          "d /persist/containers/app 0700 root root -"
          "d /persist/containers/app/etc 0755 root root -"
          "d /persist/containers/app/var/lib/nixos :0755 :root :root -"
          "d /persist/containers/app/tmp :0755 :root :root -"
          "d /persist/containers/app/var/tmp :0755 :root :root -"
          "d /persist/containers/app/var/lib/app :0755 :root :root -"
        ];
        mounts = [ "/persist/containers/app" ];
        hasMachineIdPreStart = true;
      };
    };

  testPersistenceOmitsIdmapWhenPrivateUsersDisabled =
    let
      eval = evalContainerHost {
        containers.app = {
          ephemeral = true;
          privateUsers = "no";
          persistence = {
            directory = "/persist/containers/app";
            directories = [ "/var/lib/app" ];
          };
        };
      };
    in
    {
      expr = lib.any (lib.hasSuffix ":idmap") eval.config.containers.app.extraFlags;
      expected = false;
    };

  testPersistenceRequiresEphemeralContainer =
    let
      eval = evalContainerHost {
        containers.app = {
          ephemeral = false;
          persistence.directory = "/persist/containers/app";
        };
      };
    in
    {
      expr = map (a: { inherit (a) assertion message; }) eval.config.assertions;
      expected = [
        {
          assertion = false;
          message = "containers.app.persistence requires ephemeral = true.";
        }
      ];
    };

  testSecretsRejectDirectoryHoldingOtherHostSecrets =
    let
      hostSecrets = {
        caddy = {
          path = "/run/agenix/caddy";
          symlink = true;
        };
        backup = {
          path = "/run/agenix/backup";
          symlink = true;
        };
      };
      eval = evalContainerHost {
        options.age.secrets = lib.mkOption { type = lib.types.attrs; };
        config = {
          age.secrets = hostSecrets;
          containers.app.secrets = [ hostSecrets.caddy ];
        };
      };
    in
    {
      expr = map (a: a.message) (lib.filter (a: !a.assertion) eval.config.assertions);
      expected = [
        "containers.app.secrets binds /run/agenix, which also holds host secrets it does not list."
        "containers.app.secrets must set symlink = false."
      ];
    };

  testSecretsAcceptOwnDirectory =
    let
      caddy = {
        path = "/run/agenix.d/services/app/caddy.env";
        symlink = false;
      };
      eval = evalContainerHost {
        options.age.secrets = lib.mkOption { type = lib.types.attrs; };
        config = {
          age.secrets = {
            inherit caddy;
            backup.path = "/run/agenix/backup";
          };
          containers.app.secrets = [ caddy ];
        };
      };
    in
    {
      expr = {
        assertionsOk = lib.all (a: a.assertion) eval.config.assertions;
        bind = lib.last eval.config.containers.app.extraFlags;
      };
      expected = {
        assertionsOk = true;
        bind = "--bind-ro=/run/agenix.d/services/app:/run/secrets:idmap";
      };
    };

  testPersistenceDisabledLeavesNoFlagsOrTmpfiles =
    let
      eval = evalContainerHost {
        containers.plain = { };
      };
    in
    {
      expr = {
        extraFlags = eval.config.containers.plain.extraFlags;
        tmpfiles = eval.config.systemd.tmpfiles.rules;
        assertions = eval.config.assertions;
      };
      expected = {
        extraFlags = [ ];
        tmpfiles = [ ];
        assertions = [ ];
      };
    };

  testPersistenceRejectsParentTraversalPath = {
    expr =
      (evalContainerHost {
        containers.bad = {
          ephemeral = true;
          persistence.directory = "/persist/../etc";
        };
      }).config.containers.bad.persistence.directory;
    expectedError = {
      type = "ThrownError";
      msg = ".*containers\\.bad\\.persistence\\.directory.*";
    };
  };

  testPersistenceRejectsWhitespaceInPath = {
    expr =
      (evalContainerHost {
        containers.bad = {
          ephemeral = true;
          persistence = {
            directory = "/persist/app";
            directories = [ "/var/lib/my app" ];
          };
        };
      }).config.containers.bad.persistence.directories;
    expectedError = {
      type = "ThrownError";
      msg = ".*containers\\.bad\\.persistence\\.directories.*";
    };
  };

  testLimitsMapsOnlyNonNullValuesToServiceConfig =
    let
      eval = evalContainerHost {
        containers.limited.limits = {
          MemoryMax = "2G";
          TasksMax = 256;
        };
      };
    in
    {
      expr = eval.config.systemd.services."container@limited".serviceConfig;
      expected = {
        MemoryMax = "2G";
        TasksMax = 256;
      };
    };
}
