# Kor — UWSM Hyprland oturumunun sabit teması (17 Eki 2026, Claude Design).
# Kaynak: claude.ai "Kor" tasarım sistemi + "Zixar Hyprland" tuvali; hex'ler oradan birebir.
# base16 hâli lib/schemes/kor.yaml (Stylix → GTK, mako, hyprlock, waybar, kenarlık).
# Bu modül Stylix'in taşıyamadıklarını verir: Kairos adasının Material rolleri,
# kitty'nin 16 rengi ve kenarlık gradyanı. Ryoku oturumuna dokunmaz.
#
# `hypr.theme = "ryoku"` eski davranışa döner (palet + duvar kağıdı Ryoku'dan, theme-sync).
{ config, lib, pkgs, osConfig ? { }, ... }:

let
  enabled = osConfig.desktop.hyprland.enable or false;
  kor = config.hypr.theme == "kor";
  target = config.wayland.systemd.target;
  korSet = (import ../../../lib/kor { inherit pkgs; }).v;

  # Terminal: normal / parlak çiftleri (tuvaldeki Terminal artboard'u).
  term = [
    "2c241e" "c8553d" "8f9e5e" "d9a441" "7493a8" "b4778d" "76a69c" "cfc2b2"
    "5c4f45" "e0705a" "a9b877" "ebbd5f" "8fb0c6" "cc93a8" "92c2b7" "efe4d6"
  ];

  # Ryoku Scheme.qml'in okuduğu Material rol seti (camelCase), ~/.cache/ryoku/colors.json biçimi.
  roles = {
    background = "#16120f";
    foreground = "#efe4d6";
    cursor = "#d9823f";
    surface = "#16120f";
    surfaceVariant = "#2c241e";
    surfaceContainerLowest = "#110e0b";
    surfaceContainerLow = "#1d1814";
    surfaceContainer = "#221c17";
    surfaceContainerHigh = "#2c241e";
    surfaceContainerHighest = "#3a3029";
    surfaceTint = "#d9823f";
    inverseSurface = "#efe4d6";
    inverseOnSurface = "#16120f";
    onSurface = "#efe4d6";
    onSurfaceVariant = "#a8998a";
    primary = "#d9823f";
    onPrimary = "#16120f";
    primaryContainer = "#7a4319";
    onPrimaryContainer = "#f7d9bf";
    secondary = "#cfc2b2";
    onSecondary = "#16120f";
    secondaryContainer = "#3a3029";
    onSecondaryContainer = "#efe4d6";
    tertiary = "#b4778d";
    onTertiary = "#16120f";
    tertiaryContainer = "#4a2d38";
    onTertiaryContainer = "#f0d3dd";
    error = "#c8553d";
    onError = "#16120f";
    errorContainer = "#5a2318";
    onErrorContainer = "#f6d0c6";
    outline = "#76685c";
    outlineVariant = "#3a3029";
    shadow = "#000000";
    scrim = "#000000";
  } // lib.listToAttrs (lib.imap0 (i: c: lib.nameValuePair "color${toString i}" "#${c}") term);

  kittyConf = pkgs.writeText "kitty-kor.conf" (''
    # Kor (home/desktop/hyprland/kor.nix) — yalnız Hyprland oturumunda bağlıdır.
    foreground            #efe4d6
    background            #16120f
    cursor                #d9823f
    cursor_text_color     #16120f
    selection_foreground  none
    selection_background  #3a3029
    url_color             #7493a8
    active_border_color   #d9823f
    inactive_border_color #3a3029
  '' + lib.concatImapStrings (i: c: "color${toString (i - 1)} #${c}\n") term);
in
{
  options.hypr.theme = lib.mkOption {
    type = lib.types.enum [ "kor" "ryoku" ];
    default = "kor";
    description = "UWSM Hyprland oturumunun teması: sabit Kor ya da Ryoku'yu canlı izleme (theme-sync).";
  };

  options.hypr.korRoles = lib.mkOption {
    type = lib.types.package;
    readOnly = true;
    default = pkgs.writeText "kor-roles.json" (builtins.toJSON roles);
    description = "Kor'un Material rolleri (theme-sync ada için ~/.cache/hypr-theme/ryoku-colors.json'a yazar).";
  };

  config = lib.mkIf (enabled && kor) {
    # Aktif kenar: turuncu-parlak → turuncu-koyu, 45°. Stylix düz base0D yazar; gradyan tasarımın.
    # Lua API'de gradyan tablo (HL.Gradient); Stylix aynı anahtarı settings.config'e yazar.
    # Renk ve açı Kor Merkezi'nden (Görünüm → Pencere süsleri); kor.after() canlı değeri sonra yine yazar.
    wayland.windowManager.hyprland.settings.config.general."col.active_border" = lib.mkForce {
      colors = map (c: "rgb(${lib.removePrefix "#" c})") [ korSet.hypr.border.active1 korSet.hypr.border.active2 ];
      angle = korSet.hypr.border.angle;
    };

    # kitty: ~/.config/kitty Ryoku'yla ortak. kitty.conf sonda `globinclude user.conf`,
    # user.conf da kor-session.conf'u (sessizce, yoksa atlar) — bağlantı yalnız bu oturumda var.
    systemd.user.services.kor-kitty = {
      Unit = {
        Description = "kitty Kor renkleri (yalnız Hyprland oturumu)";
        PartOf = [ target ];
        Before = [ target ];
      };
      Service = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = "${pkgs.coreutils}/bin/ln -sfn ${kittyConf} %h/.config/kitty/kor-session.conf";
        ExecStartPost = "-${pkgs.procps}/bin/pkill -USR1 -x kitty";
        ExecStop = "${pkgs.coreutils}/bin/rm -f %h/.config/kitty/kor-session.conf";
      };
      Install.WantedBy = [ target ];
    };
  };
}
