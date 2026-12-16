{ inputs, ... }:
{
  imports = [ inputs.hermes-agent.nixosModules.default ];

  services.hermes-agent = {
    enable = true;
    backend = {
      mode = "dashboard";
      host = "0.0.0.0";
      port = 9119;
    };
    settings.dashboard = {
      public_url = "https://hermes.teiss.org";
      oauth.self_hosted.issuer = "https://auth.teiss.org";
    };
  };
}
