{
  inputs,
  pkgs,
  ...
}:
let
  # Remote-only desktop: skip building the local hermes-agent Python venv (which
  # also triggers uv2nix's __sandboxProfile under nix.settings.sandbox = true).
  hermesDesktop = inputs.hermes-agent.packages.${pkgs.stdenv.hostPlatform.system}.desktop.override {
    hermesAgent = pkgs.writeShellScriptBin "hermes" "exit 1";
    generatedIcons = inputs.hermes-agent;
    installStampFile = pkgs.writeText "hermes-install-stamp.json" (
      builtins.toJSON {
        schemaVersion = 2;
        commit = inputs.hermes-agent.rev;
        commitDate = inputs.hermes-agent.lastModified;
        branch = "main";
        dirty = false;
        builtAt = null;
        baseVersion = "0.0.0";
        displayVersion = "0.0.0";
        distance = 0;
        source = "nix";
        distribution = "nix";
      }
    );
  };
  hermesDesktopApp = pkgs.symlinkJoin {
    name = "hermes-desktop-app";
    paths = [ hermesDesktop ];
    postBuild = ''
      app="$out/Applications/Hermes.app/Contents"
      mkdir -p "$app/MacOS" "$app/Resources"
      install -m 0644 ${inputs.hermes-agent}/apps/desktop/assets/icon.icns "$app/Resources/icon.icns"
      cat > "$app/Info.plist" <<'EOF'
      <?xml version="1.0" encoding="UTF-8"?>
      <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
      <plist version="1.0">
      <dict>
        <key>CFBundleDisplayName</key>
        <string>Hermes</string>
        <key>CFBundleExecutable</key>
        <string>Hermes</string>
        <key>CFBundleIconFile</key>
        <string>icon.icns</string>
        <key>CFBundleIdentifier</key>
        <string>com.nousresearch.hermes.desktop</string>
        <key>CFBundleName</key>
        <string>Hermes</string>
        <key>CFBundlePackageType</key>
        <string>APPL</string>
        <key>LSMinimumSystemVersion</key>
        <string>13.0</string>
        <key>NSHighResolutionCapable</key>
        <true/>
      </dict>
      </plist>
      EOF
      cat > "$app/MacOS/Hermes" <<EOF
      #!/bin/sh
      exec "${hermesDesktop}/bin/hermes-desktop" "\$@"
      EOF
      chmod +x "$app/MacOS/Hermes"
    '';
  };
in
{
  environment.systemPackages = [ hermesDesktopApp ];

  home-manager.sharedModules = [
    (
      { config, lib, ... }:
      let
        mergeJson = import ../../../../lib/merge-json.nix { inherit lib pkgs; };
        applicationSupport = "${config.home.homeDirectory}/Library/Application Support";
      in
      {
        home.activation.hermesConnection = lib.hm.dag.entryAfter [ "linkGeneration" ] (
          mergeJson "${applicationSupport}/Hermes/connection.json" {
            mode = "remote";
            remote = {
              url = "https://hermes.teiss.org";
              authMode = "oauth";
            };
          }
        );
      }
    )
  ];
}
