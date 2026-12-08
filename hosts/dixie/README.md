# Dixie

Dixie is the NAS: a Ugreen DXP4800 Plus, reachable at `dixie.local` and
`dixie.lan.teiss.org`. It replaces the stock UGOS install known as `gollum`.

It is not installed yet. The disk paths in `configuration.nix` and `storage.nix`
are `REPLACE-WITH-…` placeholders until the hardware survey below is done.

## Apps

Addresses ending in `teiss.org` work at home and over Tailscale. Sign in with
Pocket ID unless noted.

| For | App | Setup |
| --- | --- | --- |
| Files | Finder, or Files on iPhone | Connect to Server: `smb://nas.teiss.org/personal_folder`, with your NAS name and password. In a browser: <https://files.teiss.org> |
| Mac backups | Time Machine | Connect to `smb://nas.teiss.org` once, then add the disk carrying your name in System Settings › General › Time Machine |
| Photos | Immich | Server `https://photos.teiss.org` |
| Films and series | Jellyfin | Server `https://watch.teiss.org`, with your Jellyfin account |
| Books | Any OPDS reader, such as Readest or KOReader | Add the catalog `https://books.teiss.org`, user `books`, shared password. Without an app: open it in Safari, tap a book, then Open in Books |
| Book requests | Browser | <https://book-requests.teiss.org> |
| Code | git | `git clone https://git.teiss.org/<owner>/<repo>.git`, with an access token from Forgejo's settings as the password |
| Alerts | ntfy | Subscribe to `homelab` on the server `https://alerts.teiss.org`. On Android, opening `ntfy://alerts.teiss.org/homelab` does it |

## Storage

| Disk | Layout | Mounted at | Holds |
| --- | --- | --- | --- |
| System SSD | LUKS, unlocked by the TPM | `/persist`, `/nix` | The system, pool keys, age identity |
| Internal SSD | ZFS pool `fast`, encrypted | `/fast/…` | Container state, so the hard drives can sleep |
| Four hard drives | ZFS pool `tank`, raidz1, encrypted | `/tank/…` | Personal folders, Time Machine, media, photos, books |
| External USB SSD | ZFS pool `vault` | not mounted | Raw, still-encrypted copies of selected datasets |

The root filesystem is a tmpfs, as on the other hosts. Secure Boot uses our own
keys.

`tank` is raidz1 to match the capacity of the RAID 5 array it replaces; one
drive can fail. Its drives spin down after 20 idle minutes. Hourly Time Machine
backups wake them while a Mac is at home.

Pools and datasets are declared in `storage.pools` and `storage.datasets`
(`modules/nixos/zfs-storage`):

- `zpool-create <pool>` creates a pool, once, by hand. It generates the pool's
  key in `/persist/zfs` and refuses disks that already hold data. Installing or
  reinstalling the host only formats the system SSD.
- A declared dataset that does not exist is created at boot. Nothing is ever
  destroyed, and properties are only set at creation.
- `snapshots = "hourly"` or `"daily"` turns on sanoid snapshots for a dataset.

Copy `/persist/zfs/*.key` somewhere off the machine. Without a pool's key, the
pool and its copies on the USB SSD cannot be read.

### External SSD

Datasets marked `backup = true` are copied to the USB SSD, with their snapshot
history. The copy runs when the SSD is plugged in and nightly
while it stays connected. The pool is exported after each run, so the SSD can
be unplugged whenever `usb-backup.service` is not running.

### Backups from other hosts

Hosts on ZFS send their datasets to `tank/backups/<host>` every night
(`storage.replication` on the sender, `storage.received` here). They sign in as
`replication` with the keys under `replication` in `lib/keys.nix`. That account
may create datasets and add snapshots, and nothing else: only Dixie deletes
old ones. The copies are encrypted with `tank`'s key.

Chiba has no ZFS and keeps sending its restic backups to `personal_folder`.

### Drive health

- `smartd` watches every drive, runs a short self-test nightly and a long one
  monthly, and skips drives that are asleep.
- Pools are scrubbed monthly, and `zpool-health` fails when a pool is degraded.
  Failed units show in the login banner and raise an alert.

## Shares

| Share | Path | Who |
| --- | --- | --- |
| `personal_folder` | `/tank/personal/<person>` | Each person sees their own folder |
| `Eliott's Time Machine` | `/tank/timemachine/eliott` | Eliott |
| `Blaire's Time Machine` | `/tank/timemachine/blaire` | Blaire |

Share and account names match the Ugreen NAS, so the Macs and the restic
repositories of the other hosts keep their settings. SMB passwords come from
`secrets/shared/personal-nas-password.age` and `secrets/dixie/blaire-nas-password.age`.

## Services

Each stack runs in its own NixOS container, with its state on `fast` and its
bulk data on `tank`. Addresses name the role, not the product.

