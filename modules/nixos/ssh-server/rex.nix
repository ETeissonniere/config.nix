{ config, inputs, ... }:
let
  inherit (config.me) username;
in
{
  # The Rex server is a user service, so its sessions end with the last login unless the user lingers.
  users.users.${username}.linger = true;
  home-manager.users.${username} = {
    imports = [ inputs.rex.homeModules.default ];
    services.rex.enable = true;
  };
}
