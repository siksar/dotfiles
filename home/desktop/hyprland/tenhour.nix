# 10Hour — sade ikinci rice (25 Eki 2026, kullanıcı Kor'u "abartı" buldu, denemek istedi).
# Kaynak: github.com/Zeibytes/10Hour @ 3733335 — hyprland.lua (görünüm + animasyon),
# rofi (başlatıcı), kitty (Adwaita darker, %70 zemin), hyprlock, çöl duvar kağıdı. Bar 10Hour'un
# waybar'ı değil: üste yapışık dinamik ada (Quickshell, tenhour/island.qml). Kısayollar
# binds.lua'da AYNEN kalır; yalnız Super+Space / Super+Escape adanın yerine rofi'yi açar.
#
# `hypr.rice = "kor"` seçilemez: Kor'un barı/başlatıcısı (Kairos) Ryoku'yla birlikte 5 Kas 2026'da
# kaldırıldı (default.nix assertion'ı); seçenek yalnız bu iletiyi verebilmek için enum'da.
# Palet: siyah-nötr (aşağıda `palette`); theme-sync GTK/mako/kilidi bundan üretir.
{ config, lib, pkgs, osConfig ? { }, ... }:

let
  enabled = (osConfig.desktop.hyprland.enable or false) && config.hypr.rice == "10hour";
  target = config.wayland.systemd.target;
  scripts = import ./scripts.nix { inherit pkgs; };
  mono = config.stylix.fonts.monospace.name; # JetBrainsMono Nerd Font (bar simgeleri de ondan)
  rofi = lib.getExe pkgs.rofi;

  rev = "37333350a76792d90beff191a93fa76b5d9b4fd5";
  wall = pkgs.fetchurl {
    name = "10hour-dunes.jpg";
    url = "https://raw.githubusercontent.com/Zeibytes/10Hour/${rev}/thumb-1920-1414429.jpg";
    hash = "sha256-CvRbe+EqPR8vEcmdkLrUz/uY+IQEAyszXeOxiS1yWYw=";
  };

  # Güç menüsü (Super+Escape, bardaki ⏻).
  powerMenu = pkgs.writeShellScriptBin "tenhour-power" ''
    choice=$(printf '%s\n' "󰌾  Kilitle" "󰀄  Kullanıcı değiştir" "󰍃  Oturumu kapat" "󰤄  Uyku" "󰜉  Yeniden başlat" "󰐥  Kapat" \
      | ${rofi} -dmenu -i -p "Güç:" -theme-str 'listview { lines: 6; }')
    case "$choice" in
      *Kilitle) exec ${pkgs.systemd}/bin/loginctl lock-session ;;
      *Kullanıcı*)
        ${pkgs.systemd}/bin/loginctl lock-session
        for _ in $(${pkgs.coreutils}/bin/seq 15); do
          ${pkgs.procps}/bin/pgrep -x hyprlock >/dev/null && break
          ${pkgs.coreutils}/bin/sleep 0.1
        done
        ${pkgs.coreutils}/bin/sleep 0.25
        exec ${pkgs.systemd}/bin/busctl call org.freedesktop.DisplayManager /org/freedesktop/DisplayManager/Seat0 org.freedesktop.DisplayManager.Seat SwitchToGreeter
        ;;
      *Oturumu*) exec ${lib.getExe pkgs.uwsm} stop ;;
      *Uyku) exec ${pkgs.systemd}/bin/systemctl suspend ;;
      *Yeniden*) exec ${pkgs.systemd}/bin/systemctl reboot ;;
      *Kapat) exec ${pkgs.systemd}/bin/systemctl poweroff ;;
    esac
  '';

  kittyConf = pkgs.writeText "kitty-10hour.conf" ''
    # 10Hour (home/desktop/hyprland/tenhour.nix): Adwaita darker, yalnız Hyprland oturumunda bağlı.
    background_opacity     0.7
    window_padding_width   10
    window_margin_width    0
    # 10Hour kitty varsayılanı: blok imleç, iz yok (Kor: alt çizgi + cursor_trail).
    cursor_shape           block
    cursor_trail           0
    background             #000000
    foreground             #deddda
    selection_background   #1c1c1c
    selection_foreground   #c0bfbc
    url_color              #1a5fb4
    cursor                 #deddda
    cursor_text_color      #000000
    active_border_color    #1e1e1e
    inactive_border_color  #282828
    active_tab_background  #101010
    active_tab_foreground  #fcfcfc
    inactive_tab_background #1c1c1c
    inactive_tab_foreground #b0afac
    color0  #000000
    color1  #ed333b
    color2  #57e389
    color3  #ff7800
    color4  #62a0ea
    color5  #9141ac
    color6  #5bc8af
    color7  #deddda
    color8  #9a9996
    color9  #f66151
    color10 #8ff0a4
    color11 #ffa348
    color12 #99c1f1
    color13 #dc8add
    color14 #93ddc2
    color15 #f6f5f4
  '';

  # fastfetch: 10Hour'un config.jsonc'si (başlıklar "command" türündeydi → kabukta komut diye
  # koşup boş kalıyordu; "custom" düz metin). "de" çıkarıldı: Hyprland'de WM ile aynı satır; logo (fedora.txt) store'dan. ~/.config/fastfetch'e
  # yazılmaz; fish sarmalayıcısı config'i -c ile verir.
  fastfetchLogo = pkgs.fetchurl {
    name = "10hour-fastfetch-logo.txt";
    url = "https://raw.githubusercontent.com/Zeibytes/10Hour/${rev}/fastfetch/fedora.txt";
    hash = "sha256-xy6MZq2+kIYJOrYUxva1OPVS48pibEdnKfZdeTdw1qk=";
  };
  key = k: icon: extra: { type = k; key = icon; keyColor = "white"; } // extra;
  fastfetchConf = pkgs.writeText "10hour-fastfetch.jsonc" (builtins.toJSON {
    logo = {
      source = "${fastfetchLogo}";
      color = { "1" = "white"; "2" = "bright_white"; };
      padding = { top = 1; left = 2; right = 2; };
    };
    display = {
      separator = " ";
      color = { keys = "white"; title = "bright_white"; };
      percent = { type = 1; colorGreen = "white"; colorYellow = "bright_white"; colorRed = "white"; };
    };
    modules = [
      "title" "separator"
      { type = "custom"; format = "─── Hardware ───"; }
      (key "cpu" "󰍛 CPU" { })
      (key "gpu" "󰢮 GPU" { })
      (key "memory" "󰘚 RAM" { })
      (key "disk" "󰋊 Disk" { })
      "break"
      { type = "custom"; format = "─── Software ───"; }
      (key "os" "󰌢 OS" { })
      (key "kernel" "󰒋 Kernel" { })
      # shell modülü üst süreci okur: fetch içinden "…-fetch.py" yazıyordu (25 Eki, canlıda).
      { type = "command"; key = "󰆍 Shell"; keyColor = "white"; text = "fish --version | sed 's/, version//'"; }
      (key "wm" "󰖳 WM" { })
      "break"
      { type = "custom"; format = "─── Network ───"; }
      (key "localip" "󰩟 Local IP" { showIpv6 = false; })
      (key "packages" "󰏖 Packages" { })
      (key "uptime" "󰔚 Uptime" { })
      "break"
      { type = "colors"; symbol = "circle"; }
    ];
  });

  # fetch: dönen 3B NixOS logosu + yukarıdaki fastfetch bilgisi (tenhour/fetch.py). Maske
  # nix-snowflake.svg'den derlemede: '.' boş, '1' açık mavi, '2' koyu mavi.
  snowMask = pkgs.runCommand "nix-snowflake-mask.txt" {
    nativeBuildInputs = [ pkgs.resvg (pkgs.python3.withPackages (p: [ p.pillow ])) ];
  } ''
    resvg -w 112 ${pkgs.nixos-icons}/share/icons/hicolor/scalable/apps/nix-snowflake.svg snow.png
    python3 - <<'PY' > $out
    from PIL import Image
    im = Image.open("snow.png").convert("RGBA")
    C = {"1": (126, 186, 228), "2": (82, 119, 195)}
    for y in range(im.height):
        row = ""
        for x in range(im.width):
            r, g, b, a = im.getpixel((x, y))
            row += "." if a < 128 else min(C, key=lambda k: sum((p - q) ** 2 for p, q in zip((r, g, b), C[k])))
        print(row)
    PY
  '';
  fetch = pkgs.writeShellScriptBin "fetch" ''
    export PATH=${lib.makeBinPath [ pkgs.fastfetch ]}:$PATH
    exec ${lib.getExe pkgs.python3} ${./tenhour/fetch.py} ${snowMask} ${fastfetchConf} "$@"
  '';

  # Siyah tema (25 Eki 2026, kullanıcı: "varsayılan tema siyah, rice'a oturaklı"). Nötr griler,
  # vurgu duvar kağıdındaki kumdan sakin bej (base0D). GTK, mako, kilit theme-sync'ten bunu alır;
  # ada, rofi aşağıda aynı tonları elle kullanır.
  palette = {
    base00 = "000000"; base01 = "0c0c0c"; base02 = "1a1a1a"; base03 = "2e2e2e";
    base04 = "8c8c8c"; base05 = "e6e6e6"; base06 = "f0f0f0"; base07 = "ffffff";
    base08 = "d26a5c"; base09 = "d49a6a"; base0A = "d8c39a"; base0B = "9db48a";
    base0C = "8fb3ae"; base0D = "cdb88f"; base0E = "b89aa6"; base0F = "7d6a52";
  };

  # Ada: "omarchy" = topluluk adası (omarchy-dynamic-island, uyumluluk katmanıyla),
  # "own" = kendi adamız (tenhour/island.qml).
  omarchyIsland = pkgs.fetchFromGitHub {
    owner = "Arjun010011";
    repo = "omarchy-dynamic-island";
    rev = "86f06f96e427408e2beee6a020bfa50850cb556c";
    hash = "sha256-EbzR7ovO+0W5+/nyzvZVw6YU13JwHNPYnAJXcbE0SRM=";
  };
  omarchyIslandShell = pkgs.runCommand "omarchy-island-shell" { } ''
    mkdir -p $out/Commons
    cp -r ${omarchyIsland} $out/plugin
    chmod -R u+w $out/plugin
    rm -rf $out/plugin/tests $out/plugin/assets
    # Ayar: ~/.config/omarchy/shell.json yerine Nix'in JSON'u (ortamdan).
    i=$out/plugin/Island.qml
    sed -i 's|Quickshell.env("HOME") + "/.config/omarchy/shell.json"|Quickshell.env("TENHOUR_ISLAND_CONFIG")|' $i
    grep -q TENHOUR_ISLAND_CONFIG $i   # yukarı akış değişirse derleme dursun
    # Tarih adları: Qt.formatDateTime biçim metniyle yerelden bağımsız (İngilizce) basıyor;
    # Qt.locale() LANG'i (servis ortamı tr_TR) izler → "Pazar, 25 Ekim".
    e=$out/plugin/views/IdleExpanded.qml
    sed -i 's|Qt.formatDateTime(clock.date, "dddd, d MMMM")|Qt.locale().toString(clock.date, "dddd, d MMMM")|' $e
    sed -i 's|Qt.formatDateTime(idleClock.date, "ddd d")|Qt.locale().toString(idleClock.date, "ddd d")|' $i
    grep -q 'Qt.locale().toString(clock.date' $e && grep -q 'Qt.locale().toString(idleClock.date' $i
    # Gecikme (25 Eki 2026, canlıda "animasyonlarda gecikme var"): imleç çıkınca 500 ms bekleyip
    # kapanıyordu → 150; içerik geçişi 40 ms bekleyip kare kare MultiEffect bulanıklığıyla
    # geliyordu → beklemesiz, katmansız; yay 3.4/0.28 gidip gelerek oturuyordu → 5.5/0.45.
    # Yalnız collapseTimer (aynı "interval: 500" MPRIS konum yoklamasında da var, ona dokunma).
    sed -i -e '/id: collapseTimer/{n;s|interval: 500$|interval: 150|}' -e 's|collapseTimer.interval = 500$|collapseTimer.interval = 150|' $i
    sed -i -E 's|SpringAnimation \{ spring: 3\.4; damping: 0\.(28\|3\|32)|SpringAnimation { spring: 5.5; damping: 0.45|' $i
    v=$out/plugin/views/ViewSlot.qml
    sed -i -e 's|PauseAnimation { duration: slot.active ? 40 : 0 }|PauseAnimation { duration: 0 }|' \
      -e 's|layer.enabled: opacity > 0.01 \&\& opacity < 0.99|layer.enabled: false|' $v
    grep -q 'collapseTimer.interval = 150' $i && ! grep -q 'spring: 3.4' $i
    grep -q 'layer.enabled: false' $v && ! grep -q 'active ? 40' $v
    cp ${./tenhour/omarchy-shim}/Color.qml ${./tenhour/omarchy-shim}/Style.qml ${./tenhour/omarchy-shim}/Util.qml $out/Commons/
    cp ${./tenhour/omarchy-shim}/shell.qml $out/shell.qml
  '';
  omarchyIslandConfig = pkgs.writeText "omarchy-island.json" (builtins.toJSON {
    plugins = [{
      id = "omarchy-dynamic-island";
      style = "notch";            # üst kenara yapışık
      background = "black";       # donanım adası gibi saf siyah
      idleFace = "clock";         # dinlenik: yalnız saat (kullanıcı isteği)
      clockFormat = "HH:mm";
      textFont = config.stylix.fonts.sansSerif.name;
      monitor = "eDP-1";
      expandOnHover = false;      # tıkla aç, imleç çıkınca kapanır (hover ile kazara açılma şikâyeti)
      keybind = false;            # ~/.config/hypr/bindings.lua'ya yazmasın (HM Lua config'i)
      notifications = false;      # bildirimler mako'da
      osd = false;
    }];
    disabledPlugins = [ ];
  });
  omarchyIslandTheme = pkgs.writeTextDir "colors.toml" ''
    color2 = "#${palette.base0B}"
    color3 = "#${palette.base09}"
  '';
  islandShell = if config.hypr.tenhourIsland == "omarchy"
    then "${omarchyIslandShell}/shell.qml"
    else "${./tenhour/island.qml}";

  lockLabel = text: size: pos: extra: {
    monitor = "";
    inherit text;
    font_size = size;
    font_family = mono;
    position = pos;
    halign = "center";
    valign = "center";
  } // extra;
