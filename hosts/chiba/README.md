# Chiba

Chiba is a small network auxiliary host. It runs CoreDNS (plain DNS, plus DNS-over-TLS on port 853 and DNS-over-HTTPS, both as `dns.teiss.org`), Tailscale, Pocket ID, and Fogline in separate containers, with Caddy on the host
terminating TLS for `auth.teiss.org`.

> Note that Apple devices don't discover the encrypted DNS listeners on their own, since that needs a certificate for chiba's private IP, which no public CA issues. They keep using plain DNS on the LAN unless given a DNS settings profile.

It uses a static IP (handy for DNS) unlike our other hosts. Additionally, it runs on a relatively RAM limited
Raspberry Pi 5 (2Gb RAM only). As a result, we had to tune our configuration to keep usage low.

Following our `straylight` config, every service like CoreDNS or Tailscale are running within their own containers
with limited persistence. Additionally, this host does follow our immutable configuration, with a `tmpfs` for the
root partition, which has the nice benefit of helping preserve the SD Card.

## Deploying

Chiba's guests carry the LAN's DNS (`coredns`) and the Tailscale subnet route
(`tailscale`), and `chiba.lan.teiss.org` itself resolves through that CoreDNS.
Deploy Chiba and every guest on it from the LAN by its mDNS name, never through
Tailscale or a `*.teiss.org` name, so the deploy does not depend on what it changes:

```fish
just deploy chiba --hostname chiba.local
just deploy coredns --hostname chiba.local
```

deploy-rs rolls back when activation fails (a guest switch or unit fails, or
the guest does not end up on the deployed system) and when its confirmation
does not reach Chiba in time. Confirmation only proves SSH to the host works:
a guest that switches cleanly but serves broken DNS stays deployed. A dropped
deploy connection does not prove the rollback finished either, so check
afterwards what a guest runs:

```fish
ssh chiba.local sudo nixos-container run coredns -- readlink /run/current-system
nix eval --raw .#nixosConfigurations.chiba.config.containers.coredns.config.system.build.toplevel
```
