{ lib, pkgs }:
path: settings:
"(${
  lib.hm.generators.mkImpureConfigMerger {
    inherit pkgs path;
    format = "json";
    empty = "{}";
    staticSettings = "/dev/stdin";
    jqOperation = "$dynamic * $static";
    mode = "600";
  }
}) <<< ${lib.escapeShellArg (builtins.toJSON settings)}"
