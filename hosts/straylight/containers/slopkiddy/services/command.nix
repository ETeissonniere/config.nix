lib: executable: settings:
lib.escapeShellArgs (
  [ executable ]
  ++ lib.cli.toCommandLine (name: {
    option =
      if lib.hasPrefix "-" name then
        name
      else if builtins.stringLength name > 1 then
        "--${name}"
      else
        "-${name}";
    sep = null;
    explicitBool = false;
    formatArg = lib.generators.mkValueStringDefault { };
  }) settings
)
