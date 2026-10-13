# Google AI Pro ajanları: Antigravity (IDE) + Antigravity CLI (`agy`).
# Gemini CLI 18 Haz 2026'dan beri AI Pro isteklerine kapalı; halefi agy (Go, kapalı kaynak).
# Giriş ilk açılışta tarayıcıyla (Google hesabı); jetonlar ~/.gemini altında, store'a girmez.
# IDE eklentileri ~/.antigravity'de değişken kalır: programs.antigravity onları yönetmeye kalkar.
{ pkgs, ... }:

{
  home.packages = [ pkgs.antigravity-ide ];

  programs.antigravity-cli = {
    enable = true;
    # 1.3.4 (gemini-4-argon) nixpkgs'ten önce geldi; nixpkgs yetişince bu override silinir.
    package = pkgs.antigravity-cli.overrideAttrs (_: {
      version = "1.3.4";
      src = pkgs.fetchurl {
        url = "https://storage.googleapis.com/antigravity-public/antigravity-cli/1.3.4-5524158944247808/linux-x64/cli_linux_x64.tar.gz";
        hash = "sha512-29rPxaHZh0+76johAm05kLRyji40h/0DFtxTyumjCRAj+WlCWCjz4uD63aQ86gfdl46pb0ynwgKt8iAfQZxW3Q==";
      };
    });
    # settings boş bırakıldı → settings.json salt-okunur symlink olmaz, agy kendi yazar.

    # ~/.gemini/GEMINI.md: hem agy hem Antigravity IDE'nin genel kuralları.
    context.GEMINI = ''
      # Genel kurallar

      - Kullanıcıya Türkçe yanıt ver; teknik terimler ve kod tanımlayıcıları özgün kalsın.
        Türkçe karakterleri (ç, ğ, ı, İ, ö, ş, ü) asla ASCII'ye indirgeme.
      - Makine NixOS (host `nixos`, kullanıcı `zixar`). Sistem ve ev yapılandırması
        `~/nixos-zixar` flake'inde. `nix-env`, `curl | bash` veya elle /etc düzenlemesiyle
        kalıcı kurulum yapma; değişikliği o repoda öner.
      - Bir projede `CLAUDE.md` veya `AGENTS.md` varsa onu proje kuralı say ve önce oku.
      - Masaüstü (Ryoku) haritası `~/.local/share/ryoku/rashin/AGENTS.md`'de: yol tahmin
        etmeden önce oku. Ryoku'nun gönderdiği dosyaları düzenleme.
      - Silme, zorla push gibi geri alınması zor işlemlerden önce onay iste.
    '';
  };
}
