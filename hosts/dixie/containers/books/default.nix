{ lib, ... }:
{
  storage.datasets."tank/books".snapshots = "daily";
  services.usb-backup.datasets = [ "tank/books" ];
  # The media guest files new downloads straight into the library.
  systemd.tmpfiles.rules = [ "d /tank/books 2775 root 2100 -" ];

  containers.books = {
    network.hostnames."books.teiss.org" = 8080;
    dataMounts."/books" = {
      hostPath = "/tank/books";
      isReadOnly = true;
    };
  };

  # Reader apps cannot sign in through Pocket ID, so the catalog takes one shared password.
  services.caddy.virtualHosts."books.teiss.org".extraConfig = lib.mkBefore ''
    basic_auth {
      books {$BOOKS_PASSWORD_HASH}
    }
  '';
}
