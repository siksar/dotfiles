# kitty — varsayılan terminal (13 Eki 2026, ghostty'den geçildi). ~/.config/kitty Ryoku'nun
# (ryoku.nix "shared"): kitty.conf'u materialize eder, current-theme.conf'u matugen /
# theme-sync, current-font.conf'u Ryoku daemon'u yazar. HM programs.kitty kitty.conf'u ezerdi;
# yalnız user.conf bizim — Ryoku dokunmaz, en son yüklenir.
# Cam: zemin opak (varsayılan 1.0); saydamlık Hyprland'in %70'i + hyprglass (rules.lua).
{ ... }:

{
  xdg.configFile."kitty/user.conf".text = ''
    # Ryoku temeli: beam imleç, cursor_trail, 8 px kenar boşluğu.
    # Yazı: Ryoku daemon'unun current-font.conf'taki Lexend'i ezilir — orantılı yazı
    # tek aralıklı ızgarada harfleri seyrek dizer. JetBrainsMono Nerd simgeleri de taşır.
    font_family           JetBrainsMono Nerd Font
    font_size             11
    # İmleç yanıp sönmesin; kabuk entegrasyonu imleç biçimini değiştirmesin.
    cursor_blink_interval 0
    shell_integration     no-cursor
    enable_audio_bell     no
  '';
}
