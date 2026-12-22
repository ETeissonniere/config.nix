{
  lib,
  pkgs,
  jqOperation ? "$dynamic * $static",
}:
path: settings:
"(${
  lib.hm.generators.mkImpureConfigMerger {
    inherit pkgs path jqOperation;
    format = "json";
    empty = "{}";
    staticSettings = "/dev/stdin";
    mode = "600";
  }
}) <<< ${lib.escapeShellArg (builtins.toJSON settings)}"
