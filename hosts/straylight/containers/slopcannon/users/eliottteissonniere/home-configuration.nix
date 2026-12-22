{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
{
  imports = [ inputs.self.homeModules.profiles.coding ];

  programs.pi-coding-agent = {
    enable = true;
    context = inputs.self + "/modules/home/profiles/coding/agents/AGENTS.md";
    models.providers.slopkiddy = {
      baseUrl = "https://slopkiddy.teiss.org/v1";
      api = "openai-completions";
      apiKey = "local";
      compat = {
        supportsReasoningEffort = false;
        thinkingFormat = "qwen-chat-template";
      };
      models = lib.mapAttrsToList (id: model: {
        inherit id;
        inherit (model) contextWindow;
        maxTokens = model.contextWindow;
        reasoning = true;
        input = [
          "text"
          "image"
        ];
      }) (import ../../../slopkiddy/models.nix { inherit lib; });
    };
  };

  # `t3 pair` prints the pairing token other devices need.
  home.packages = [ pkgs.t3code ];

  systemd.user.services.t3-remote-control = {
    Unit.Description = "T3 Code server";
    Service = {
      # What `t3 service install` runs, minus the launcher that downloads and swaps in new t3 versions.
      # T3 Connect is left off so T3's relay cannot grant access to this machine. T3 only serves
      # plain HTTP, so other devices reach it through a TLS reverse proxy instead of --lan.
      ExecStart = "${pkgs.t3code}/bin/t3 serve --host 127.0.0.1";
      WorkingDirectory = "%h";
      Environment = [
        "PATH=%h/.local/bin:/run/wrappers/bin:/etc/profiles/per-user/${config.home.username}/bin:/run/current-system/sw/bin"
      ];
      KillMode = "mixed";
      Restart = "on-failure";
      RestartSec = 15;
      UMask = "0077";
    };
    Install.WantedBy = [ "default.target" ];
  };

  home.stateVersion = "26.05";
}
