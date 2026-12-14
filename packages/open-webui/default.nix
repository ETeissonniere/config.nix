{ open-webui }:
open-webui.overrideAttrs (old: {
  # Lets a model review images it generated and pass them on when delegating.
  patches = (old.patches or [ ]) ++ [ ./image-review.patch ];
  # The version follows nixpkgs, so the nightly package updates skip it.
  passthru = removeAttrs old.passthru [ "updateScript" ];
})
