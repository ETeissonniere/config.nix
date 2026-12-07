{ config, ... }:
let
  inherit (config.me) username;
in
{
  # The Rex server is a user service, so its sessions end with the last login unless the user lingers.
  users.users.${username}.linger = true;
  home-manager.users.${username}.services.rex.enable = true;
}
