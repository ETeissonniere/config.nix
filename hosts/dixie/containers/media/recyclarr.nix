let
  profile = "4K Bluray + WEB";
  scored = score: trash_ids: {
    inherit trash_ids;
    assign_scores_to = [
      {
        name = profile;
        inherit score;
      }
    ];
  };
  app = base_url: api_key: type: custom_formats: {
    inherit base_url custom_formats;
    api_key._secret = api_key;
    quality_definition = { inherit type; };
    quality_profiles = [
      {
        name = profile;
        reset_unmatched_scores.enabled = true;
        upgrade = {
          allowed = true;
          until_quality = "Bluray-2160p";
        };
        min_format_score = 0;
        quality_sort = "top";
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
      sonarr.sonarr = app "http://127.0.0.1:8989" "/run/secrets/sonarr-api-key" "series" [
        # BR-DISK, LQ, LQ title, Extras, AV1
        (scored (-10000) [
          "85c61753df5da1fb2aab6f2a47426b09"
          "9c11cd3f07101cdba90a2d81cf0e56b4"
          "e2315f990da2e2cbfc9fa5b7a6fcfe48"
          "fbcb31d8dabd2a319072b84fc0b7249c"
          "15a05bc7c1a36e2b57fd628f8977e2fc"
        ])
        # Bad release patterns keep the guide's own scores.
        {
          trash_ids = [
            "32b367365729d530ca1c124a0b180c64"
            "82d40da2bc6923f41e14394075dd4b03"
            "e1a997ddb54e3ecbfe06341ad323c458"
            "06d66ab109d4d2eddb2794d21526d140"
          ];
          assign_scores_to = [ { name = profile; } ];
        }
        # Repacks
        (scored 50 [ "ec8fa7296b64e8cd390a1600981f3923" ])
        # AMZN, ATVP, DSNP, NF
        (scored 50 [
          "d660701077794679fd59e8bdf4ce3a29"
          "f67c9ca88f463a48346062e8ad07713f"
          "89358767a60cc28783cdc3d0be9388a4"
          "d34870697c9db575f17700212167be23"
        ])
        # WEB tiers 1 to 3, kept below the quality ranking
        (scored 300 [ "e6258996055b9fbab7e9cb2f75819294" ])
        (scored 200 [ "58790d4e2fdcd9733aa7ae68ba2bb503" ])
        (scored 100 [ "d84935abd3f8556dcd51d4f27e22d0a6" ])
        # Dolby Vision, HDR10+
        (scored 200 [ "7c3a61a9c6cb04f52f1544be6d44a026" ])
        (scored 100 [ "0c4b99df9206d2cfac3c05ab897dd62a" ])
      ];
      radarr.radarr = app "http://127.0.0.1:7878" "/run/secrets/radarr-api-key" "movie" [
        # Unwanted
        (scored (-10000) [
          "ed38b889b31be83fda192888e2286d83"
          "90a6f9a284dff5103f6346090e6280c8"
          "e204b80c87be9497a8a6eaff48f72905"
          "0a3f082873eb454bde444150b70253cc"
          "b8cd450cbfa689c0259a01d9e29ba3d6"
        ])
        # Repacks
        (scored 50 [ "e7718d7a3ce595f289bfee26adc178f5" ])
        # Streaming services
        (scored 50 [
          "b3b3a6ac74ecbd56bcdbefa4799fb9df"
          "40e9380490e748672c2522eaaeb692f7"
          "84272245b2988854bfb76a16e60baea5"
          "170b1d363bd8516fbf3a3eb05d4faff6"
        ])
        # WEB tiers 1 to 3, kept below the quality ranking
        (scored 300 [ "c20f169ef63c5f40c2def54abaf4438e" ])
        (scored 200 [ "403816d65392c79236dcb6dd591aeda4" ])
        (scored 100 [ "af94e0fe497124d1f9ce732069ec8c3b" ])
        # Dolby Vision, HDR10+
        (scored 200 [ "b337d6812e06c200ec9a2d3cfa9d20a7" ])
        (scored 100 [ "caa37d0df9c348912df1fb1d88f9273a" ])
      ];
    };
  };
}
