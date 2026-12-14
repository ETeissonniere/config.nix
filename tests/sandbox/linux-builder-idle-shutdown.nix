{ pkgs, ... }:
let
  fake = name: text: pkgs.writeShellScriptBin name text;
  idleShutdown = pkgs.writeShellScript "idle-shutdown" (
    builtins.replaceStrings [ "/run/builder-idle-since" ] [ "idle-since" ] (
      builtins.readFile ../../modules/darwin/linux-builder/idle-shutdown.sh
    )
  );
in
pkgs.runCommand "linux-builder-idle-shutdown"
  {
    IDLE_TIMEOUT = 2;
    nativeBuildInputs = [
      (fake "ss" "cat connections")
      (fake "ps" "cat users")
      (fake "systemctl" ''[ "$1" = poweroff ] && touch powered-off'')
    ];
  }
  ''
    touch connections users

    idle_past_the_deadline() {
      ${idleShutdown}
      sleep 3
    }

    for activity in connections users; do
      idle_past_the_deadline
      echo nixbld1 > $activity
      ${idleShutdown}
      : > $activity
      ${idleShutdown}
      [ ! -e powered-off ] || { echo "shut down right after activity in $activity" >&2; exit 1; }
    done

    idle_past_the_deadline
    ${idleShutdown}
    [ -e powered-off ] || { echo "stayed up past the idle deadline" >&2; exit 1; }

    touch $out
  ''
