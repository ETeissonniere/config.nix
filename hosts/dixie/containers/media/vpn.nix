# ProtonVPN for qBittorrent only. qBittorrent is bound to wg0, so it has no
# network at all while the tunnel is down, and nothing else in the guest uses it.
{ pkgs, ... }:
let
  address = "10.2.0.2";
  gateway = "10.2.0.1";
  routes = "51820";
in
{
  networking.wg-quick.interfaces.wg0 = {
    address = [ "${address}/32" ];
    privateKeyFile = "/run/secrets/vpn-private-key";
    # The tunnel's default route lives in its own table, reached only from wg0.
    table = routes;
    postUp = ''
      ip rule add oif wg0 lookup ${routes}
      ip rule add from ${address} lookup ${routes}
      ip route add ${gateway} dev wg0
    '';
    preDown = ''
      ip rule del oif wg0 lookup ${routes}
      ip rule del from ${address} lookup ${routes}
    '';
    peers = [
      {
        publicKey = "REPLACE-WITH-PROTONVPN-SERVER-PUBLIC-KEY";
        endpoint = "REPLACE-WITH-PROTONVPN-SERVER:51820";
        allowedIPs = [ "0.0.0.0/0" ];
        persistentKeepalive = 25;
      }
    ];
  };

  # ProtonVPN forwards a port that changes, and only while it is renewed.
  systemd.services.vpn-port-forward = {
    description = "Keep qBittorrent listening on the port the VPN forwards";
    wantedBy = [ "multi-user.target" ];
    after = [
      "wg-quick-wg0.service"
      "qbittorrent.service"
    ];
    path = [
      pkgs.curl
      pkgs.gnused
      pkgs.libnatpmp
    ];
    serviceConfig = {
      DynamicUser = true;
      Restart = "always";
      RestartSec = 30;
    };
    script = ''
      current=
      while true; do
        port=$(natpmpc -g ${gateway} -a 1 0 udp 60 | sed -n 's/^Mapped public port \([0-9]*\) .*/\1/p')
        natpmpc -g ${gateway} -a 1 0 tcp 60 > /dev/null
        [ -n "$port" ]
        if [ "$port" != "$current" ]; then
          curl --fail --silent --show-error --data-urlencode "json={\"listen_port\":$port}" \
            http://127.0.0.1:8080/api/v2/app/setPreferences
          current=$port
        fi
        sleep 45
      done
    '';
  };
}
