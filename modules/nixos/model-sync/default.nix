{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.model-sync;
  # Relative, without empty, '.' or '..' components, and never hidden: downloads use dot-prefixed names.
  relativePath = lib.types.strMatching "([^/.][^/]*/)*[^/.][^/]*";
  manifest = pkgs.writeText "model-sync.json" (
    builtins.toJSON { inherit (cfg) directory files prune; }
  );
  script = pkgs.writers.writePython3 "model-sync" { flakeIgnore = [ "E501" ]; } (
    builtins.replaceStrings [ "@curl@" ] [ (lib.getExe pkgs.curl) ] (builtins.readFile ./model-sync.py)
  );
  # Wraps the manifest so `model-sync --dry-run` previews the next sync.
  package = pkgs.writeShellScriptBin "model-sync" ''exec ${script} ${manifest} "$@"'';
in
{
  options.services.model-sync = {
    enable = lib.mkEnableOption "syncing a directory of large model files from pinned URLs";
    directory = lib.mkOption {
      # Canonical and absolute: pruning must not walk a different directory than the one declared.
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
      # Adopt files placed by hand so the sync can verify, replace and prune them, and make
      # hand-placed private files readable to the guest and the owner; "~" keeps 0644 files 0644.
      "Z ${cfg.directory} ~0755 model-sync model-sync -"
    ];

    environment.systemPackages = [ package ];

    systemd.services.model-sync = {
      description = "Sync ${cfg.directory} with its declared model files";
      # Not oneshot: activation would wait for multi-gigabyte downloads. Every switch restarts
      # multi-user.target, which reruns this service, so new declarations sync on deploy.
      wantedBy = [ "multi-user.target" ];
      wants = [ "network-online.target" ];
      after = [ "network-online.target" ];
      # Retry downloads that failed while offline.
      startAt = "daily";
      # Never fill the directory's mount point if its file system is missing.
      unitConfig.RequiresMountsFor = [ cfg.directory ];
      serviceConfig = {
        Type = "exec";
        # An incomplete sync is logged and retried; failing the unit would fail the deploy that
        # started it, and deploy-rs would roll back unrelated changes.
        SuccessExitStatus = 75;
        ExecStart = lib.getExe package;
        User = "model-sync";
        Group = "model-sync";
        # Served files must stay readable to other users, such as a container's services.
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
