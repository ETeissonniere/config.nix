{ pkgs, ... }:
let
  inherit (import ../lib/crypto.nix) ssh;
in
pkgs.testers.runNixOSTest {
  name = "ssh-post-quantum-kex";
  globalTimeout = 300;

  nodes.server = {
    imports = [
      ../modules/common/me.nix
      ../modules/nixos/ssh-server
    ];
    me.sshKeys = [ ];
    users.users.eliottteissonniere.isNormalUser = true;
  };

  nodes.client = { };

  testScript = ''
    start_all()
    server.wait_for_unit("sshd.service")
    client.wait_until_succeeds("ping -c 1 server")
    client.succeed('ssh-keygen -q -t ed25519 -N "" -f /root/.ssh/id_ed25519')
    server.succeed(
        "install -d -m 700 -o eliottteissonniere /home/eliottteissonniere/.ssh",
        "install -m 600 -o eliottteissonniere /dev/stdin /home/eliottteissonniere/.ssh/authorized_keys"
        f" <<< '{client.succeed('cat /root/.ssh/id_ed25519.pub').strip()}'",
    )

    ssh = "ssh -n -o BatchMode=yes -o StrictHostKeyChecking=no eliottteissonniere@server"

    for kex in ${builtins.toJSON ssh.kexAlgorithms}:
        with subtest(f"a client offering {kex} connects"):
            client.succeed(f"{ssh} -o KexAlgorithms={kex} true")

    with subtest("a client with default settings connects"):
        client.succeed(f"{ssh} true")

    with subtest("the server proves its identity with the hybrid post-quantum host key"):
        client.succeed(f"{ssh} -o UserKnownHostsFile=/dev/null -o HostKeyAlgorithms=ssh-mldsa44-ed25519 true")

    with subtest("a client offering only a 128-bit cipher is refused"):
        error = client.fail(f"{ssh} -o Ciphers=aes128-ctr,aes128-gcm@openssh.com true 2>&1")
        assert "no matching cipher" in error, error

    with subtest("a client offering only classical key exchange is refused"):
        classical = "curve25519-sha256,curve25519-sha256@libssh.org,ecdh-sha2-nistp256,diffie-hellman-group-exchange-sha256,diffie-hellman-group14-sha256"
        error = client.fail(f"{ssh} -o KexAlgorithms={classical} true 2>&1")
        assert "no matching key exchange method" in error, error
  '';
}
