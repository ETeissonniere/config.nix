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

| Service | Purpose | Access and storage | Startup |
| --- | --- | --- | --- |
| `container@slopcannon` | Remote development in a native NixOS container. | Own LAN address and mDNS name: `ssh slopcannon.local`, or `ssh slopcannon.lan.teiss.org` over Tailscale. T3 Code at `t3.teiss.org`, through Straylight's Caddy. Home, SSH host keys, and credentials persist under `/data/slopcannon`. | Automatic |
| `container@slopkiddy` | Local AI: Open WebUI, llama.cpp, and stable-diffusion.cpp, signed in through Pocket ID. | Only through Straylight's Caddy, at `openwebui.teiss.org`; no LAN address of its own. State persists under `/data/slopkiddy`; manually downloaded models live in `/data/models`, owned by the admin user and mounted read-only. | Automatic |

## Storage and backups

The data disk holds the ZFS pool `data`, inside the same TPM-unlocked LUKS
container as before. Each container's state and the models are datasets
(`modules/nixos/zfs-storage`).

| Dataset | Snapshots | Leaves the machine as |
| --- | --- | --- |
| `data/slopcannon` | Hourly | The restic backup of the folders named in its `backup.subpaths` |
| `data/slopkiddy` | Hourly | A nightly copy of the whole dataset on Dixie, under `tank/backups/straylight` |
| `data/models` | None | Nothing |

Straylight can add snapshots to its copies on Dixie but cannot delete them;
Dixie prunes them. slopcannon stays on restic because its backup deliberately
leaves out credentials and bulky caches, which a whole-dataset copy cannot.

### Moving the data disk to ZFS

This is a one-time step. The system disk is untouched, so nothing is reinstalled.

1. Stop the containers and copy `/data` to another machine.
2. Deploy with `just deploy straylight --boot` and reboot. The containers stay
   down, because their datasets do not exist yet.
3. Run `wipefs -a /dev/mapper/cryptdata`, then `zpool-create data`, and reboot.
4. Copy each container's folder back into `/data`, then start the containers.
5. Put the contents of `/var/lib/syncoid/id_ed25519.pub` in `lib/keys.nix` as
   `replication.straylight` and deploy Dixie.
