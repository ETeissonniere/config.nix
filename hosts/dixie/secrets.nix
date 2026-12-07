# Dixie has no age recipient until it is installed, and nothing here may create
# its secrets. A secret that does not exist yet is left out, so the host still
# evaluates; the README lists what to add under secrets/dixie/.
{ inputs, lib }:
let
  files = inputs.self.lib.secrets.dixie or { };
in
{
  # Maps file names under a container's /run/secrets to secret names.
  forContainer = lib.concatMapAttrs (
    file: secret: lib.optionalAttrs (files ? ${secret}) { ${file} = files.${secret}; }
  );
}
