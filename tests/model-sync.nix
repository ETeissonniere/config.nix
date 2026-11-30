{ pkgs }:
let
  hub = "http://localhost:8000";
  model = "model weights";
  vae = "vae weights";
  sha256 = builtins.hashString "sha256";
in
pkgs.testers.runNixOSTest {
  name = "model-sync";

  nodes.machine = {
    imports = [ ../modules/nixos/model-sync ];

    services.model-sync = {
      enable = true;
      # Like the real host: model files below a private directory that only grants traversal.
      directory = "/state/models";
      files = {
        "text/model/model.gguf" = {
          url = "${hub}/model.gguf";
          sha256 = sha256 model;
        };
        "images/vae/vae.safetensors" = {
          url = "${hub}/vae.safetensors";
          sha256 = sha256 vae;
        };
        "text/kept/kept.gguf" = { };
      };
    };
    # Switching to this is a deploy that enables pruning.
    specialisation.prune.configuration.services.model-sync.prune = true;

    users.users.owner.isNormalUser = true;
    systemd.tmpfiles.rules = [
      "d /state 0700 root root -"
      # Without an explicit mask, rerunning tmpfiles leaves the 0700 mode masking these entries.
      "a+ /state - - - - u:owner:--x,u:model-sync:--x,m::--x"
    ];

    # Serves /srv/hub with Range support; /srv/mode makes it fail like a broken or flaky hub.
    systemd.services.stub-hub.script = ''
      exec ${pkgs.python3.interpreter} ${pkgs.writeText "stub-hub.py" ''
        import http.server
        import pathlib


        class Hub(http.server.BaseHTTPRequestHandler):
            def do_GET(self):
                body = pathlib.Path("/srv/hub", self.path.lstrip("/")).read_bytes()
                mode = pathlib.Path("/srv/mode").read_text().strip()
                if mode == "corrupt":
                    body = body.upper()
                start = int(self.headers.get("Range", "bytes=0-")[6:].rstrip("-"))
                self.send_response(206 if start else 200)
                if start:
                    self.send_header("Content-Range", f"bytes {start}-{len(body) - 1}/{len(body)}")
                self.send_header("Content-Length", str(len(body) - start))
                self.end_headers()
                self.wfile.write(body[start:len(body) // 2] if mode == "truncate" else body[start:])


        http.server.HTTPServer(("127.0.0.1", 8000), Hub).serve_forever()
      ''}
    '';
  };

  testScript = ''
    import shlex

    root = "/state/models"
    model = f"{root}/text/model/model.gguf"
    vae = f"{root}/images/vae/vae.safetensors"
    kept = f"{root}/text/kept/kept.gguf"
    old = f"{root}/text/old/old.gguf"
    link = f"{root}/images/escape"
    incomplete = "75"


    def wait_for_sync():
        machine.wait_until_fails("systemctl is-active --quiet model-sync")
        machine.succeed("test \"$(systemctl show -P ActiveState model-sync)\" = inactive")
        return machine.succeed("systemctl show -P ExecMainStatus model-sync").strip()


    def sync(expected_status):
        machine.succeed("systemctl start model-sync")
        status = wait_for_sync()
        assert status == expected_status, f"sync exited with {status}"


    def write(path, content):
        machine.succeed(f"umask 022 && mkdir -p $(dirname {path}) && printf %s {shlex.quote(content)} > {path}")


    def assert_untouched():
        machine.succeed(f"test -f {old} && test -L {link} && test -f {kept}")
        machine.succeed(f"test \"$(cat {vae})\" = 'stale vae'")


    machine.wait_for_unit("multi-user.target")
    with subtest("a sync that cannot finish at boot does not fail the unit"):
        assert wait_for_sync() == incomplete

    machine.succeed("mkdir -p /srv/hub && printf ok > /srv/mode")
    write("/srv/hub/model.gguf", "${model}")
    write("/srv/hub/vae.safetensors", "${vae}")
    # Files left by manual management: owned by another user, one declared but outdated.
    write(kept, "kept by hand")
    write(old, "no longer declared")
    write(vae, "stale vae")
    machine.succeed(f"ln -s /etc {link} && chown -R owner {root}/text {root}/images")
    machine.succeed("systemd-tmpfiles --create")

    with subtest("a dry run reports the plan without changing anything"):
        plan = machine.succeed("su -l owner -c 'model-sync --dry-run'")
        for line in [
            "download: text/model/model.gguf",
            "replace once pruning is enabled (content differs from the declared sha256): images/vae/vae.safetensors",
            "delete once pruning is enabled (not declared): images/escape",
            "delete once pruning is enabled (not declared): text/old",
        ]:
            assert line in plan, plan
        assert_untouched()
        machine.fail(f"test -e {model}")

    with subtest("an offline sync changes nothing"):
        sync(incomplete)
        assert_untouched()
        machine.fail(f"test -e {model}")

    machine.succeed("systemctl start stub-hub")
    machine.wait_for_open_port(8000)

    with subtest("a corrupt download never reaches the final path"):
        machine.succeed("printf corrupt > /srv/mode")
        sync(incomplete)
        machine.fail(f"test -e {model}")
        machine.fail(f"find {root} -name '*.part' | grep .")

    with subtest("a truncated download stays partial"):
        machine.succeed("printf truncate > /srv/mode")
        sync(incomplete)
        machine.fail(f"test -e {model}")
        machine.succeed(f"find {root} -name '*.part' | grep .")

    with subtest("without pruning, missing files are fetched and nothing is deleted or replaced"):
        machine.succeed("printf ok > /srv/mode")
        # Still incomplete: the outdated file is reported, not replaced.
        sync(incomplete)
        machine.succeed(f"test \"$(su -l owner -c 'cat {model}')\" = '${model}'")
        assert_untouched()
        machine.fail(f"find {root} -name '*.part' | grep .")

    with subtest("a deploy that enables pruning reruns the sync, which replaces and prunes"):
        before = machine.succeed("systemctl show -P InvocationID model-sync")
        machine.succeed("/run/current-system/specialisation/prune/bin/switch-to-configuration test")
        assert wait_for_sync() == "0"
        assert machine.succeed("systemctl show -P InvocationID model-sync") != before
        machine.succeed(f"test \"$(cat {vae})\" = '${vae}' && test -f {kept} && test -f {model}")
        machine.fail(f"test -e {root}/text/old || test -e {link}")
        machine.succeed("test -d /etc/ssl")

    with subtest("a missing file without a source blocks pruning, and files the sync cannot delete stay"):
        machine.succeed(f"mv {kept} /root/kept")
        write(old, "no longer declared")
        sync(incomplete)
        machine.succeed(f"test -f {old}")
        machine.succeed(f"mv /root/kept {kept}")
        # Left by root after tmpfiles last adopted the directory, so the sync cannot delete it.
        sync(incomplete)
        machine.succeed(f"test -f {old}")
        machine.succeed("systemd-tmpfiles --create")
        sync("0")
        machine.fail(f"test -e {old}")

    with subtest("an up-to-date directory needs no download"):
        machine.succeed("systemctl stop stub-hub")
        sync("0")
        machine.succeed("journalctl -o cat _SYSTEMD_INVOCATION_ID=$(systemctl show -P InvocationID model-sync) | grep -x 'nothing to download, replace or delete'")
  '';
}
