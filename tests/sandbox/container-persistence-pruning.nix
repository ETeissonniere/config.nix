{ inputs, pkgs }:
let
  # The build sandbox's working directory: the one writable path known at evaluation time.
  state = "/build/state";

  preStart =
    directories:
    let
      system = pkgs.nixos {
        imports = [
          ../../modules/nixos/container-host
          inputs.agenix.nixosModules.default
        ];
        _module.args.inputs = inputs;
        containerHost.network.enable = false;
        containers.probe = {
          persistence = {
            directory = state;
            inherit directories;
          };
          bindMounts."/srv/manual".hostPath = "${state}/srv/moved";
        };
      };
    in
    pkgs.writeShellScript "container-probe-pre-start" ''
      set -e
      ${system.config.systemd.services."container@probe".preStart}
    '';

  directories = [
    "/var/lib/kept"
    "/var/lib/parent"
  ];
  start = preStart directories;
  startWithMoreDirectories = preStart (
    directories
    ++ [
      "/var/lib/dropped"
      "/var/lib/parent/child"
      "/srv/moved"
    ]
  );
  startPersistingOnlyAChild = preStart [
    "/var/lib/kept"
    "/var/lib/parent/child"
  ];
in
pkgs.runCommand "container-persistence-pruning" { } ''
  files=(
    var/lib/kept/file
    var/lib/dropped/file
    var/lib/parent/child/file
    srv/moved/file
    models/file
  )

  persist_more_directories() {
    ${startWithMoreDirectories}
    for file in "''${files[@]}"; do
      mkdir -p "$(dirname "${state}/$file")"
      touch "${state}/$file"
    done
  }

  surviving_files() {
    for file in "''${files[@]}"; do
      if [ -e "${state}/$file" ]; then echo "$file"; fi
    done
  }

  expect_surviving() {
    if [ "$(surviving_files)" != "$1" ]; then
      echo "$2: expected to keep:"$'\n'"$1"$'\n'"but kept:"$'\n'"$(surviving_files)" >&2
      exit 1
    fi
  }

  mkdir -p ${state}/etc

  persist_more_directories
  rm ${state}/.persisted-directories
  ${start}
  expect_surviving "$(printf '%s\n' "''${files[@]}")" "without a record"

  persist_more_directories
  ${start}
  [ ! -e ${state}/var/lib/dropped ]
  expect_surviving "$(printf '%s\n' "''${files[@]}" | grep -v dropped)" "after dropping directories"

  touch ${state}/var/lib/parent/file
  ${startPersistingOnlyAChild}
  [ -e ${state}/var/lib/parent/file ] || { echo "narrowing a directory to its child deleted the rest" >&2; exit 1; }

  touch $out
''
