{
  config,
  lib,
  pkgs,
  ...
}:
let
  llamaSwapUrl = "http://127.0.0.1:${toString config.services.llama-swap.port}";
  # Restored on each startup; other saved preferences are kept.
  managedSettings = {
    "ui.enable_signup" = false;
    "ui.enable_login_form" = false;
    "ui.default_user_role" = "user";
    "webui.url" = "https://openwebui.teiss.org";
    "code_execution.enable" = true;
    "code_execution.engine" = "pyodide";
    "code_interpreter.enable" = true;
    "code_interpreter.engine" = "pyodide";
    # Native date/time tools do not need a code-execution service.
    "models.default_params" = {
      function_calling = "native";
    };
    "models.default_metadata" = {
      capabilities.builtin_tools = true;
      capabilities.code_interpreter = true;
      capabilities.image_generation = true;
      capabilities.web_search = true;
      defaultFeatureIds = [
        "web_search"
        "code_interpreter"
        "image_generation"
      ];
      builtinTools.time = true;
      builtinTools.code_interpreter = true;
      builtinTools.image_generation = true;
      builtinTools.web_search = true;
      builtinTools.files = true;
      builtinTools.knowledge = true;
    };
    "image_generation.enable" = true;
    "image_generation.engine" = "openai";
    "image_generation.openai.api_base_url" = "${llamaSwapUrl}/upstream/images/v1";
    "image_generation.openai.api_key" = "local";
    "image_generation.model" = "sd-cpp-local";
    "image_generation.size" = "1024x1024";
    "image_generation.prompt.enable" = false;
    "images.edit.enable" = true;
    "images.edit.engine" = "openai";
    "images.edit.openai.api_base_url" = "${llamaSwapUrl}/upstream/images/v1";
    "images.edit.openai.api_key" = "local";
    "images.edit.model" = "sd-cpp-local";
    "rag.content_extraction_engine" = "";
    "subagents.enable" = true;
    # Match the local backend's two inference slots.
    "subagents.max_concurrent" = 2;
    "subagents.max_async" = 2;
  };
  installManagedSettings = pkgs.writeShellScript "open-webui-settings" ''
    install -m 600 ${
      (pkgs.formats.json { }).generate "open-webui-settings.json" managedSettings
    } ${lib.escapeShellArg "${config.systemd.services.open-webui.environment.DATA_DIR}/config.json"}
  '';
in
{
  users.groups.open-webui = { };
  users.users.open-webui = {
    isSystemUser = true;
    group = "open-webui";
  };
  services.open-webui = {
    enable = true;
    host = "0.0.0.0";
    port = 8080;
    environmentFile = "/run/secrets/webui-environment";

    environment = {
      WEBUI_AUTH = "True";
      WEBUI_SESSION_COOKIE_SECURE = "True";
      WEBUI_AUTH_COOKIE_SECURE = "True";
      OPENID_PROVIDER_URL = "https://auth.teiss.org/.well-known/openid-configuration";
      OPENID_REDIRECT_URI = "https://openwebui.teiss.org/oauth/oidc/callback";
      OAUTH_PROVIDER_NAME = "Pocket ID";
      OAUTH_SCOPES = "openid profile email groups";
      OAUTH_CODE_CHALLENGE_METHOD = "S256";
      ENABLE_OAUTH_PERSISTENT_CONFIG = "False";
      # Provision local records only after an authorized Pocket ID login.
      ENABLE_OAUTH_SIGNUP = "True";
      ENABLE_OAUTH_ROLE_MANAGEMENT = "True";
      OAUTH_ROLES_CLAIM = "groups";
      OAUTH_ALLOWED_ROLES = "*";
      OAUTH_ADMIN_ROLES = "homelab-admins";
      # Pocket ID controls email identities; link existing chats to their SSO owner.
      OAUTH_MERGE_ACCOUNTS_BY_EMAIL = "True";
      ENABLE_OLLAMA_API = "False";
      OPENAI_API_BASE_URL = "${llamaSwapUrl}/upstream/text/v1";
      OPENAI_API_KEY = "local";
      OPENAI_API_CONFIGS = builtins.toJSON { "0".provider = "llama.cpp"; };
      # Seed defaults on first startup; retain subsequent choices made in the UI.
      ENABLE_PERSISTENT_CONFIG = "True";
      AIOHTTP_CLIENT_TIMEOUT = "3600";

      ENABLE_WEB_SEARCH = "True";
      WEB_SEARCH_ENGINE = "searxng";
      SEARXNG_QUERY_URL = "http://127.0.0.1:${toString config.services.searx.settings.server.port}/search?q=<query>&format=json";
      WEB_SEARCH_RESULT_COUNT = "5";
      WEB_SEARCH_CONCURRENT_REQUESTS = "2";
      DEFAULT_INTERFACE_SETTINGS = builtins.toJSON { webSearch = "always"; };
      # Download this small embedding model into persistent state on first startup.
      RAG_EMBEDDING_ENGINE = "";
      RAG_EMBEDDING_MODEL = "sentence-transformers/all-MiniLM-L6-v2";
      RAG_EMBEDDING_MODEL_TRUST_REMOTE_CODE = "False";
      USE_CUDA_DOCKER = "False";
      ENABLE_KNOWLEDGE_FILE_RETENTION = "True";
      USER_PERMISSIONS_WORKSPACE_KNOWLEDGE_ACCESS = "True";
      CHUNK_SIZE = "1000";
      CHUNK_OVERLAP = "100";
      RAG_TOP_K = "5";

      ENABLE_FOLLOW_UP_GENERATION = "False";
      ENABLE_MEMORY_BACKGROUND_REVIEW = "False";
      SCARF_NO_ANALYTICS = "True";
      DO_NOT_TRACK = "True";
      ANONYMIZED_TELEMETRY = "False";
    };
  };

  services.searx = {
    enable = true;
    settings = {
      server = {
        bind_address = "127.0.0.1";
        port = 8888;
        # Loopback-only JSON API with no browser sessions or cookies.
        secret_key = "slopkiddy-loopback-only";
        limiter = false;
      };
      search.formats = [ "json" ];
    };
  };

  systemd.services.open-webui = {
    # DynamicUser would relocate StateDirectory beneath /var/lib/private,
    # which cannot move this container's persistent bind mount.
    serviceConfig = {
      # Runs after the upstream data migration, which exits early.
      ExecStartPre = lib.mkAfter [ installManagedSettings ];
      DynamicUser = lib.mkForce false;
      User = "open-webui";
      Group = "open-webui";
    };
    wants = [
      "llama-swap.service"
      "searx.service"
    ];
    after = [
      "llama-swap.service"
      "searx.service"
    ];
  };
}
