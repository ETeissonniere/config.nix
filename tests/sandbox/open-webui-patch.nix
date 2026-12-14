{ pkgs, ... }:
let
  patched = pkgs.applyPatches {
    inherit (pkgs.open-webui) src;
    patches = [ ../../packages/open-webui/image-review.patch ];
  };
in
pkgs.runCommand "open-webui-patch" { nativeBuildInputs = [ pkgs.python3 ]; } ''
  cd ${patched}/backend/open_webui
  for file in tools/image_review.py utils/middleware.py utils/tools.py; do
    python3 -c 'import sys; compile(open(sys.argv[1]).read(), sys.argv[1], "exec")' $file
  done
  touch $out
''
