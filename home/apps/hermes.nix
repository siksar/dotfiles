# Hermes Agent (Nous Research): CLI + WhatsApp gateway + web paneli/Desktop, HM modülüyle (user unit `hermes-agent`).
# Pin flake.nix'te. Linger system/security/users.nix'te (yoksa çıkışta gateway durur).
#
# Sırlar YALNIZ ~/.secrets/hermes.env'de (600, store'a girmez):
#   (Anthropic: şimdilik Claude Code oturumu ödünç alınıyor; API'ye geçince ANTHROPIC_API_KEY=…)
#   WHATSAPP_MODE=self-chat     kendi numaram, "Kendime mesaj" sohbeti (ikinci hat yok; bot = ayrı numara)
#   WHATSAPP_ALLOWED_USERS=…    yalnız kendi telefon numaram (ülke koduyla, + yok)
#   WHATSAPP_ENABLED=true       YALNIZ `hermes whatsapp` QR eşleşmesinden sonra
# Sihirbazın .env'e yazdığı değerler sonraki aktivasyonda silinir → kalıcı olanlar burada.
# Köprü aşağıda Nix'le paketlenir (~/.hermes/scripts/whatsapp-bridge); oturum ~/.hermes/whatsapp/.
# HM aktivasyonu bunu ~/.hermes/.env'e kopyalar (unit EnvironmentFile kullanmaz): dosyayı
# değiştirince `sudo systemctl restart home-manager-zixar`, sonra gateway'i yeniden başlat.
# `settings`/`environment`'a sır yazma: /nix/store herkese okunur.
{ config, inputs, lib, pkgs, ... }:

let
  # Soruya göre otomatik model seçimi c15ebb14'te YOK: `smart_model_routing` yalnız bilinen
  # anahtar listesinde, okuyan kod yok (2 Kas 2026). Yerine iş bölümü: sohbet Sonnet 5.5,
  # alt ajanlar + rutin yardımcı görevler Haiku 5.5. İkisi Claude Code oturumuyla denendi.
  # Sohbette elle: `/model claude-haiku-5-5` ya da `/model claude-sonnet-5-5`.
  ana = "claude-sonnet-5-5";
  hafif = "claude-haiku-5-5";
  # Muhakeme isteyenler (vision, review, goal_judge, kanban_decomposer, moa_*) ana modelde kalır.
  hafifGorevler = [
    "compression" "title_generation" "approval" "memory_query_rewrite" "tts_audio_tags"
    "curator" "monitor" "background_review" "skills_hub" "mcp" "profile_describer"
    "triage_specifier"
  ];

  # WhatsApp köprüsü (Baileys) hermes Nix paketinde YOK (c15ebb14: "Bridge script not found",
  # 2 Kas 2026). Kaynaktaki dizin package-lock'tan derlenir; Hermes salt-okunur kurulumda
  # ~/.hermes/scripts/whatsapp-bridge'e bakar, node_modules hazır olunca npm install atlanır.
  # Köprü yalnız --session dizinine (~/.hermes/whatsapp) yazar → store'dan çalışabilir.
  # hermes-agent pin'i değişince npmDepsHash'i yenile (prefetch-npm-deps package-lock.json).
  whatsappBridge = pkgs.buildNpmPackage {
    pname = "hermes-whatsapp-bridge";
    version = "1.0.0";
    src = "${inputs.hermes-agent}/scripts/whatsapp-bridge";
    npmDepsHash = "sha256-ULl15r4qIZzFx5GOArV+G21NMSrGUfA8p6ZmDJ4m0tY=";
    dontNpmBuild = true;
    installPhase = ''
      runHook preInstall
      cp -r . $out
      # Gateway (plugins/platforms/whatsapp/adapter.py) bu damga = sha256(package.json)[:16]
      # değilse salt-okunur store'da `npm install` dener ve 78/CONFIG ile çıkar.
      sha256sum package.json | cut -c1-16 > $out/node_modules/.hermes-pkg-hash
      runHook postInstall
    '';
  };
in
{
  imports = [ inputs.hermes-agent.homeManagerModules.default ];

  services.hermes-agent = {
    # WhatsApp köprüsü 5 dk'da bir crash-loop yapıyor; yeniden eşleştirilince tekrar true yapılabilir.
    enable = false;
    gateway.enable = true;
    # Bağlam penceresi models.dev'den algılanıyor (5.5 ikilisi = 1M); 64K altı model seçersen
    # model.context_length'i açıkça ver.
    settings = {
      model = {
        provider = "anthropic";
        default = ana;
      };
      # Alt ajanlar token'ın çoğunu taşır; plan ana modelde kalır, yürütme Haiku'da.
      delegation = {
        provider = "anthropic";
        model = hafif;
      };
      auxiliary = lib.genAttrs hafifGorevler (_: {
        provider = "anthropic";
        model = hafif;
      });
      # Nous kataloğundaki (optional-mcps) iki uzak HTTP MCP; hesap/anahtar gerekmez.
      # context7: sürüme özel kütüphane dokümanı. deepwiki: herkese açık GitHub repoları için soru-cevap.
      # Oturum yeniden başlayınca araçlar görünür. context7 limit için headers'a Bearer eklenebilir.
      mcp_servers = {
        context7.url = "https://mcp.context7.com/mcp";
        deepwiki.url = "https://mcp.deepwiki.com/mcp";
      };
    };
    environmentFiles = [ "${config.home.homeDirectory}/.secrets/hermes.env" ];
    # Tarayıcı paneli + Desktop'un bağlandığı backend: http://127.0.0.1:9119 (ayrı user unit).
    # Loopback'te kimlik doğrulama kapısı yok; dışarı açarsan (host ≠ 127.0.0.1) kimlik bilgisi şart.
    backend.mode = "dashboard";
    # Gateway köprüyü PATH'teki `node` ile başlatır; unit PATH'i yalnız hermes+bash+git içerir.
    extraPackages = [ pkgs.nodejs ];
  };

  home.file.".hermes/scripts/whatsapp-bridge".source = whatsappBridge;

  programs.hermes-agent = {
    enable = true;
    # Electron uygulaması + başlatıcı. sessionTokenFile yok → servise değil kendi backend'ine bağlanır.
    desktop.enable = true;
  };
}
