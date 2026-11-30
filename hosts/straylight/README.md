# Straylight

Ryzen 9 9900X / RTX 4080 SUPER host, reachable at `straylight.local` via DHCP
and mDNS, and at `straylight.lan.teiss.org` through Chiba's CoreDNS.

Straylight is the main lab compute server for experiments and
isolated work and personal environments. It also serves as a remote Nix builder
for our Macs.

It has two SSDs, with the larger one holding AI models and other
data. Secure Boot uses our own keys, with TPM-backed disk decryption :smile:!

## Containers

Containers use native NixOS containers. Manage them through systemd, for example
`sudo systemctl restart container@slopcannon`.
Deploy a guest alone with `just deploy slopcannon`; roll it back with
`sudo nix-env -p /nix/var/nix/profiles/per-container/slopcannon/system --rollback`
followed by `sudo systemctl reload container@slopcannon`. Check what a guest
runs with `sudo nixos-container run slopcannon -- readlink /run/current-system`.

Do not deploy from inside `slopcannon` when the change restarts it (a change
to its shell in `default.nix`, or a GPU driver bump): the deploy loses its own
connection, and that does not prove the rollback finished. The same holds for
a guest deploy that restarts the service the deploy runs in, such as T3 Code.
`straylight.lan.teiss.org` resolves through Chiba's CoreDNS; add
`--hostname straylight.local` when Chiba is down.


The host's Caddy terminates TLS for every guest hostname (`network.hostnames` in each
guest's `default.nix`), and Chiba's CoreDNS points those names at `straylight.local`.
Service guests sit on private links to the host and reach the LAN through its NAT.

| Service | Purpose | Access and storage | Startup |
| --- | --- | --- | --- |
| `container@slopcannon` | Remote development in a native NixOS container. | Own LAN address and mDNS name: `ssh slopcannon.local`, or `ssh slopcannon.lan.teiss.org` over Tailscale. T3 Code at `t3.teiss.org`, through Straylight's Caddy. Home, SSH host keys, and credentials persist under `/data/slopcannon`. | Automatic |
| `container@slopkiddy` | Local AI: Open WebUI, llama.cpp, and stable-diffusion.cpp, signed in through Pocket ID. | Only through Straylight's Caddy, at `openwebui.teiss.org`; no LAN address of its own. State and manually downloaded models persist under `/data/slopkiddy`. | Automatic |
