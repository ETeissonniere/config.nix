{
  config,
  inputs,
  pkgs,
  ...
}:
{
  imports = [ inputs.self.homeModules.profiles.coding ];

  # `t3 pair` prints the pairing token other devices need.
  home.packages = [ pkgs.t3code ];

  # Keeps running without an SSH session because ssh-server makes the user linger.
  systemd.user.services.t3-remote-control = {
    Unit.Description = "T3 Code server";
    Service = {
      # What `t3 service install` runs, minus the launcher that downloads and swaps in new t3 versions.
      # T3 Connect is left off so T3's relay cannot grant access to this machine. T3 only serves
      # plain HTTP, so other devices reach it through a TLS reverse proxy instead of --lan.
      ExecStart = "${pkgs.t3code}/bin/t3 serve --host 127.0.0.1";
      WorkingDirectory = "%h";
      Environment = [
        "PATH=%h/.local/bin:/run/wrappers/bin:/etc/profiles/per-user/${config.home.username}/bin:/run/current-system/sw/bin"
      ];
      KillMode = "mixed";
      Restart = "on-failure";
      RestartSec = 15;
      UMask = "0077";
    };
    Install.WantedBy = [ "default.target" ];
  };

  home.stateVersion = "26.05";
}
