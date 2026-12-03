{ pkgs, ... }:
{
  # T3 Code downloads its own headless Chrome for page previews, which expects
  # these libraries from the system.
  programs.nix-ld.libraries = with pkgs; [
    alsa-lib
    at-spi2-core
    dbus
    expat
    glib
    libgbm
    libx11
    libxcb
    libxcomposite
    libxdamage
    libxext
    libxfixes
    libxkbcommon
    libxrandr
    nspr
    nss
    systemd
  ];
}
