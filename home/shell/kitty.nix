# kitty — varsayılan terminal (13 Eki 2026, ghostty'den geçildi). İkili ve kitty.conf HM'den;
# renkler oturum katmanından gelir: rice-session.conf (hyprland/tenhour.nix), en son user.conf yüklenir.
# Cam: zemin opak (varsayılan 1.0); saydamlık Hyprland'in %70'i + hyprglass (rules.lua).
# Değerler Kor Merkezi → Terminal (lib/kor term.*). Temel değerlerle aynı olanlar yazılmaz;
# Kor Merkezi'nde canlı denenen değerler kor-live.conf'ta (korctl yazar), en son yüklenir.
{ lib, pkgs, ... }:

let
  term = (import ../../lib/kor { inherit pkgs; }).v.term;
  num = builtins.toJSON; # 11 → "11", 12.5 → "12.5" (toString float'a 6 hane basar)
  # JetBrainsMono Stylix'ten zaten kurulu; başkası seçilirse paketi buradan gelir.
  fontPkg = {
    "FiraCode Nerd Font" = pkgs.nerd-fonts.fira-code;
    "CaskaydiaCove Nerd Font" = pkgs.nerd-fonts.caskaydia-cove;
    "Iosevka Nerd Font" = pkgs.nerd-fonts.iosevka;
    "GeistMono Nerd Font" = pkgs.nerd-fonts.geist-mono;
  }.${term.font} or null;
  extra = lib.concatStrings (
    lib.optional (term.padding != 8) "window_margin_width   ${num term.padding}\n"
    ++ lib.optional (!term.cursorTrail) "cursor_trail          0\n"
    ++ lib.optional (term.cursorShape != "beam") "cursor_shape          ${term.cursorShape}\n"
    ++ lib.optional (term.opacity != 1) "background_opacity    ${num term.opacity}\n"
  );
in
{
  home.packages = [ pkgs.kitty ] ++ lib.optional (fontPkg != null) fontPkg;

  # Temel yapılandırma: beam imleç, cursor_trail, 8 px kenar boşluğu, kısayollar. Renk ve
  # yazı burada yok (aşağıdaki user.conf ve oturum katmanlarından gelir).
  xdg.configFile."kitty/kitty.conf".text = ''
    # Font
    font_family      SpaceMono Nerd Font
    font_size        11.0

    # Cursor
    cursor_shape     beam
    cursor_trail     1

    # Window
    window_margin_width     8
    confirm_os_window_close 0

    # Copy / paste
    map ctrl+c       copy_or_interrupt
    map ctrl+shift+c copy_to_clipboard
    map ctrl+shift+v paste_from_clipboard

    # Scroll
    map page_up      scroll_page_up
    map page_down    scroll_page_down

    # Zoom
    map ctrl+plus        change_font_size all +1
    map ctrl+equal       change_font_size all +1
    map ctrl+kp_add      change_font_size all +1
    map ctrl+minus       change_font_size all -1
    map ctrl+underscore  change_font_size all -1
    map ctrl+kp_subtract change_font_size all -1
    map ctrl+0           change_font_size all 0
    map ctrl+kp_0        change_font_size all 0

    # user.conf HM tarafından üretilir (salt-okunur, aşağıda); el ile değişiklik
    # kor-live.conf (korctl) ya da bu dosyaya yapılmalı. Son include olarak yüklenir.
    # globinclude dosya yoksa sessizdir.
    globinclude user.conf
  '';

  xdg.configFile."kitty/user.conf".text = ''
    # Yazı: kitty.conf'taki SpaceMono'yu ezer; tek aralıklı, simge taşıyan bir Nerd yazı seçilir
    # (orantılı yazı ızgarada harfleri seyrek dizer).
    font_family           ${term.font}
    font_size             ${num term.fontSize}
    # İmleç yanıp sönmesin; kabuk entegrasyonu imleç biçimini değiştirmesin.
    cursor_blink_interval 0
    shell_integration     no-cursor
    enable_audio_bell     no
  '' + extra + ''
    # Kor Merkezi canlı katmanı (korctl); inşa edilince yukarıdakiyle aynı olur.
    globinclude kor-live.conf
    # Rice katmanı (hyprland/tenhour.nix): yalnız 10Hour oturumunda var, her şeyi ezer.
    globinclude rice-session.conf
  '';
}
