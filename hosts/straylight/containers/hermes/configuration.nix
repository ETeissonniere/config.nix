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
    settings = {
      dashboard = {
        public_url = "https://hermes.teiss.org";
        oauth.self_hosted.issuer = "https://auth.teiss.org";
      };
      providers.slopkiddy = {
        name = "Slopkiddy";
        base_url = "https://slopkiddy.teiss.org/upstream/text/v1";
        api_key = "local";
        api_mode = "chat_completions";
      };
      image_gen = {
        provider = "openai";
        model = "sd-cpp-local";
        openai = {
          provider = "slopkiddy";
          base_url = "https://slopkiddy.teiss.org/upstream/images/v1";
          model = "sd-cpp-local";
        };
      };
    };
  };
}
