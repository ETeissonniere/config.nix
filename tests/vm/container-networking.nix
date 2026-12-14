{ pkgs, inputs }:
let
  serveOn = bind: name: port: body: {
    "serve-${name}" = {
      wantedBy = [ "multi-user.target" ];
      serviceConfig.ExecStart = "${pkgs.python3}/bin/python3 -m http.server ${toString port} --bind ${bind} --directory ${pkgs.writeTextDir "index.html" body}";
    };
  };
  serve = serveOn "0.0.0.0";
  guest =
    {
      role ? "service",
      hostnames,
      services,
    }:
    {
      network = { inherit role hostnames; };
      config = {
        nix.enable = false;
        environment.systemPackages = [ pkgs.curl ];
        systemd.services = services;
      };
    };
in
{
  nodes.lan =
    { config, ... }:
    {
      services.dnsmasq = {
        enable = true;
        settings = {
          interface = "eth1";
          dhcp-range = "192.168.1.100,192.168.1.150";
          no-ping = true;
          address = "/outside.test/${config.networking.primaryIPAddress}";
        };
      };
      systemd.services = serve "outside" 80 "outside";
      networking.firewall = {
        allowedTCPPorts = [
          53
          80
        ];
        allowedUDPPorts = [
          53
          67
        ];
      };
    };

  nodes.host =
    { lib, ... }:
    {
      imports = [
        ../../modules/nixos/container-host
        inputs.agenix.nixosModules.default
      ];
      _module.args.inputs = inputs;
      containerHost.network.mainNetworkInterface = "eth1";
      networking.interfaces.eth1 = {
        ipv4.addresses = lib.mkForce [ ];
        ipv6.addresses = lib.mkForce [ ];
      };
      services.journald.settings.Journal.SystemMaxUse = "64M";
      virtualisation.useNixStoreImage = true;
      nix.enable = false;
      services.caddy.globalConfig = lib.mkForce ''
        local_certs
        skip_install_trust
      '';

      containers.app = lib.mkMerge [
        (guest {
          hostnames."app.test" = 8080;
          services = serve "app" 8080 "app" // serve "unproxied" 8081 "unproxied";
        })
        {
          config.networking.firewall.allowedTCPPorts = [ 8081 ];
        }
      ];
      containers.other = guest {
        hostnames."other.test" = 9090;
        services = serve "other" 9090 "other";
      };
      containers.dev = lib.mkMerge [
        (guest {
          role = "lan";
          hostnames."dev.test" = 3000;
          services = serveOn "127.0.0.1" "proxied" 3000 "dev" // serve "devserver" 4000 "devserver";
        })
        {
          config.networking.dhcpcd.extraConfig = "noarp";
          config.networking.firewall.trustedInterfaces = [ "eth0" ];
        }
      ];
    };

  testScript =
    { nodes, ... }:
    let
      inherit (nodes.host) containers;
    in
    ''
      import shlex

      app, other = "${containers.app.localAddress}", "${containers.other.localAddress}"
      dev = "${containers.dev.extraVeths.ve-dev.localAddress}"

      def in_guest(name, command):
          return host.succeed(f"nixos-container run {name} -- {command}").strip()

      def all_fail(machine, commands):
          lines = ["pids=()", "cmds=()"]
          for command in commands:
              lines.append(f"({command}) >/dev/null 2>&1 & pids+=($!); cmds+=({shlex.quote(command)})")
          lines.append(
              'rc=0; for i in "''${!pids[@]}"; do'
              ' if wait "''${pids[$i]}"; then echo "unexpectedly succeeded: ''${cmds[$i]}" >&2; rc=1; fi;'
              ' done; exit $rc'
          )
          machine.succeed("\n".join(lines))

      def wait_for_guests():
          for name in ["app", "other", "dev"]:
              host.wait_for_unit(f"container@{name}.service")
              host.wait_until_succeeds(f"nixos-container run {name} -- curl -sf http://127.0.0.1:{dict(app=8080, other=9090, dev=3000)[name]}/")

      def https(name, address):
          return f"curl -sfk --max-time 5 --resolve {name}:443:{address} https://{name}/"

      start_all()
      lan.wait_for_unit("dnsmasq.service")
      lan.wait_for_unit("serve-outside.service")
      wait_for_guests()
      host_address = host.succeed("ip -4 -o addr show br-lan | awk '{print $4}' | cut -d/ -f1").strip()

      with subtest("each hostname is served by the host's proxy"):
          for name, body in [("app.test", "app"), ("other.test", "other"), ("dev.test", "dev")]:
              host.wait_until_succeeds(f"systemctl is-active caddy && {https(name, '127.0.0.1')}")
              assert lan.succeed(https(name, host_address)).strip() == body

      with subtest("service guests are not reachable from the LAN, even routed at directly"):
          lan.succeed(f"ip route add 10.250.0.0/16 via {host_address}")
          all_fail(lan, [
              f"curl -sf --connect-timeout 1 --max-time 5 http://{app}:8080/",
              f"curl -sf --connect-timeout 1 --max-time 5 http://{other}:9090/",
              f"curl -sf --connect-timeout 1 --max-time 5 http://{app}:8081/",
          ])

      with subtest("service guests reach the LAN and resolve names through the host's resolver"):
          assert in_guest("app", "curl -sf --max-time 5 http://outside.test/") == "outside"

      with subtest("guests cannot reach each other's services"):
          all_fail(host, [
              f"nixos-container run app -- curl -sf --connect-timeout 1 --max-time 5 http://{other}:9090/",
              f"nixos-container run other -- curl -sf --connect-timeout 1 --max-time 5 http://{app}:8080/",
              f"nixos-container run other -- curl -sf --connect-timeout 1 --max-time 5 http://{app}:8081/",
              f"nixos-container run app -- curl -sf --connect-timeout 1 --max-time 5 http://{dev}:3000/",
          ])

      with subtest("a LAN guest keeps its own address, but its proxied port is host-only"):
          dev_lan = in_guest("dev", "ip -4 -o addr show eth0").split()[3].split("/")[0]
          assert dev_lan.startswith("192.168.1.1"), dev_lan
          assert lan.succeed(f"curl -sf --max-time 5 http://{dev_lan}:4000/").strip() == "devserver"
          lan.succeed(f"ip route add {dev}/32 via {dev_lan}")
          all_fail(lan, [
              f"curl -sf --connect-timeout 1 --max-time 5 http://{dev_lan}:3000/",
              f"curl -sf --connect-timeout 1 --max-time 5 http://{dev}:3000/",
          ])
          assert in_guest("app", f"curl -sf --max-time 5 http://{dev_lan}:4000/") == "devserver"

      with subtest("a LAN guest's proxied port stays off the LAN without its firewall"):
          in_guest("dev", "systemctl stop firewall")
          lan.fail(f"curl -sf --connect-timeout 1 --max-time 5 http://{dev_lan}:3000/")
          lan.fail(f"curl -sf --connect-timeout 1 --max-time 5 http://{dev}:3000/")
          assert lan.succeed(f"curl -sf --max-time 5 http://{dev_lan}:4000/").strip() == "devserver"
          assert lan.succeed(https("dev.test", host_address)).strip() == "dev"
          in_guest("dev", "systemctl start firewall")
    '';
}
