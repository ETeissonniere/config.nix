{
  config,
  inputs,
  lib,
  ...
}:
let
  storage = config.containers.slopkiddy.persistence.directory;
  models = import ./models.nix;
  files = lib.concatMap builtins.attrValues (
    [ models.images ] ++ map (model: model.files) (builtins.attrValues models.text)
  );
in
{
  imports = [ inputs.self.nixosModules.model-sync ];

  services.model-sync = {
    enable = true;
    directory = "${storage}/models";
    files = lib.listToAttrs (
      map (
        file:
        lib.nameValuePair file.path (
          lib.optionalAttrs (file ? sha256) {
            url = "https://huggingface.co/${file.repo}/resolve/${file.revision}/${file.from}";
            inherit (file) sha256;
          }
        )
      ) files
    );
  };

  assertions = map (file: {
    assertion = file ? sha256 -> builtins.match "[0-9a-f]{40}" file.revision != null;
    message = "slopkiddy model ${file.path} must pin a full Hugging Face commit.";
  }) files;
}
