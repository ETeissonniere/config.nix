{ lib, open-webui }:
assert lib.assertMsg (
  open-webui.version == "0.13.3"
) "nixpkgs updated open-webui: verify or drop image-review.patch against the new version.";
# Lets a model review images it generated and pass them on when delegating.
open-webui.overrideAttrs (old: {
  patches = (old.patches or [ ]) ++ [ ./image-review.patch ];
  # The version follows nixpkgs, so the nightly package updates skip it.
  passthru = removeAttrs old.passthru [ "updateScript" ];
})
