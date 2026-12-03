{ caddy }:
caddy.withPlugins {
  plugins = [
    "github.com/caddy-dns/cloudflare@v0.2.4"
    "github.com/mholt/caddy-l4@v0.1.3"
  ];
  hash = "sha256-E7yN0FqyJP7frAkahJImlewrJIf5+9SadaqjhNad/y0=";
}
