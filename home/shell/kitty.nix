# kitty — varsayılan terminal (13 Eki 2026, ghostty'den geçildi). ~/.config/kitty Ryoku'nun
# (ryoku.nix "shared"): kitty.conf'u materialize eder, current-theme.conf'u matugen /
# theme-sync, current-font.conf'u Ryoku daemon'u yazar. HM programs.kitty kitty.conf'u ezerdi;
# yalnız user.conf bizim — Ryoku dokunmaz, en son yüklenir.
# Cam: zemin opak (varsayılan 1.0); saydamlık Hyprland'in %70'i + hyprglass (rules.lua).
# Değerler Kor Merkezi → Terminal (lib/kor term.*). Ryoku temeliyle aynı olanlar yazılmaz;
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
  home.packages = lib.optional (fontPkg != null) fontPkg;

  xdg.configFile."kitty/user.conf".text = ''
    # Ryoku temeli: beam imleç, cursor_trail, 8 px kenar boşluğu.
    # Yazı: Ryoku daemon'unun current-font.conf'taki Lexend'i ezilir — orantılı yazı
    # tek aralıklı ızgarada harfleri seyrek dizer. JetBrainsMono Nerd simgeleri de taşır.
    font_family           ${term.font}
    font_size             ${num term.fontSize}
    # İmleç yanıp sönmesin; kabuk entegrasyonu imleç biçimini değiştirmesin.
    cursor_blink_interval 0
    shell_integration     no-cursor
    enable_audio_bell     no
    # Kor renkleri: yalnız UWSM Hyprland oturumunda var olan bağlantı (hyprland/kor.nix).
    globinclude kor-session.conf
  '' + extra + ''
    # Kor Merkezi canlı katmanı (korctl); inşa edilince yukarıdakiyle aynı olur.
    globinclude kor-live.conf
  '';
}
