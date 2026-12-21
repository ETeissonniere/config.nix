{
  lib,
  stdenv,
  callPackage,
  fetchFromGitHub,
  fetchPnpmDeps,
  autoPatchelfHook,
  cacert,
  installShellFiles,
  makeBinaryWrapper,
  node-gyp,
  nodejs_26,
  pkg-config,
  pnpmConfigHook,
  pnpm_12,
  python3,
  spdx-license-list-data,
  vulkan-loader,
  writeShellApplication,
  curl,
  nix,
  nix-update,
}:

# Only the headless `t3 serve` is packaged; the Macs run the official desktop app.
stdenv.mkDerivation (
  finalAttrs:
  let
    # Upstream package.json requires Node.js 26; the nixpkgs default is still 24.
    nodejs = nodejs_26;
    pnpm = pnpm_12;
    resourceMonitor = callPackage ./resource-monitor.nix { inherit (finalAttrs) src version; };
  in
  {
    pname = "t3code";
    version = "0.1.14";
    strictDeps = true;
    __structuredAttrs = true;

    src = fetchFromGitHub {
      owner = "pingdotgg";
      repo = "t3code";
      tag = "v${finalAttrs.version}";
      hash = "sha256-sR8dtnMN4GgSDIxpHf184n5LmclPPLGXsw+twSI/IlE=";
    };

    patches = [ ./pi-auto-mode.patch ];

    postPatch = ''
      mkdir -p .generated/third-party-licenses/spdx/v3.28.0
      cp ${spdx-license-list-data.json}/json/details/*.json \
        .generated/third-party-licenses/spdx/v3.28.0
    '';

    nativeBuildInputs = [
      autoPatchelfHook
      cacert
      installShellFiles
      makeBinaryWrapper
      node-gyp
      nodejs
      pkg-config
      pnpm
      pnpmConfigHook
      python3
    ];

    buildInputs = [
      stdenv.cc.cc.lib
      vulkan-loader
    ];

    pnpmWorkspaces = [
      # `...` also includes the workspace packages these depend on.
      "@t3tools/monorepo"
      "t3..."
      "@t3tools/scripts..."
    ];

    pnpmDeps = fetchPnpmDeps {
      inherit pnpm;
      inherit (finalAttrs)
        pname
        version
        src
        pnpmWorkspaces
        ;

      fetcherVersion = 5;
      hash = "sha256-4evNtmj1i5EIoPMdO8OTyfEqfSTy0pYgCz8yokoJSp8=";
    };

    buildPhase = ''
      runHook preBuild

      # pnpm otherwise detects the package version updates below as
      # dependency drift and runs another install, including lifecycle scripts.
      export pnpm_config_verify_deps_before_run=false

      node scripts/update-release-package-versions.ts ${finalAttrs.version}

      export npm_config_nodedir=${nodejs}
      # `vp config` in the monorepo workspace needs git.
      pnpm rebuild --pending "''${pnpmInstallFlags[@]}" --filter '!@t3tools/monorepo'

      # pnpmConfigHook only patches root node_modules.
      patchShebangs apps/*/node_modules packages/*/node_modules scripts/node_modules

      # Builds the web client too and bundles it into apps/server/dist/client.
      pnpm vp run --filter t3 build
      pnpm vp cache clean

      runHook postBuild
    '';

    # The pnpm tree includes static, musl, and foreign-platform binaries that
    # generic ELF fixups cannot handle; postFixup patches the host modules.
    dontPatchELF = true;
    noAuditTmpdir = true;
    dontAutoPatchelf = true;
    # Speech backends load sibling libraries relative to their own directory.
    autoPatchelfFlags = [ "--preserve-origin" ];

    installPhase = ''
      runHook preInstall

      mkdir --parents "$out"/libexec/t3code/apps/server
      cp --recursive --no-preserve=mode node_modules "$out"/libexec/t3code
      cp --recursive --no-preserve=mode apps/server/{node_modules,dist} "$out"/libexec/t3code/apps/server
      find "$out"/libexec/t3code -xtype l -delete

      # Upstream bundles the resource monitor only in its desktop installers.
      makeWrapper ${lib.getExe nodejs} "$out"/bin/t3 \
        --add-flags "$out"/libexec/t3code/apps/server/dist/bin.mjs \
        --set-default T3CODE_RESOURCE_MONITOR_PATH ${lib.getExe resourceMonitor}

      installShellCompletion --cmd t3 \
        --bash <("$out/bin/t3" --completions bash) \
        --fish <("$out/bin/t3" --completions fish) \
        --zsh <("$out/bin/t3" --completions zsh)

      runHook postInstall
    '';

    postFixup = ''
      autoPatchelf \
        "$out"/libexec/t3code/node_modules/.pnpm/node-pty@*/node_modules/node-pty/prebuilds/linux-${stdenv.hostPlatform.node.arch} \
        "$out"/libexec/t3code/node_modules/.pnpm/@transcribe-cpp+linux-${stdenv.hostPlatform.node.arch}-cpu-vulkan@*/node_modules/@transcribe-cpp/linux-${stdenv.hostPlatform.node.arch}-cpu-vulkan
    '';

    doInstallCheck = true;
    installCheckPhase = ''
      runHook preInstallCheck

      ${lib.getExe nodejs} --input-type=module -e '
        const speech = await import(process.argv[1]);
        if (!speech.getAvailableBackends().some(backend => backend.kind === "cpu")) {
          throw new Error("Native speech CPU backend is unavailable");
        }
      ' "$out/libexec/t3code/apps/server/node_modules/transcribe-cpp/dist/index.js"

      runHook postInstallCheck
    '';

    passthru = {
      inherit resourceMonitor;
      updateScript = lib.getExe (writeShellApplication {
        name = "update-t3code";
        runtimeInputs = [
          curl
          nix
          nix-update
        ];
        text = builtins.readFile ./update.sh;
      });
    };

    meta = {
      description = "Server for T3 Code, a minimal web GUI for coding agents";
      homepage = "https://t3.codes";
      changelog = "https://github.com/pingdotgg/t3code/releases/tag/${finalAttrs.src.tag}";
      license = lib.licenses.mit;
      mainProgram = "t3";
      platforms = lib.platforms.linux;
    };
  }
)
