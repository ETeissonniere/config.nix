{ inputs }:
let
  lib = inputs.nixpkgs.lib;
  self = inputs.self;
  slopcannon = self.nixosConfigurations.straylight.config.containers.slopcannon;
  allSystems = self.nixosConfigurations // self.darwinConfigurations // { inherit slopcannon; };
  codingSystems = self.darwinConfigurations // {
    inherit slopcannon;
  };
in
{
  testAllHostsExportDoNotTrack = {
    expr = lib.mapAttrs (_: host: host.config.environment.variables.DO_NOT_TRACK or null) allSystems;
    expected = lib.mapAttrs (_: _: "1") allSystems;
  };

  testCodingEnvironmentsDisableAgentAndT3Telemetry = {
    expr = lib.mapAttrs (
      _: host:
      let
        home = host.config.home-manager.users.${host.config.me.username};
      in
      {
        t3Telemetry = home.home.sessionVariables.T3CODE_TELEMETRY_ENABLED or null;
        claudeDisableTelemetry = home.programs.claude-code.settings.env.DISABLE_TELEMETRY or null;
        claudeDisableErrorReporting =
          home.programs.claude-code.settings.env.DISABLE_ERROR_REPORTING or null;
        claudeDisableFeedbackSurvey =
          home.programs.claude-code.settings.env.CLAUDE_CODE_DISABLE_FEEDBACK_SURVEY or null;
        codexAnalytics = home.programs.codex.settings.analytics.enabled or null;
        codexFeedback = home.programs.codex.settings.feedback.enabled or null;
      }
    ) codingSystems;
    expected = lib.mapAttrs (_: _: {
      t3Telemetry = "false";
      claudeDisableTelemetry = "1";
      claudeDisableErrorReporting = "1";
      claudeDisableFeedbackSurvey = "1";
      codexAnalytics = false;
      codexFeedback = false;
    }) codingSystems;
  };

  testSlopcannonT3ServiceDisablesTelemetry =
    let
      env =
        slopcannon.config.home-manager.users.${slopcannon.config.me.username}.systemd.user.services.t3-remote-control.Service.Environment;
    in
    {
      expr = {
        doNotTrack = builtins.elem "DO_NOT_TRACK=1" env;
        t3Telemetry = builtins.elem "T3CODE_TELEMETRY_ENABLED=false" env;
      };
      expected = {
        doNotTrack = true;
        t3Telemetry = true;
      };
    };

  testDarwinHostsDisableHomebrewAnalytics = {
    expr = lib.mapAttrs (
      _: host: host.config.nix-homebrew.extraEnv.HOMEBREW_NO_ANALYTICS or null
    ) self.darwinConfigurations;
    expected = lib.mapAttrs (_: _: "1") self.darwinConfigurations;
  };

  testChibaTailscaleDisablesLogUpload = {
    expr = builtins.elem "--no-logs-no-support" self.nixosConfigurations.chiba.config.containers.tailscale.config.services.tailscale.extraDaemonFlags;
    expected = true;
  };
}
