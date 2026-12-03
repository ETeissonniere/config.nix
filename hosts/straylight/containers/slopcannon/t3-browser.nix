{ pkgs, ... }:
{
  # T3 Code's self-downloaded headless Chrome for page previews needs these libraries.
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
