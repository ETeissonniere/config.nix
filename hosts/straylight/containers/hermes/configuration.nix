{ inputs, ... }:
{
  imports = [ inputs.hermes-agent.nixosModules.default ];

  services.hermes-agent = {
    enable = true;
    backend = {
      mode = "dashboard";
      host = "0.0.0.0";
    };
    settings.dashboard = {
      public_url = "https://hermes.teiss.org";
      oauth.self_hosted = {
        issuer = "https://auth.teiss.org";
        client_id = "993a2502-00ed-4429-b6f0-a2e39296c07e";
      };
    };
  };
}
