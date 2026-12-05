{
  config,
  inputs,
  lib,
  options,
  ...
}:
{
  # Container-only evaluations import this module without agenix-rekey.
  config = lib.optionalAttrs (options ? age.rekey) {
    age.secrets = lib.mkIf (config.services.nas-backups.jobs != { }) {
      nas-backup-creds.rekeyFile = inputs.self.lib.secrets.shared.nas-backup-creds;
      restic-password.rekeyFile = inputs.self.lib.secrets.shared.restic-password;
    };
  };
}
