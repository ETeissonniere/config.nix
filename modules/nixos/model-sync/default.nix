{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.model-sync;
  relativePath = lib.types.strMatching "([^/.][^/]*/)*[^/.][^/]*";
  manifest = pkgs.writeText "model-sync.json" (
    builtins.toJSON { inherit (cfg) directory files prune; }
  );
  script = pkgs.writers.writePython3 "model-sync" { flakeIgnore = [ "E501" ]; } (
    builtins.replaceStrings [ "@curl@" ] [ (lib.getExe pkgs.curl) ] (builtins.readFile ./model-sync.py)
  );
  package = pkgs.writeShellScriptBin "model-sync" ''exec ${script} ${manifest} "$@"'';
in
{
  options.services.model-sync = {
    enable = lib.mkEnableOption "syncing a directory of large model files from pinned URLs";
    directory = lib.mkOption {
      type = lib.types.strMatching "(/[^/.][^/]*)+";
      description = "Directory whose contents the sync manages.";
    };
    files = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submodule {
          options = {
            url = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "Immutable download URL; null keeps an existing file without fetching it.";
            };
            sha256 = lib.mkOption {
              type = lib.types.nullOr (lib.types.strMatching "[0-9a-f]{64}");
              default = null;
              description = "Expected SHA-256 of the file, required with url.";
            };
          };
        }
      );
      default = { };
      description = "Declared files, keyed by their path relative to the directory.";
    };
    prune = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Delete undeclared files and replace files whose content differs, after every declared file is present.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = lib.concatLists (
      lib.mapAttrsToList (path: file: [
        {
          assertion = relativePath.check path;
          message = "services.model-sync.files: ${path} must be a relative path without hidden components.";
        }
        {
          assertion = (file.url == null) == (file.sha256 == null);
          message = "services.model-sync.files.${path} needs both url and sha256, or neither.";
        }
      ]) cfg.files
    );

    users.groups.model-sync = { };
    users.users.model-sync = {
      isSystemUser = true;
      group = "model-sync";
    };

    systemd.tmpfiles.rules = [
      "d ${cfg.directory} 0755 model-sync model-sync -"
      # Adopt hand-placed files for sync and make private ones readable; ~ keeps 0644 files 0644.
      "Z ${cfg.directory} ~0755 model-sync model-sync -"
    ];

    environment.systemPackages = [ package ];

    systemd.services.model-sync = {
      description = "Sync ${cfg.directory} with its declared model files";
      # Not oneshot so activation never waits for multi-GB downloads; switches rerun multi-user.target.
      wantedBy = [ "multi-user.target" ];
      wants = [ "network-online.target" ];
      after = [ "network-online.target" ];
      startAt = "daily";
      unitConfig.RequiresMountsFor = [ cfg.directory ];
      serviceConfig = {
        Type = "exec";
        # Failing the unit would make deploy-rs roll back unrelated changes on incomplete syncs.
        SuccessExitStatus = 75;
        ExecStart = lib.getExe package;
        User = "model-sync";
        Group = "model-sync";
        UMask = "0022";
        ReadWritePaths = [ cfg.directory ];
        ProtectSystem = "strict";
        ProtectHome = true;
        PrivateTmp = true;
        PrivateDevices = true;
        PrivateIPC = true;
        ProtectClock = true;
        ProtectControlGroups = true;
        ProtectHostname = true;
        ProtectKernelLogs = true;
        ProtectKernelModules = true;
        ProtectKernelTunables = true;
        ProtectProc = "invisible";
        ProcSubset = "pid";
        CapabilityBoundingSet = "";
        NoNewPrivileges = true;
        LockPersonality = true;
        MemoryDenyWriteExecute = true;
        RestrictAddressFamilies = [
          "AF_UNIX"
          "AF_INET"
          "AF_INET6"
        ];
        RestrictNamespaces = true;
        RestrictRealtime = true;
        RestrictSUIDSGID = true;
        SystemCallArchitectures = "native";
        SystemCallFilter = [
          "@system-service"
          "~@privileged"
        ];
      };
    };
  };
}
