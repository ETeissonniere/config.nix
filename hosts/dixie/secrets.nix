{ inputs, lib }:
let
  files = inputs.self.lib.secrets.dixie or { };
in
{
  forContainer = lib.concatMapAttrs (
    file: secret: lib.optionalAttrs (files ? ${secret}) { ${file} = files.${secret}; }
  );
}
