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
| Drive health | Browser | <https://disks.teiss.org>, for the `homelab-admins` group |
| Pool and backup status | Browser | <https://status.teiss.org>, for the `homelab-admins` group |

## Storage

| Disk | Layout | Mounted at | Holds |
| --- | --- | --- | --- |
| System SSD | LUKS, unlocked by the TPM | `/persist`, `/nix` | The system, pool keys, age identity |
| Internal SSD | ZFS pool `fast`, encrypted | `/fast/…` | Container state, so the hard drives can sleep |
| Four hard drives | ZFS pool `tank`, raidz1, encrypted | `/tank/…` | Personal folders, Time Machine, media, photos, books |
| External USB SSD | ZFS pool `vault` | not mounted | Raw, still-encrypted copies of selected datasets |

`tank` is raidz1 to match the capacity of the RAID 5 array it replaces; one
drive can fail. Its drives spin down after 20 idle minutes. Hourly Time Machine
backups wake them while a Mac is at home.

Pools are created once, by hand, during the install below. Installing or
reinstalling the host only formats the system SSD.

Copy `/persist/zfs/*.key` somewhere off the machine. Without a pool's key, the
pool and its copies on the USB SSD cannot be read.

Datasets marked `backup = true` are copied to the USB SSD when it is plugged in,
and nightly while it stays connected. It can be unplugged whenever
`usb-backup.service` is not running.

Hosts on ZFS send their datasets to `tank/backups/<host>` every night, with the
keys under `replication` in `lib/keys.nix`. Chiba has no ZFS and keeps sending
its restic backups to `personal_folder`.

### Checking drive health

```sh
zpool status                 # pool state, errors and the last scrub
sudo smartctl -H -A <disk>   # one drive's verdict and counters
systemctl --failed           # also shown at login
```

`smartd` runs a short self-test nightly and a long one monthly, pools are
scrubbed monthly, and `zpool-health` fails within the hour when a pool degrades.

Share and account names match the Ugreen NAS, so the Macs and the restic
repositories of the other hosts keep their settings. SMB passwords come from
`secrets/shared/personal-nas-password.age` and `secrets/dixie/b-nas-password.age`.

## Secrets

Add these under `secrets/dixie/` once the host has its age recipient. Until
then the services that need them fail to start.

| Secret | Content |
| --- | --- |
| `caddy-environment` | `CF_API_TOKEN`, `ACME_EMAIL`, and `BOOKS_PASSWORD_HASH` from `caddy hash-password`. Caddy serves nothing while one is missing |
| `sso-environment` | `OAUTH2_PROXY_CLIENT_ID`, `OAUTH2_PROXY_CLIENT_SECRET`, `OAUTH2_PROXY_COOKIE_SECRET` |
| `b-nas-password` | The second person's SMB password |
| `samba-username-map` | `b = <the name they sign in with>`, so their Mac keeps its saved login |
| `vpn-private-key` | WireGuard private key from ProtonVPN |
| `sonarr-api-key`, `radarr-api-key` | The keys the apps already use, for Recyclarr |
| `shelfmark-environment` | `PROWLARR_API_KEY`, `AA_MIRROR_URLS` |
| `github-token` | GitHub token with `repo` and `read:org` |
| `forgejo-mirror-token` | Forgejo token that can create repositories and organizations |
| `forgejo-sso-environment` | `CLIENT_ID`, `CLIENT_SECRET` of Forgejo's Pocket ID client |
| `files-environment` | `USERNAME_B=<their Pocket ID username>`, which opens their folder at `files.teiss.org` |

The VPN server's public key and endpoint in `containers/media/vpn.nix`, and the
LAN interface in `configuration.nix`, are placeholders too.

## Migration from UGOS

The same machine is reinstalled, so the data on its drives has to leave and
come back.

### 1. Survey (read-only, over SSH on UGOS)

```sh
lsblk -o NAME,SIZE,MODEL,SERIAL,TRAN; ls -l /dev/disk/by-id
cat /proc/mdstat; df -h; free -g; ip -br link
```

Fill in the `REPLACE-WITH-…` disk paths from this. Note the used space per
volume: it decides where the data can wait.

In the firmware setup (Ctrl+F2 at power-on, Ctrl+F1 unlocks the advanced menus),
check that Secure Boot has a key management page that can delete the keys or
reset to setup mode. Without it the `secure-boot` module cannot enrol its keys
and has to go. The TPM is there: UGOS shows a version 2 device.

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
straylight's data disk. Verify both (`rsync --checksum --dry-run`) before
continuing.

Image the UGOS system SSD to a file as well. Writing it back is the way to
return to UGOS.

### 3. Install

Before anything else, disable the watchdog in the firmware setup, under Advanced
("Watchdog" or "Hardware Monitor"). Left on, it reboots any system other than
UGOS every few minutes.

1. Boot a NixOS installer, write the disk password to `/tmp/dixie-disk-password`
   and run `just install dixie <user@address>`. This erases the system SSD only.
2. Enroll the Secure Boot keys and the TPM, as on straylight.
3. Create `/persist/agenix/dixie.key`, add its recipient under
   `secrets/recipients/`, add the secrets and rekey.
4. Wipe the old signatures from the internal SSD and the hard drives
   (`wipefs -a`), then create the pools. This is the point of no return for the
   data on them.

   ```sh
   create() {
     pool=$1; shift
     install -d -m 0700 /persist/zfs
     (umask 077; head -c 32 /dev/urandom > "/persist/zfs/$pool.key")
     zpool create -o ashift=12 -o autotrim=on -O mountpoint=none \
       -O compression=zstd -O atime=off -O xattr=sa -O acltype=posixacl \
       -O dnodesize=auto -O encryption=aes-256-gcm -O keyformat=raw \
       -O keylocation="file:///persist/zfs/$pool.key" "$pool" "$@"
   }
   create fast <internal SSD>
   create tank raidz1 <hard drive 1> <hard drive 2> <hard drive 3> <hard drive 4>
   ```

5. Save the keys in `/persist/zfs`, then reboot. The datasets are created and mounted.
6. Nothing on this host controls the fan yet, and UGOS exposes no fan settings
   to copy. Run `sudo modprobe it87 ignore_resource_conflict=1` and
   `ls /sys/class/hwmon/hwmon*/pwm*`: if a `pwm` file appears, `hardware.fancontrol`
   can drive it. Until then, watch the drive temperatures (`smartctl -A`) while
   copying back.

### 4. Copy everything back

Restore into the datasets with `rsync`, as the owning user. Check the result
before reusing the external SSD, because this erases the copy it holds:

```sh
wipefs -a <USB SSD>
zpool create -o ashift=12 -o autotrim=on -O mountpoint=none -O compression=zstd vault <USB SSD>
zpool export vault
```

### 5. Bring the services back

Create the Pocket ID clients first: the gate's, with one callback per gated
address (`https://<address>/oauth2/callback`), and Forgejo's (`https://git.teiss.org/user/oauth2/pocket-id/callback`).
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
