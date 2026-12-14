{
  imports = [ ../../modules/nixos/nts-time ];

  # The tmpfs root forgets the clock on reboot, so it may be far off at boot: let the first
  # update skip the certificate validity dates that NTS would otherwise reject.
  services.chrony.extraConfig = "nocerttimecheck 1";
}