| Address | Container | App | Sign-in |
| --- | --- | --- | --- |
| `watch.teiss.org` | `watch` | Jellyfin | Jellyfin accounts |
| `photos.teiss.org` | `photos` | Immich | Pocket ID, set in Immich |
| `books.teiss.org` | `books` | dir2opds | One shared password |
| `git.teiss.org` | `git` | Forgejo, mirroring GitHub | Pocket ID |
| `files.teiss.org` | `files` | File Browser, one per person | Gate, group `B&E` |
| `tv.teiss.org` | `media` | Sonarr | Gate, group `B&E` |
| `movies.teiss.org` | `media` | Radarr | Gate, group `B&E` |
| `indexers.teiss.org` | `media` | Prowlarr | Gate, group `B&E` |
| `subtitles.teiss.org` | `media` | Bazarr | Gate, group `B&E` |
| `book-requests.teiss.org` | `media` | Shelfmark | Gate, group `B&E` |
| `downloads.teiss.org` | `media` | qBittorrent, over the VPN | Gate, group `homelab-admins` |

The gate (`sso.nix`) is one oauth2-proxy that Caddy consults before serving an
app with no sign-in of its own. It uses a single Pocket ID client whose
callback URLs are `https://<address>/oauth2/callback` for each gated address.

`files.teiss.org` shows each person their own `personal_folder`. It matches the
Pocket ID username against the names in `people.nix`.

Git is served over HTTPS only. `git-mirror` runs every six hours and mirrors
every repository the GitHub token's account owns, can access through an
organization, or has starred. Each lands under its owner's name, and Forgejo
keeps it current.

Shelfmark files each download into `/tank/books` as `Author/Title (Year)`.
`books.teiss.org` lists that folder as an OPDS catalog for reader apps, and as
a plain page in a browser. It keeps no state: titles and covers come from the
files, and reading progress stays in each app. Reader apps cannot sign in
through Pocket ID, so the catalog asks for the user `books` and one shared
password.

### Secrets

Add these under `secrets/dixie/` once the host has its age recipient. Until
then the services that need them fail to start.

| Secret | Content |
| --- | --- |
| `caddy-environment` | `CF_API_TOKEN`, `ACME_EMAIL`, and `BOOKS_PASSWORD_HASH` from `caddy hash-password`. Caddy serves nothing while one is missing |
| `sso-environment` | `OAUTH2_PROXY_CLIENT_ID`, `OAUTH2_PROXY_CLIENT_SECRET`, `OAUTH2_PROXY_COOKIE_SECRET` |
| `blaire-nas-password` | Blaire's SMB password |
| `vpn-private-key` | WireGuard private key from ProtonVPN |
| `sonarr-api-key`, `radarr-api-key` | The keys the apps already use, for Recyclarr |
| `shelfmark-environment` | `PROWLARR_API_KEY`, `AA_MIRROR_URLS` |
| `github-token` | GitHub token with `repo` and `read:org` |
| `forgejo-mirror-token` | Forgejo token that can create repositories and organizations |
| `forgejo-sso-environment` | `CLIENT_ID`, `CLIENT_SECRET` of Forgejo's Pocket ID client |
| `cache-signing-key` | Secret key from `nix-store --generate-binary-cache-key cache.teiss.org-1` |
| `grafana-secret-key` | Any long random string |

The VPN server's public key and endpoint in `containers/media/vpn.nix`, and the
LAN interface in `configuration.nix`, are placeholders too.

## Builds

Dixie is always on, which straylight is not, so it prepares builds rather than
racing straylight to run them:

- `nightly-builds` builds the system of every NixOS host, from `master` and
  from each open `automation/update-*` branch. Chiba's is built under
  emulation. It only builds: deploying is still `just deploy`.
- The results are served as a binary cache at `cache.teiss.org`, signed with
  `secrets/dixie/cache-signing-key`.
- The Macs' builder keys may build here over SSH, as on straylight.

Builds run at idle priority. Compiling straylight's CUDA packages on this CPU
takes a while; a failed or unfinished night shows as a failed unit.

After the install, two things need values that do not exist yet: the cache's
public key in `modules/common/nix.nix`, so hosts substitute from it, and
Dixie's SSH host key in `lib/keys.nix`, so the Macs can list it as a builder.

## Monitoring

Every server runs a node exporter. Prometheus on Dixie scrapes them, along
with Dixie's own SMART and ZFS exporters, and keeps 90 days.

- `metrics.teiss.org` is Grafana, behind the gate for `homelab-admins`. Only
  the Prometheus data source is declared; dashboards are made in Grafana.
- `alerts.teiss.org` is ntfy. Subscribe a phone to the `homelab` topic there,
  on the LAN or over Tailscale.

Alerts fire when a host other than straylight is unreachable, any systemd unit
has failed, a filesystem is over 90% full, a pool is not online, or a drive
fails its health check, reallocates sectors or runs hot. The failed-unit alert
is what reports a broken backup, replication, nightly build or USB copy.

