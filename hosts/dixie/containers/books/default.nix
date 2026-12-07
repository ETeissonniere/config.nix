{
  storage.datasets = {
    "fast/books".snapshots = "hourly";
    "tank/books".snapshots = "daily";
    # New downloads wait here for Grimmory; the media guest writes them.
    "tank/bookdrop" = { };
  };
  services.usb-backup.datasets = [
    "fast/books"
    "tank/books"
  ];
  systemd.tmpfiles.rules = [ "d /tank/bookdrop 2775 root 2100 -" ];

  containers.books = {
    network.hostnames."books.teiss.org" = 6060;
    persistence.directory = "/fast/books";
    dataMounts = {
      "/books".hostPath = "/tank/books";
      "/bookdrop".hostPath = "/tank/bookdrop";
    };
  };
}
