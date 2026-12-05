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

Deploying Straylight restarts a container whose host-side definition changed,
which a package update alone can cause. `slopcannon` is the exception:
restarting it would end long-lived agent sessions, so changes to its mounts,
devices, limits, or secrets wait for a manual restart.

| Service | Purpose | Access and storage | Startup |
| --- | --- | --- | --- |
| `container@slopcannon` | Remote development in a native NixOS container. | Own LAN address and mDNS name: `ssh slopcannon.local`, or `ssh slopcannon.lan.teiss.org` over Tailscale. T3 Code at `t3.teiss.org`, through Straylight's Caddy. Home, SSH host keys, and credentials persist under `/data/slopcannon`. | Automatic |
| `container@slopkiddy` | Local AI: Open WebUI, llama.cpp, and stable-diffusion.cpp, signed in through Pocket ID. | Only through Straylight's Caddy, at `openwebui.teiss.org`; no LAN address of its own. State persists under `/data/slopkiddy`; manually downloaded models live in `/data/models`, owned by the admin user and mounted read-only. | Automatic |
