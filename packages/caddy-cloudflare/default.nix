{ caddy, nix-update-script }:
(caddy.withPlugins {
  plugins = [
    "github.com/caddy-dns/cloudflare@v0.2.4"
    "github.com/mholt/caddy-l4@v0.1.3"
  ];
  hash = "sha256-DbY9jOfnVTVrgvPvIeYkNwNJ+t6Oqbkgaxa3VoCHM8A=";
}).overrideAttrs
  (old: {
    passthru = (old.passthru or { }) // {
      updateScript = nix-update-script {
        attrPath = "caddy-cloudflare";
        extraArgs = [
          "--flake"
          "--version=skip"
          "--src-only"
          "--override-filename"
          "packages/caddy-cloudflare/default.nix"
        ];
      };
    };
  })
