# Google AI Pro ajanları: Antigravity (IDE) + Antigravity CLI (`agy`).
# Gemini CLI 18 Haz 2026'dan beri AI Pro isteklerine kapalı; halefi agy (Go, kapalı kaynak).
# Giriş ilk açılışta tarayıcıyla (Google hesabı); jetonlar ~/.gemini altında, store'a girmez.
# IDE eklentileri ~/.antigravity'de değişken kalır: programs.antigravity onları yönetmeye kalkar.
{ pkgs, ... }:

{
  home.packages = [ pkgs.antigravity-ide ];

  programs.antigravity-cli = {
    enable = true;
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
      - Silme, zorla push gibi geri alınması zor işlemlerden önce onay iste.
    '';
  };
}
