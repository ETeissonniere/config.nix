{ pkgs, ... }:
let
  inherit (import ../lib/crypto.nix) ssh;
in
pkgs.testers.runNixOSTest {
  name = "ssh-post-quantum-kex";
  globalTimeout = 300;
  defaults.virtualisation.memorySize = 512;

  nodes.server = {
    imports = [
      ../modules/common/me.nix
      ../modules/nixos/ssh-server
    ];
    me.sshKeys = [ ];
    users.users.eliottteissonniere.isNormalUser = true;
  };

  testScript = ''
    server.start()
    server.wait_for_unit("sshd.service")
    server.succeed(
        'ssh-keygen -q -t ed25519 -N "" -f /root/.ssh/id_ed25519',
        "install -d -m 700 -o eliottteissonniere /home/eliottteissonniere/.ssh",
        "install -m 600 -o eliottteissonniere /root/.ssh/id_ed25519.pub /home/eliottteissonniere/.ssh/authorized_keys",
    )

    ssh = "ssh -n -o BatchMode=yes -o StrictHostKeyChecking=no eliottteissonniere@127.0.0.1"

    for kex in ${builtins.toJSON ssh.kexAlgorithms}:
        with subtest(f"a client offering {kex} connects"):
            server.succeed(f"{ssh} -o KexAlgorithms={kex} true")

    with subtest("a client with default settings connects"):
        server.succeed(f"{ssh} true")

    with subtest("the server proves its identity with the hybrid post-quantum host key"):
        server.succeed(f"{ssh} -o UserKnownHostsFile=/dev/null -o HostKeyAlgorithms=ssh-mldsa44-ed25519 true")

    with subtest("a client offering only a 128-bit cipher is refused"):
        error = server.fail(f"{ssh} -o Ciphers=aes128-ctr,aes128-gcm@openssh.com true 2>&1")
        assert "no matching cipher" in error, error

    with subtest("a client offering only classical key exchange is refused"):
        classical = "curve25519-sha256,curve25519-sha256@libssh.org,ecdh-sha2-nistp256,diffie-hellman-group-exchange-sha256,diffie-hellman-group14-sha256"
        error = server.fail(f"{ssh} -o KexAlgorithms={classical} true 2>&1")
        assert "no matching key exchange method" in error, error
  '';
}
