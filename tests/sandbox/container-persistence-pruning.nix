{ pkgs }:
let
  # The build sandbox's working directory: the one writable path known at evaluation time.
  state = "/build/state";

  preStart =
    extraDirectories:
    let
      system = pkgs.nixos {
        imports = [ ../../modules/nixos/container-host ];
        _module.args.inputs = { };
        containerHost.network.enable = false;
        containers.probe = {
          persistence = {
            directory = state;
            directories = [
              "/var/lib/kept"
              "/var/lib/parent"
            ]
            ++ extraDirectories;
          };
          bindMounts."/srv/manual".hostPath = "${state}/srv/moved";
        };
      };
    in
    # systemd runs unit scripts with errexit.
    pkgs.writeShellScript "container-probe-pre-start" ''
      set -e
      ${system.config.systemd.services."container@probe".preStart}
    '';

  start = preStart [ ];
  startWithMoreDirectories = preStart [
    "/var/lib/dropped"
    "/var/lib/parent/child"
    "/srv/moved"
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

  # tmpfiles creates this on a real host.
  mkdir -p ${state}/etc

  # Nothing is deleted when no earlier start recorded the directories.
  persist_more_directories
  rm ${state}/.persisted-directories
  ${start}
  expect_surviving "$(printf '%s\n' "''${files[@]}")" "without a record"

  # Only the data of a directory that is no longer handed to the guest is deleted.
  persist_more_directories
  ${start}
  [ ! -e ${state}/var/lib/dropped ]
  expect_surviving "$(printf '%s\n' "''${files[@]}" | grep -v dropped)" "after dropping directories"

  touch $out
''
