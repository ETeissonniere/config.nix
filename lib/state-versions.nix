# The release each host was installed with. `just check-all` fails when a host's
# stateVersion differs from its entry: it records the on-disk state format and
# must not follow upgrades.
{
  armitage = {
    system = 6;
    home.eliottteissonniere = "26.05";
  };
  chiba = {
    system = "26.05";
    home.eliottteissonniere = "26.05";
  };
  straylight = {
    system = "26.05";
    home.eliottteissonniere = "26.05";
  };
  wintermute = {
    system = 6;
    home.eliottteissonniere = "26.05";
  };
}
