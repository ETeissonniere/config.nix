{ pkgs, ... }:
let
  statusBanner = pkgs.writeShellApplication {
    name = "ssh-status-banner";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.systemd
      pkgs.util-linux
    ];
    text = builtins.readFile ./status-banner.sh;
  };
in
{
  programs.fish.loginShellInit = ''
    if status is-interactive; and set -q SSH_CONNECTION; and not set -q TMUX
      ${statusBanner}/bin/ssh-status-banner
    end
  '';

  environment.loginShellInit = ''
    case $- in
      *i*)
        if [ -n "''${SSH_CONNECTION:-}" ] && [ -z "''${TMUX:-}" ] && [ -t 1 ]; then
          ${statusBanner}/bin/ssh-status-banner
        fi
        ;;
    esac
  '';
}
