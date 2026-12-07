# Dixie

Dixie is the NAS: a Ugreen DXP4800 Plus, reachable at `dixie.local` and
`dixie.lan.teiss.org`. It replaces the stock UGOS install known as `gollum`.

It is not installed yet. The disk paths in `disko.nix`, `storage.nix` and
`usb-backup.nix` are `REPLACE-WITH-…` placeholders until the hardware survey
below is done.

## Storage

| Disk | Layout | Mounted at | Holds |
| --- | --- | --- | --- |
| System SSD | LUKS, unlocked by the TPM | `/persist`, `/nix` | The system, pool keys, age identity |
| Internal SSD | ZFS pool `fast`, encrypted | `/fast/…` | App state, so the hard drives can sleep |
| Four hard drives | ZFS pool `tank`, raidz1, encrypted | `/tank/…` | Personal folders, Time Machine, bulk data |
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

`services.usb-backup.datasets` lists the datasets copied to the USB SSD, with
their snapshot history. The copy runs when the SSD is plugged in and nightly
while it stays connected. The pool is exported after each run, so the SSD can
be unplugged whenever `usb-backup.service` is not running.

### Drive health

- `smartd` watches every drive, runs a short self-test nightly and a long one
  monthly, and skips drives that are asleep.
- Pools are scrubbed monthly, and `zpool-health` fails when a pool is degraded.
  Failed units show in the login banner.

## Shares

| Share | Path | Who |
| --- | --- | --- |
| `personal_folder` | `/tank/personal/<person>` | Each person sees their own folder |
| `Eliott's Time Machine` | `/tank/timemachine/eliott` | Eliott |
| `Blaire's Time Machine` | `/tank/timemachine/blaire` | Blaire |

Share and account names match the Ugreen NAS, so the Macs and the restic
repositories of the other hosts keep their settings. SMB passwords come from
`secrets/shared/personal-nas-password.age` and `secrets/dixie/blaire-nas-password.age`.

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

Stop the Docker stacks first, and dump the Immich and Grimmory databases.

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
