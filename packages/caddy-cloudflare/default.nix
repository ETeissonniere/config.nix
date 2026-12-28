{ caddy, nix-update-script }:
(caddy.withPlugins {
  plugins = [
    "github.com/caddy-dns/cloudflare@v0.2.4"
    "github.com/mholt/caddy-l4@v0.1.3"
  ];
  hash = "sha256-xx25HfD7R0atDmlCzDKx1R4GexAscnsP2Ny5i3dhoHs=";
}).overrideAttrs
  (old: {
    # The plugin build's main package has no test files, so the check phase only compiles it a second time.
    doCheck = false;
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
