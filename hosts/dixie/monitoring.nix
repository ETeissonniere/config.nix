# Prometheus scrapes every server, Grafana shows it at metrics.teiss.org, and
# alerts reach phones through ntfy at alerts.teiss.org. State lives on the
# system disk, so monitoring keeps working when a pool does not.
{
  config,
  inputs,
  lib,
  ...
}:
let
  localSite = import ./local-site.nix;
  exporters = config.services.prometheus.exporters;
  local = port: "127.0.0.1:${toString port}";
  grafanaPort = 3001;
  ntfyPort = 2586;
  hookPort = 8000;
  topic = "homelab";
  alert =
    name: summary: rule:
    rule
    // {
      alert = name;
      annotations = { inherit summary; };
    };
in
{
  persistence.directories = [
    {
      directory = "/var/lib/${config.services.prometheus.stateDir}";
      user = "prometheus";
      group = "prometheus";
    }
    {
      directory = config.services.grafana.dataDir;
      user = "grafana";
      group = "grafana";
    }
  ];

  services.prometheus = {
    enable = true;
    listenAddress = "127.0.0.1";
    retentionTime = "90d";
    exporters.smartctl.enable = true;
    exporters.zfs.enable = true;
    scrapeConfigs = [
      {
        job_name = "node";
        static_configs = [
          {
            targets = map (host: "${host}.lan.teiss.org:${toString exporters.node.port}") (
              lib.attrNames inputs.self.nixosConfigurations
            );
          }
        ];
      }
      {
        job_name = "storage";
        static_configs = [
          {
            targets = [
              (local exporters.smartctl.port)
              (local exporters.zfs.port)
            ];
          }
        ];
      }
    ];
    rules = [
      (builtins.toJSON {
        groups = [
          {
            name = "homelab";
            rules = [
              # Straylight is allowed to sleep.
              (alert "HostDown" "{{ $labels.instance }} is unreachable" {
                expr = ''up{job="node", instance!~"straylight.*"} == 0'';
                for = "10m";
              })
              # Covers backups, replication, nightly builds and the pool health check alike.
              (alert "UnitFailed" "{{ $labels.name }} failed on {{ $labels.instance }}" {
                expr = ''node_systemd_unit_state{state="failed"} == 1'';
                for = "5m";
              })
              (alert "DiskFilling" "{{ $labels.mountpoint }} on {{ $labels.instance }} is over 90% full" {
                expr = ''node_filesystem_avail_bytes{fstype=~"ext4|vfat|zfs"} / node_filesystem_size_bytes < 0.1'';
                for = "30m";
              })
              (alert "PoolUnhealthy" "Pool {{ $labels.pool }} is not online" {
                expr = "zfs_pool_health != 0";
                for = "5m";
              })
              (alert "DriveFailing" "{{ $labels.device }} fails its SMART health check" {
                expr = "smartctl_device_smart_status == 0";
              })
              (alert "DriveReallocating" "{{ $labels.device }} reallocated sectors in the last day" {
                expr = ''increase(smartctl_device_attribute{attribute_name="Reallocated_Sector_Ct", attribute_value_type="raw"}[1d]) > 0'';
              })
              (alert "DriveHot" "{{ $labels.device }} is above 55 °C" {
                expr = ''smartctl_device_temperature{temperature_type="current"} > 55'';
                for = "30m";
              })
            ];
          }
        ];
      })
    ];
    alertmanagers = [
      { static_configs = [ { targets = [ (local config.services.prometheus.alertmanager.port) ]; } ]; }
    ];
    alertmanager = {
      enable = true;
      listenAddress = "127.0.0.1";
      configuration = {
        route = {
          receiver = "ntfy";
          group_by = [
            "alertname"
            "instance"
          ];
          repeat_interval = "12h";
        };
        receivers = [
          {
            name = "ntfy";
            webhook_configs = [ { url = "http://${local hookPort}/hook"; } ];
          }
        ];
      };
    };
    alertmanager-ntfy = {
      enable = true;
      settings = {
        http.addr = local hookPort;
        ntfy = {
          baseurl = "http://${local ntfyPort}";
          notification.topic = topic;
        };
      };
    };
  };

  # Phones subscribe to the topic at alerts.teiss.org, on the LAN or over Tailscale.
  services.ntfy-sh = {
    enable = true;
    settings = {
      base-url = "https://alerts.teiss.org";
      listen-http = local ntfyPort;
      behind-proxy = true;
      # iOS only delivers instantly through ntfy.sh, which is told that a message waits, not what it says.
      upstream-base-url = "https://ntfy.sh";
    };
  };

  services.grafana = {
    enable = true;
    settings = {
      server = {
        http_addr = "127.0.0.1";
        http_port = grafanaPort;
        domain = "metrics.teiss.org";
        root_url = "https://metrics.teiss.org/";
      };
      # The gate has already checked the visitor; Grafana takes their name from it.
      "auth.proxy" = {
        enabled = true;
        header_name = "X-Auth-Request-Preferred-Username";
        header_property = "username";
        auto_sign_up = true;
      };
      auth.disable_login_form = true;
      security.secret_key = "$__file{/run/credentials/grafana.service/secret-key}";
      users.auto_assign_org_role = "Admin";
      analytics.reporting_enabled = false;
    };
    provision.datasources.settings.datasources = [
      {
        name = "Prometheus";
        type = "prometheus";
        url = "http://${local config.services.prometheus.port}";
        isDefault = true;
      }
    ];
  };
  # Grafana does not run as root, which is all that may read the secret itself.
  systemd.services.grafana.serviceConfig.LoadCredential = [
    "secret-key:${config.age.secretsDir}/grafana-secret-key"
  ];

  sso.protected."metrics.teiss.org" = "homelab-admins";
  services.caddy.virtualHosts = {
    "metrics.teiss.org" = localSite grafanaPort;
    "alerts.teiss.org" = localSite ntfyPort;
  };
}