in
{
  options.hypr.rice = lib.mkOption {
    type = lib.types.enum [ "kor" "10hour" ];
    default = "10hour";
    description = "UWSM Hyprland rice'ı: 10Hour (siyah dinamik ada + rofi, sade). \"kor\" (Kairos adası) kaldırıldı; seçilirse default.nix assertion'ı düşer.";
  };

  options.hypr.tenhourIsland = lib.mkOption {
    type = lib.types.enum [ "omarchy" "own" "waybar" ];
    default = "omarchy";
    description = "10Hour adası: omarchy-dynamic-island, kendi tenhour/island.qml'imiz ya da eski waybar adası (legacy-bar/bar.nix).";
  };

  options.hypr.ricePalette = lib.mkOption {
    type = lib.types.nullOr (lib.types.attrsOf lib.types.str);
    default = null;
    internal = true;
    description = "Rice'ın base16 paleti (# yok); theme-sync --fixed GTK/mako/kilidi bundan üretir. null = Stylix (Kor).";
  };

  options.hypr.riceWallpaper = lib.mkOption {
    type = lib.types.nullOr lib.types.path;
    default = null;
    internal = true;
    description = "Rice'ın kendi duvar kağıdı (theme-sync --fixed bunu basar); null = Stylix resmi.";
  };

  config = lib.mkIf enabled {
    hypr.riceWallpaper = wall;
    hypr.ricePalette = palette;

    # İmleç: Kor'un turuncu macOS'u yerine aynı biçimlerin özgün siyah-beyazı (apple-cursor);
    # 10Hour tek renkli.
    stylix.cursor = lib.mkForce {
      package = pkgs.apple-cursor;
      name = "macOS";
      size = 24;
    };

    # fastfetch yalnız bu oturumda 10Hour config'iyle; terminal açılışında `fetch` (dönen logo).
    # Ölçüt %t/tenhour-session (tenhour-kitty birimi): ilk denemede uwsm env değişkeniydi,
    # o ancak yeniden girişte gelir → switch sonrası açık oturumda hiç devreye girmedi (25 Eki).
    programs.fish.interactiveShellInit = ''
      if test -e "$XDG_RUNTIME_DIR/tenhour-session"
          function fastfetch --wraps fastfetch --description "fastfetch (10Hour)"
              command fastfetch -c ${fastfetchConf} --pipe false $argv
          end
          # Açılışta logo tuşa dek döner; ilk tuş komut satırına geri konur.
          if set -q KITTY_WINDOW_ID; and test "$SHLVL" -le 2
              set -l kf (mktemp -t tenhour-key.XXXXXX)
              fetch --keyfile $kf
              set -g __tenhour_key (cat $kf)
              rm -f $kf
              if test -n "$__tenhour_key"
                  function __tenhour_key_insert --on-event fish_prompt
                      functions -e __tenhour_key_insert
                      commandline -i -- $__tenhour_key
                      set -e __tenhour_key
                  end
              end
          end
      end
    '';

    # fastfetch: fish işlevi (`command fastfetch`) PATH'ten çağırır; eskiden Ryoku getiriyordu.
    home.packages = [ pkgs.rofi powerMenu fetch pkgs.fastfetch ];

    # --- rofi: 10Hour config.rasi birebir (yazı Nerd sürümü: simge glifleri) -----------------
    xdg.configFile."rofi/config.rasi".text = ''
      configuration {
          modes: "drun";
          sorting-method: "normal";
          show-icons: true;
          matching: "regex";
          drun-match-fields: "name";
          display-run: "menu:";
          display-drun: "Launch:";
      }

      * {
          font: "${mono} 13";
          background-color: transparent;
          text-color: #7a7a7a;
          margin: 0px;
          padding: 0px;
          spacing: 0px;
      }

      window {
          location: center;
          width: 640;
          y-offset: -20;
          border-radius: 12px;
          border: 0px;
          background-color: #000000;
      }

      mainbox { padding: 8px; background-color: #000000; }

      inputbar {
          background-color: #141414;
          border-radius: 6px;
          border: 0px;
          padding: 8px 12px;
          spacing: 8px;
      }

      prompt { text-color: #e6e6e6; background-color: transparent; }

      entry {
          text-color: #7a7a7a;
          placeholder: "search";
          placeholder-color: #7a7a7a;
          background-color: transparent;
      }

      listview {
          background-color: #000000;
          margin: 8px 0 0;
          columns: 1;
          lines: 6;
          fixed-height: false;
      }

      element { padding: 8px 10px; spacing: 6px; border-radius: 6px; }
      element normal.normal, element alternate.normal, element normal.active {
          background-color: #000000;
          text-color: #7a7a7a;
      }
      element normal.urgent, element selected.urgent {
          background-color: #262626;
          text-color: #e6e6e6;
      }
      element selected.normal, element selected.active {
          background-color: #141414;
          text-color: #e6e6e6;
      }
      element-icon { size: 1em; vertical-align: 0.5; background-color: transparent; }
      element-text { text-color: inherit; background-color: transparent; }
      message { margin: 8px 0 0; border-radius: 8px; border: 0px; background-color: #000000; }
      textbox { padding: 8px 16px; background-color: #000000; }
    '';

    # --- dinamik ada ----------------------------------------------------------------------------
    # 25 Eki 2026: önce waybar denendi (10Hour barı → yüzen hap → üste yapışık çentik + drawer);
    # açık hâl tek sıra şeritti, beğenilmedi. Sonra kendi Quickshell adamız (tenhour/island.qml,
    # hypr.tenhourIsland = "own"). Kullanıcı topluluk barlarından omarchy-dynamic-island'ı seçti
    # ("güzele benziyor"): Omarchy kabuğu eklentisi; qs.Commons'u (Color/Style/Util) küçük bir
    # uyumluluk katmanı (tenhour/omarchy-shim) verir, ayar dosyası shell.json yerine aşağıdaki JSON.
    # Kabuk (shell) null → eklenti ayar yazmaz; Omarchy servis devralma çağrıları OMARCHY_PATH
    # olmadığından boşa düşer. Bildirimler ve OSD mako'da kalır (notifications/osd = false).
    # "waybar" seçiliyken ada legacy-bar/bar.nix'in waybar'ı; Quickshell adası kalkmaz.
    systemd.user.services.tenhour-island = lib.mkIf (config.hypr.tenhourIsland != "waybar") {
      Unit = {
        Description = "10Hour dinamik adası (yalnız Hyprland oturumu)";
        PartOf = [ target ];
        After = [ target ];
        ConditionEnvironment = [ "WAYLAND_DISPLAY" "HYPRLAND_INSTANCE_SIGNATURE" ];
      };
      Service = {
        ExecStart = "${lib.getExe pkgs.quickshell} -p ${islandShell}";
        Environment = [
          "TENHOUR_POWER=${lib.getExe powerMenu}"
          "TENHOUR_DND=${lib.getExe scripts.dnd}"
          "BRIGHTNESSCTL=${lib.getExe pkgs.brightnessctl}"
          "MAKOCTL=${pkgs.mako}/bin/makoctl"
          "LOGINCTL=${pkgs.systemd}/bin/loginctl"
          "TENHOUR_FONT=${config.stylix.fonts.sansSerif.name}"
          # omarchy adası: ayarlar, tema renkleri (color2/3: şarj yeşili, uyarı turuncusu).
          "TENHOUR_ISLAND_CONFIG=${omarchyIslandConfig}"
          "TENHOUR_THEME_DIR=${omarchyIslandTheme}"
          "TENHOUR_ACCENT=#${palette.base0D}"
          # Boşluklu değer: systemd Environment= boşlukta böler, tırnak şart.
          "\"TENHOUR_MONO=${mono}\""
          # Qt tarih adları LANG'den (LC_TIME'ı okumaz): "Pazar, 25 Ekim".
          "LANG=tr_TR.UTF-8"
        ];
        Restart = "on-failure";
        RestartSec = 2;
      };
      Install.WantedBy = [ target ];
    };

    # --- kitty: user.conf'un EN SONDA include ettiği rice-session.conf (kitty.nix) ------------
    # kor-session.conf'a bağlanınca Kor Merkezi'nin kor-live.conf'u ondan sonra yüklenip
    # background_opacity 1, alt çizgi imleç ve izi geri yazıyordu (25 Eki 2026, canlıda opak siyah).
    systemd.user.services.tenhour-kitty = {
      Unit = {
        Description = "kitty 10Hour renkleri (yalnız Hyprland oturumu)";
        PartOf = [ target ];
        Before = [ target ];
      };
      Service = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = [
          "${pkgs.coreutils}/bin/ln -sfn ${kittyConf} %h/.config/kitty/rice-session.conf"
          "${pkgs.coreutils}/bin/touch %t/tenhour-session"
        ];
        ExecStartPost = "-${pkgs.procps}/bin/pkill -USR1 -x kitty";
        ExecStop = "${pkgs.coreutils}/bin/rm -f %h/.config/kitty/rice-session.conf %t/tenhour-session";
      };
      Install.WantedBy = [ target ];
    };

    # --- hyprlock: 10Hour yerleşimi, 2560x1600'e ~1.3x büyütülmüş -------------------------
    # Saat 24 saat (10Hour %I 12 saatlikti). Güç düğmeleri alt ortada yan yana (10Hour'unki
    # 1920'ye sabit x'liydi).
    programs.hyprlock.settings = lib.mkForce {
      general = {
        hide_cursor = false; # düğmelere tıklanabilsin
        ignore_empty_input = true;
        immediate_render = true;
      };
      animations.enabled = true;

      background = {
        monitor = "";
        path = "${wall}";
        blur_passes = 2;
        blur_size = 4;
        contrast = 0.8;
        brightness = 0.6;
        vibrancy = 0.16;
        vibrancy_darkness = 0.05;
      };

      shape = {
        monitor = "";
        size = "390, 78";
        color = "rgba(255, 255, 255, .1)";
        rounding = -1;
        border_size = 0;
        position = "0, -65";
        halign = "center";
        valign = "center";
      };

      input-field = {
        monitor = "";
        size = "390, 78";
        outline_thickness = 2;
        dots_size = 0.2;
        dots_spacing = 0.2;
        dots_center = true;
        outer_color = "rgba(255, 255, 255, 0)";
        inner_color = "rgba(255, 255, 255, 0.1)";
        check_color = "rgba(255, 255, 255, 1)";
        fail_color = "rgba(237, 51, 59, 0.6)";
        font_color = "rgb(200, 200, 200)";
        fade_on_empty = false;
        font_family = mono;
        placeholder_text = ''<i><span foreground="##ffffff99">Parola</span></i>'';
        fail_text = "<i>$FAIL · $ATTEMPTS</i>";
        hide_input = false;
        rounding = -1;
        position = "0, -170";
        halign = "center";
        valign = "center";
      };

      label = [
        (lockLabel ''cmd[update:60000] date +"%A, %-d %B"'' 32 "0, 325" { color = "rgba(227, 227, 227, 0.7)"; })
        (lockLabel "$TIME" 156 "0, 195" { color = "rgba(227, 227, 227, 0.7)"; })
        (lockLabel "$USER" 23 "0, -65" { color = "rgba(231, 231, 231, 0.8)"; })
        (lockLabel "<span>󰀄 </span>" 60 "-240, 120" { valign = "bottom"; color = "rgba(255, 255, 255, 0.6)"; onclick = "${pkgs.systemd}/bin/busctl call org.freedesktop.DisplayManager /org/freedesktop/DisplayManager/Seat0 org.freedesktop.DisplayManager.Seat SwitchToGreeter"; })
        (lockLabel "<span>󰤄 </span>" 60 "-80, 120" { valign = "bottom"; color = "rgba(255, 255, 255, 0.6)"; onclick = "${pkgs.systemd}/bin/systemctl suspend"; })
        (lockLabel "<span>󰜉 </span>" 60 "80, 120" { valign = "bottom"; color = "rgba(255, 255, 255, 0.6)"; onclick = "${pkgs.systemd}/bin/systemctl reboot"; })
        (lockLabel "<span>󰐥 </span>" 60 "240, 120" { valign = "bottom"; color = "rgba(255, 255, 255, 0.6)"; onclick = "${pkgs.systemd}/bin/systemctl poweroff"; })
      ];
    };
  };
}
