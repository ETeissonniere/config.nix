{ config, ... }:
{
  age.secrets = {
    # Straylight's Cloudflare token, for the host's Caddy. Renaming it would need a rekey,
    # because rekeyed ciphertext is stored under the secret's name.
    slopkiddy-caddy-environment.rekeyFile = ../../secrets/straylight/slopkiddy-caddy-environment.age;
    webui-environment = {
      rekeyFile = ../../secrets/straylight/webui-environment.age;
      path = "${config.age.secretsMountPoint}/services/slopkiddy/webui-environment";
      symlink = false;
    };
  };
}