Nothing watches Dixie itself: if it is down, no alert is sent.

## Migration from UGOS

The same machine is reinstalled, so the data on its drives has to leave and
come back.

### 1. Survey (read-only, over SSH on UGOS)

```sh
lsblk -o NAME,SIZE,MODEL,SERIAL,TRAN; ls -l /dev/disk/by-id
cat /proc/mdstat; df -h; free -g; ip -br link; ls /sys/class/tpm
```

Fill in the `REPLACE-WITH-…` disk paths from this. Note the used space per
volume: it decides where the data can wait.

In the firmware setup, check that Secure Boot can be put in setup mode and that
a TPM is offered. Without a TPM, the system SSD needs another way to unlock at
boot before this host can run unattended.

### 2. Copy everything off

Stop the Docker stacks first, and dump the Immich database.

| Data | Where it is now | Notes |
| --- | --- | --- |
| Personal folders | RAID volume | Includes the restic repositories of chiba and straylight |
| Photo library | RAID volume | Irreplaceable |
| Books | RAID volume | |
| App data and databases | Internal SSD | The whole `homelab` checkout |
| Media | RAID volume | Can be downloaded again if space is short |
| Time Machine | RAID volume | Starting fresh is simpler than copying sparse bundles |

Keep two copies of what is irreplaceable: one on the external SSD, one on
straylight's data disk. Straylight's own move to ZFS has to wait until that
copy is no longer needed. Verify both (`rsync --checksum --dry-run`) before
continuing.

Image the UGOS system SSD to a file as well. Writing it back is the way to
return to UGOS.

### 3. Install

1. Boot a NixOS installer, write the disk password to `/tmp/dixie-disk-password`
   and run `just install dixie <user@address>`. This erases the system SSD only.
2. Enroll the Secure Boot keys and the TPM, as on straylight.
3. Create `/persist/agenix/dixie.key`, add its recipient under
   `secrets/recipients/`, add the secrets and rekey.
4. Wipe the old signatures from the internal SSD and the hard drives
   (`wipefs -a`), then run `zpool-create fast` and `zpool-create tank`.
   This is the point of no return for the data on them.
5. Save the keys in `/persist/zfs`, then reboot. The datasets are created and mounted.

### 4. Copy everything back

Restore into the datasets with `rsync`, as the owning user. Check the result
before reusing the external SSD: `zpool-create vault` erases the copy it holds,
after `wipefs -a`.

### 5. Bring the services back

Create the Pocket ID clients first: the gate's, with one callback per gated
address, and Forgejo's (`https://git.teiss.org/user/oauth2/pocket-id/callback`).
Point Immich's existing client at the new address.

| Service | What to restore | Where |
| --- | --- | --- |
| Sonarr, Radarr, Prowlarr, Bazarr, qBittorrent | Each app's `media/data/<app>` folder | `/fast/media/var/lib/<app>`; Sonarr and Radarr keep theirs in `.config/NzbDrone` and `.config/Radarr` |
| Media | `media/media` | `/tank/media`, group ID 2100, group-writable |
| Jellyfin | `media/data/jellyfin` | `/fast/watch/var/lib/jellyfin` |
| Immich | The database dump, then `photos/library` | The `immich` database; `/tank/photos` |
| Immich thumbnails and transcodes | `photos/thumbs`, `photos/encoded-video` | `/fast/photos/data/` |
| Books | `books/books` | `/tank/books`, group ID 2100, group-writable |
| Forgejo | Nothing | See below |

Paths inside the apps are unchanged (`/media/…`, `/data`),
so their databases stay valid. In Sonarr and Radarr, the download client moves
from `gluetun` to `localhost`; in Prowlarr, both apps move to `localhost`.

Forgejo starts empty. It only adopts the database of Gitea 1.22 or older (to
confirm against the running version), and almost everything in Gitea is a
mirror that `git-mirror` recreates:

1. Sign in once, create the mirror token, and add it as `forgejo-mirror-token`.
2. Start `git-mirror.service` in the `git` container.
3. Push any repository that only ever lived in Gitea with `git push --mirror`.

Mirrors used to sit under `gh-<owner>`; they now sit under `<owner>`.

Grimmory's database, with its shelves and reading progress, is not carried
over: the catalog shows whatever is in `/tank/books`.

### 6. Switch the names over

Deploy chiba once Dixie serves. From then on the old addresses
(`immich.teiss.org`, `gitea.teiss.org`, …) redirect to the new ones, and
`nas.teiss.org` is Dixie: SMB and Time Machine there, and a redirect to
`files.teiss.org` in a browser.

- The Macs keep their settings. Time Machine starts a new backup on the share
  of the same name unless the old sparse bundle was copied back.
- The Immich and Jellyfin apps do not follow redirects; enter the new address
  in each.
- Chiba and straylight resume their restic backups into `personal_folder`.
