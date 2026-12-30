{
  config,
  lib,
  pkgs,
  ...
}:
let
  kernelVersion = config.boot.kernelPackages.kernel.version;
in
{
  assertions = [
    {
      assertion = lib.versionOlder kernelVersion "6.18.71";
      message = "Chiba's kernel ${kernelVersion} includes the ConfusedTCP fix (CVE-2026-157840); delete hosts/chiba/confused-tcp.nix and its import.";
    }
  ];

  boot.kernelPatches = [
    {
      name = "CVE-2026-157840";
      patch = pkgs.fetchpatch {
        url = "https://git.kernel.org/pub/scm/linux/kernel/git/stable/linux.git/patch/?id=6c23601a4d48029c7193d2727be3395cdb704cd1";
        hash = "sha256-AZNwLck7GbBfNQ9NL4z7+X4AEtLVxouA9a6zRiv2cds=";
      };
    }
  ];
}
