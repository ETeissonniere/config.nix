{ config, ... }:
let
  scrutiny = config.services.scrutiny.settings.web.listen;
in
{
  services.scrutiny = {
    enable = true;
    settings.web.listen = {
      host = "127.0.0.1";
      port = 8081;
    };
  };
  preservation.preserveAt."/persist".directories = [
    {
      directory = "/var/lib/private/scrutiny";
      configureParent = true;
      parent.mode = "0700";
    }
    {
      directory = "/var/lib/influxdb2";
      user = "influxdb2";
      group = "influxdb2";
    }
  ];

  systemd.services.status-page = {
    description = "Write the pool, unit and backup status shown at status.teiss.org";
    wantedBy = [ "multi-user.target" ];
    startAt = "*:0/5";
    path = [ config.boot.zfs.package ];
    serviceConfig = {
      Type = "oneshot";
      RuntimeDirectory = "status-page";
      RuntimeDirectoryPreserve = true;
    };
    script = ''
      {
        date
        echo; echo "# Pools"; zpool status -x
        echo; echo "# Failed units"; systemctl --failed --no-legend
        echo; echo "# Scheduled jobs, with their last run"; systemctl list-timers --all --no-pager
        echo; echo "# Newest snapshots"; zfs list -H -t snapshot -o creation,name -S creation | head -n 20
      } > /run/status-page/index.txt 2>&1
    '';
  };

  services.caddy.virtualHosts = {
    "disks.teiss.org".extraConfig = "reverse_proxy ${scrutiny.host}:${toString scrutiny.port}";
    # Inside `handle`, so the rewrite leaves the gate's /oauth2 paths alone.
    "status.teiss.org".extraConfig = ''
      handle {
        root * /run/status-page
        rewrite * /index.txt
        file_server
      }
    '';
  };
}
