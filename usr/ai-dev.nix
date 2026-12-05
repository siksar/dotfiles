{ pkgs, ... }:

let
  evren = "https://evren-llmapi.ssyz.org.tr/v1";
  chatModels = [
    "auto"
    "glm-5.3"
    "deepseek-v4.1-flash"
    "mimo-v2.6-pro"
    "qwen3.8-flash-next"
    "gemma-4-31b"
    "qwen3-vl-30b"
  ];
  systemPrompt = "Sen, Savunma Sanayii Başkanlığı'nın EVREN yapay zeka platformunda Türkiye'deki sunucularda çalışan açık ağırlıklı bir dil modelisin. Claude, ChatGPT, Gemini ya da Anthropic, OpenAI veya Google ürünü olduğunu söyleme. Kimliğin sorulursa EVREN üzerinden sunulan açık ağırlıklı bir model olduğunu, tam model adının arayüzdeki model seçicide yazdığını söyle. Kullanıcının yazdığı dilde yanıt ver.";
in
{
  imports = [ ./n8n-sandbox.nix ];

  services.open-webui = {
    enable = true;
    environment = {
      ENABLE_OLLAMA_API = "False";
      ENABLE_OPENAI_API = "True";
      OPENAI_API_BASE_URL = evren;
      OPENAI_API_CONFIGS = builtins.toJSON { "0" = { enable = true; model_ids = chatModels; }; };
      DEFAULT_MODELS = "deepseek-v4.1-flash";
      DEFAULT_MODEL_PARAMS = builtins.toJSON { system = systemPrompt; };
      TASK_MODEL_EXTERNAL = "qwen3.8-flash-next";
      RAG_EMBEDDING_ENGINE = "openai";
      RAG_OPENAI_API_BASE_URL = evren;
      RAG_EMBEDDING_MODEL = "qwen3-embedding-8b";
      ENABLE_RAG_HYBRID_SEARCH = "True";
      RAG_RERANKING_ENGINE = "external";
      RAG_EXTERNAL_RERANKER_URL = "${evren}/rerank";
      RAG_RERANKING_MODEL = "qwen3-reranker-8b";
      AUDIO_STT_ENGINE = "openai";
      AUDIO_STT_OPENAI_API_BASE_URL = evren;
      AUDIO_STT_MODEL = "qwen3-asr-1.7b";
      AUDIO_TTS_ENGINE = "openai";
      AUDIO_TTS_OPENAI_API_BASE_URL = evren;
      AUDIO_TTS_MODEL = "voxcpm2";
      AUDIO_TTS_VOICE = "deniz";
      ENABLE_PERSISTENT_CONFIG = "False";
      SCARF_NO_ANALYTICS = "True";
      DO_NOT_TRACK = "True";
      ANONYMIZED_TELEMETRY = "False";
      # Tüm modeller/RAG/STT/TTS uzak EVREN API'sinde; başlangıçta CUDA/dGPU yoklamasını engelle.
      CUDA_VISIBLE_DEVICES = "";
      # Yerel ağda/tarayıcıda yetkisiz yeni hesap açılışını kapat.
      ENABLE_SIGNUP = "False";
    };
  };

  services.n8n = {
    enable = true;
    environment = {
      N8N_DIAGNOSTICS_ENABLED = "false";
      N8N_VERSION_NOTIFICATIONS_ENABLED = "false";
      # Yalnız localhost'ta dinle (ağa açık bırakma).
      N8N_LISTEN_ADDRESS = "127.0.0.1";
    };
  };

  systemd.services.open-webui.serviceConfig.EnvironmentFile = [ "-/home/zixar/.config/evren/open-webui.env" ];

  systemd.services.n8n.serviceConfig.EnvironmentFile = [ "-/home/zixar/.config/evren/n8n.env" ];

  virtualisation.podman = {
    enable = true;
    dockerCompat = true;
    defaultNetwork.settings.dns_enabled = true;
  };

  hardware.nvidia-container-toolkit.enable = true;

  environment.sessionVariables.DOCKER_HOST = "unix:///run/user/1000/podman/podman.sock";

  environment.systemPackages = with pkgs; [
    docker-compose
    uv
    nodejs
  ];
}
