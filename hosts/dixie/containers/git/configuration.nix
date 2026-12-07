{
  config,
  lib,
  pkgs,
  ...
}:
let
  forgejo = config.services.forgejo;
  admin = "${lib.getExe forgejo.package} --work-path ${forgejo.stateDir} admin auth";
  signIn = "pocket-id";
  credentials = "/run/credentials/git-mirror.service";
  mirror = (pkgs.formats.yaml { }).generate "gickup.yml" {
    # Everything the token's account owns, belongs to through an organization, or starred.
    source.github = [
      {
        token_file = "${credentials}/github-token";
        wiki = true;
        starred = true;
      }
    ];
    # Forgejo keeps each repository current itself, as a pull mirror under its owner's name.
    destination.gitea = [
      {
        url = "http://127.0.0.1:${toString forgejo.settings.server.HTTP_PORT}";
        token_file = "${credentials}/forgejo-token";
        createorg = true;
        lfs = true;
        mirror = {
          enabled = true;
          mirrorinterval = "8h0m0s";
        };
        visibility = {
          repositories = "private";
          organizations = "private";
        };
      }
    ];
  };
in
{
  persistence.directories = [ forgejo.stateDir ];

  services.forgejo = {
    enable = true;
    lfs.enable = true;
    settings = {
      server = {
        DOMAIN = "git.teiss.org";
        ROOT_URL = "https://git.teiss.org/";
        HTTP_ADDR = "0.0.0.0";
        # Only the host's Caddy reaches this guest, so Git is served over HTTPS alone.
        DISABLE_SSH = true;
      };
      session.COOKIE_SECURE = true;
      service = {
        ENABLE_INTERNAL_SIGNIN = false;
        ENABLE_BASIC_AUTHENTICATION = false;
        ALLOW_ONLY_EXTERNAL_REGISTRATION = true;
      };
      oauth2_client = {
        ENABLE_AUTO_REGISTRATION = true;
        USERNAME = "preferred_username";
      };
      openid = {
        ENABLE_OPENID_SIGNIN = false;
        ENABLE_OPENID_SIGNUP = false;
      };
    };
  };

  # Sign-in sources live in Forgejo's database, so this keeps the one for Pocket ID in place.
  systemd.services.forgejo-sso = {
    description = "Point Forgejo's sign-in at Pocket ID";
    wantedBy = [ "multi-user.target" ];
    requires = [ "forgejo.service" ];
    after = [ "forgejo.service" ];
    serviceConfig = {
      Type = "oneshot";
      User = forgejo.user;
      # CLIENT_ID and CLIENT_SECRET.
      EnvironmentFile = "/run/secrets/forgejo-sso.env";
    };
    script = ''
      source=(
        --name ${signIn} --provider openidConnect
        --key "$CLIENT_ID" --secret "$CLIENT_SECRET"
        --auto-discover-url https://auth.teiss.org/.well-known/openid-configuration
      )
      id=$(${admin} list | ${lib.getExe pkgs.gawk} '$2 == "${signIn}" { print $1 }')
      if [ -n "$id" ]; then
        ${admin} update-oauth --id "$id" "''${source[@]}"
      else
        ${admin} add-oauth "''${source[@]}"
      fi
    '';
  };

  systemd.services.git-mirror = {
    description = "Mirror GitHub repositories into Forgejo";
    requires = [ "forgejo.service" ];
    after = [ "forgejo.service" ];
    startAt = "*-*-* 00/6:00:00";
    serviceConfig = {
      Type = "oneshot";
      DynamicUser = true;
      LoadCredential = [
        "github-token:/run/secrets/github-token"
        "forgejo-token:/run/secrets/forgejo-token"
      ];
      ExecStart = "${lib.getExe pkgs.gickup} ${mirror}";
    };
  };
}
