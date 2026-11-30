{ caddy, nix-update-script }:
(caddy.withPlugins {
  plugins = [ "github.com/caddy-dns/cloudflare@v0.2.4" ];
  hash = "sha256-QSiwKqKvSxhksWBF4/MlBOpyXba5xOQ2sRwA0R7399E=";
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
