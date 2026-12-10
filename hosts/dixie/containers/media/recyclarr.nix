let
  app = base_url: api_key: type: trash_id: {
    inherit base_url;
    api_key._secret = api_key;
    quality_definition = { inherit type; };
    quality_profiles = [
      {
        inherit trash_id;
        name = "4K Bluray + WEB";
        reset_unmatched_scores.enabled = true;
        upgrade = {
          allowed = true;
          until_quality = "Bluray-2160p";
        };
        qualities = [
          { name = "Bluray-2160p"; }
          {
            name = "WEB 2160p";
            qualities = [
              "WEBDL-2160p"
              "WEBRip-2160p"
            ];
          }
          { name = "Bluray-1080p"; }
          {
            name = "WEB 1080p";
            qualities = [
              "WEBDL-1080p"
              "WEBRip-1080p"
            ];
          }
        ];
      }
    ];
  };
in
{
  services.recyclarr = {
    enable = true;
    configuration = {
      # TRaSH guide profiles "WEB-2160p" and "UHD Bluray + WEB", with 1080p kept as a fallback.
      sonarr.sonarr =
        app "http://127.0.0.1:8989" "/run/secrets/sonarr-api-key" "series"
          "d1498e7d189fbe6c7110ceaabb7473e6";
      radarr.radarr =
        app "http://127.0.0.1:7878" "/run/secrets/radarr-api-key" "movie"
          "64fb5f9858489bdac2af690e27c8f42f";
    };
  };
}
