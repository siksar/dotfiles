# Stylix tema verisi — tek kaynak; modül değil, `{ pkgs }:` fonksiyonu (NixOS + HM).
{ pkgs }:

let
  # Kor Merkezi → Görünüm (lib/kor theme.*): palet, duvar kağıdı, yazı tipleri, imleç.
  korTheme = (import ./kor { inherit pkgs; }).v.theme;

  # Aktif palet: kor | zixar-main | ergenekon | kanagawa-dragon | clouds-dusk
  inherit (korTheme) palette;

  # Kor Merkezi'nde seçilen duvar kağıdı (lib/wallpapers/<ad>; svg resvg ile basılır). Boş = paletin.
  chosenWallpaper =
    let p = ./wallpapers + "/${korTheme.wallpaper}"; in
    if korTheme.wallpaper == "" then null
    else if pkgs.lib.hasSuffix ".svg" korTheme.wallpaper then
      pkgs.runCommand "kor-wallpaper-${pkgs.lib.removeSuffix ".svg" korTheme.wallpaper}.png" { nativeBuildInputs = [ pkgs.resvg ]; } "resvg ${p} $out"
    else p;

  # Seçenek adı → paket (schema.json'daki listeyle aynı).
  sansFonts = {
    "Lexend" = pkgs.lexend;
    "Inter" = pkgs.inter;
    "Noto Sans" = pkgs.noto-fonts;
    "IBM Plex Sans" = pkgs.ibm-plex;
    "Geist" = pkgs.geist-font;
  };
  monoFonts = {
    "JetBrainsMono Nerd Font" = pkgs.nerd-fonts.jetbrains-mono;
    "FiraCode Nerd Font" = pkgs.nerd-fonts.fira-code;
    "CaskaydiaCove Nerd Font" = pkgs.nerd-fonts.caskaydia-cove;
    "Iosevka Nerd Font" = pkgs.nerd-fonts.iosevka;
    "GeistMono Nerd Font" = pkgs.nerd-fonts.geist-mono;
  };
  cursors = {
    "Kor-macOS" = import ./cursors/kor-macos.nix { inherit pkgs; };
    "Bibata-Modern-Amber" = pkgs.bibata-cursors;
    "Bibata-Modern-Ice" = pkgs.bibata-cursors;
    "phinger-cursors-light" = pkgs.phinger-cursors;
  };

  # Kor duvar kağıdı tasarım tuvalindeki SVG'den basılır (2560x1600, panelin doğal boyutu).
  korWallpaper = pkgs.runCommand "kor-wallpaper.png" { nativeBuildInputs = [ pkgs.resvg ]; } ''
    resvg ${./wallpapers/kor.svg} $out
  '';

  wallpaper = {
    kor = korWallpaper;
    zixar-main = ./wallpapers/kanagawa.png;
    ergenekon = ./wallpapers/bonfire.png;
    kanagawa-dragon = ./wallpapers/kanagawa.png;
    clouds-dusk = ./wallpapers/clouds-dusk.jpg; # pexels, A. Taranenko
  };
in
{
  enable = true;
  polarity = "dark";

  # Saydamlık — tek kaynak; yalnız Stylix hedeflerine uygulanır.
  opacity = {
    applications = 0.92;
    terminal     = 0.85;
    popups       = 0.95;
    desktop      = 1.0;
  };

  base16Scheme = ./schemes + "/${palette}.yaml";

  image = if chosenWallpaper != null then chosenWallpaper else wallpaper.${palette};

  fonts = {
    monospace = {
      package = monoFonts.${korTheme.fontMono};
      name = korTheme.fontMono;
    };
    # Lexend: arayüz varsayılanı (fontconfig sans/serif); Ryoku kabuğu da aynısını kullanır.
    sansSerif = {
      package = sansFonts.${korTheme.fontSans};
      name = korTheme.fontSans;
    };
    serif = {
      package = sansFonts.${korTheme.fontSans};
      name = korTheme.fontSans;
    };
    emoji = {
      package = pkgs.noto-fonts-color-emoji;
      name = "Noto Color Emoji";
    };
  };

  # Ryoku oturumları aynı adı kendi ayar deposundan alır (desktop.cursor.theme).
  cursor = {
    # Kor-macOS (17 Eki 2026): kullanıcı macOS imleci biçimini turuncuyla istedi.
    # macOS biçimleri (apple-cursor), dolgu #d9823f, kontur #16120f; bkz. lib/cursors/kor-macos.nix.
    # Önceki: Bibata-Modern-Amber (bibata-cursors), phinger-cursors-light.
    package = cursors.${korTheme.cursor};
    name = korTheme.cursor;
    size = korTheme.cursorSize;
  };
}
