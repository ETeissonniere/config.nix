# Chiba

Chiba is a small network auxiliary host. It runs CoreDNS (plain DNS, plus DNS-over-TLS on port 853 and DNS-over-HTTPS, both as `dns.teiss.org`), Tailscale, and Pocket ID in separate containers, with Caddy on the host
terminating TLS for `auth.teiss.org`.

> Note that Apple devices don't discover the encrypted DNS listeners on their own, since that needs a certificate for chiba's private IP, which no public CA issues. They keep using plain DNS on the LAN unless given a DNS settings profile.

It uses a static IP (handy for DNS) unlike our other hosts. Additionally, it runs on a relatively RAM limited
Raspberry Pi 5 (2Gb RAM only). As a result, we had to tune our configuration to keep usage low.

Following our `straylight` config, every service like CoreDNS or Tailscale are running within their own containers
with limited persistence. Additionally, this host does follow our immutable configuration, with a `tmpfs` for the
root partition, which has the nice benefit of helping preserve the SD Card.

Chiba needs a battery on the Pi's RTC connector. Its root is a `tmpfs`, so without one it boots with no idea of the time, and its time sync rejects certificates that look not yet valid. On a fresh install, or after a dead battery, set the clock once with `sudo date -s`.
