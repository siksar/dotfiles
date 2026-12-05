# Lutris: tek oyun kütüphanesi (Steam, Epic, GOG, EA, Ubisoft, Battle.net + RPCS3/shadPS4 emülatör oyunları).
# Yapılandırma ~/.local/share/lutris'te tutulur (Lutris ~/.config/lutris YOKSA CONFIG_DIR=DATA_DIR yapar):
# (Eskiden Ryoku oturumu XDG_CONFIG_HOME'u katmanlı dizine çeviriyordu; bu yüzden kütüphane DATA_DIR'de
# tutuldu, düzen korunuyor.) UYARI: ~/.config/lutris'i OLUŞTURMA (elle ya da başka araçla) — Lutris onu
# seçer ve mevcut kütüphane (DATA_DIR) ikiye bölünür.
# Yönetilen ayarlar lutris-sync ile yazılabilir kopyaya birleştirilir (HM salt-okunur symlink'i değil), böylece
# GUI'den değiştirilebilir: "force" anahtarlar (store yolları) her koşuda, "default" yalnız anahtar yoksa yazılır.
# Oyun senkronu: ~/Games/PS3, ~/Games/PS4 ve RPCS3 dev_hdd0/game → Lutris (home/apps/lutris/lutris-sync.py).
{ config, lib, pkgs, inputs, ... }:

let
  home = config.home.homeDirectory;
  system = pkgs.stdenv.hostPlatform.system;

  # PATH'e değil store yoluna bağlı (bkz. emu.nix): oyunlar Lutris'in prefix_command'ı üzerinden gamerun'a girer.
  gamerun = "${import ../../lib/gamerun.nix { inherit pkgs; }}/bin/gamerun";
  emu-run = import ../../lib/emu-run.nix { inherit pkgs; };

  # Emülatör runner'ları emu-run (→ gamerun, dGPU/MangoHud/game-perf) üzerinden açılır; bu yüzden rpcs3/shadps4
  # runner yml'lerinde system.prefix_command YAZILMAZ (çift gamerun sarması olmasın).
  lutris-rpcs3 = pkgs.writeShellScript "lutris-rpcs3" ''
    # Lutris rpcs3 runner'ı: [exe, --no-gui, EBOOT.BIN]
    exec ${emu-run}/bin/emu-run rpcs3 "$@"
  '';

  # Lutris shadps4 runner'ı QtLauncher AppImage için yazılmış: [-e <yol> | -d] -g <klasör> -- --fullscreen true|false.
  # nixpkgs shadps4 0.18.0 yalnız SDL CLI verir: `shadps4 [-g OYUN] [-f true|false]`; -g klasörü kabul eder
  # (src/emulator.cpp: dizinse eboot.bin eklenir). -e burada "konuk env" demek → QtLauncher'ın -e/-d'sini at.
  lutris-shadps4 = pkgs.writeShellScript "lutris-shadps4" ''
    game=""
    fs=""
    extra=()
    post=0
    while [ $# -gt 0 ]; do
      if [ "$post" = 1 ]; then
        case "$1" in
          --fullscreen) fs="$2"; shift; [ $# -gt 0 ] && shift ;;
          *) extra+=("$1"); shift ;;
        esac
        continue
      fi
      case "$1" in
        -e) shift; [ $# -gt 0 ] && shift ;;
        -d) shift ;;
        -g) game="$2"; shift; [ $# -gt 0 ] && shift ;;
        --) post=1; shift ;;
        *) extra+=("$1"); shift ;;
      esac
    done
    if [ -z "$game" ]; then
      echo "lutris-shadps4: oyun yolu (-g) verilmedi" >&2
      exit 2
    fi
    args=(-g "$game")
    [ -n "$fs" ] && args+=(-f "$fs")
    exec ${emu-run}/bin/emu-run shadps4 "''${args[@]}" "''${extra[@]}"
  '';

  # Lutris kendi wine-ge/umu çalışma zamanını indirir (Lutris → Runners → Wine), bu yüzden sistem wine'ı eklenmedi.
  # FHS zaten 32-bit vulkan-loader/libglvnd/gnutls/freetype/alsa/pulse (multiPkgs) ve steam (steamSupport) içerir;
  # burada yalnız eksikler: winetricks (EA App/Ubisoft/Battle.net kurulum betikleri), umu-launcher-unwrapped (FHS içinde
  # iç içe FHS/bwrap açmasın diye sarmasız sürüm; Proton koşucusu umu-run ister), innoextract (GOG kurucuları).
  lutrisPkg = pkgs.lutris.override {
    extraPkgs = p: [
      p.winetricks
      p.umu-launcher-unwrapped
      p.innoextract
    ];
  };

  force = value: { inherit value; mode = "force"; };
  dflt = value: { inherit value; mode = "default"; };

  managedJson = pkgs.writeText "lutris-managed.json" (builtins.toJSON {
    ini."lutris.conf".services = lib.genAttrs [ "steam" "egs" "gog" "ea_app" "ubisoft" "amazon" ] (_: dflt "True");

    yaml = {
      "runners/rpcs3.yml".rpcs3 = {
        runner_executable = force "${lutris-rpcs3}";
        nogui = dflt true;
      };
      "runners/shadps4.yml".shadps4 = {
        runner_executable = force "${lutris-shadps4}";
        emulator = dflt "default"; # -d gelir, sarmalayıcı atar
        fullscreen = dflt true;
      };
      "runners/wine.yml".system.prefix_command = dflt gamerun;
      "runners/linux.yml".system.prefix_command = dflt gamerun;
      # Steam oyunlarının launch options'ı zaten `gamerun %command%` (usr/steam.nix, games.nix): çift sarma yok.
      "runners/steam.yml".system.prefix_command = force "";
    };

    games = {
      ps3_roots = [ "${home}/Games/PS3" ];
      rpcs3_hdd0 = "${config.xdg.configHome}/rpcs3/dev_hdd0/game";
      ps4_roots = [ "${home}/Games/PS4" ];
      rpcs3_runner = "rpcs3";
      ps4_runner = "shadps4";
    };
  });

  python = pkgs.python3.withPackages (ps: [ ps.pyyaml ]);
  lutris-sync = pkgs.writeShellScriptBin "lutris-sync" ''
    # lutris-sync [--config-only | --games-only] [--dry-run] [-v]
    : "''${LUTRIS_SYNC_MANAGED:=${managedJson}}"
    : "''${LUTRIS_SYNC_RUN:=${pkgs.systemd}/bin/systemd-run}"
    export LUTRIS_SYNC_MANAGED LUTRIS_SYNC_RUN
    export LUTRIS_SYNC_SELF="$0" LUTRIS_SYNC_TARGET=${target}
    exec ${python}/bin/python3 -I ${./lutris/lutris-sync.py} "$@"
  '';

  target = config.wayland.systemd.target;
  watched = [
    "${home}/Games/PS3"
    "${home}/Games/PS4"
    "${config.xdg.configHome}/rpcs3/dev_hdd0/game"
  ];
in
{
  home.packages = [
    lutrisPkg
    lutris-sync
  ];

  # Proton-GE / Proton-CachyOS Lutris'in wine runner listesinde görünsün (proton.py WINE_DIR altını tarar).
  # Yalnız alt girdi symlink'i: runners/wine dizini yazılabilir kalır (Lutris kendi wine-ge'sini oraya indirir).
  home.file = {
    ".local/share/lutris/runners/wine/GE-Proton-nix".source = pkgs.proton-ge-bin.steamcompattool;
    ".local/share/lutris/runners/wine/Proton-CachyOS-nix".source =
      inputs.chaotic.packages.${system}.proton-cachyos-bin_edge;
  };

  # Aktivasyon: yapılandırma + oyun senkronu. Başarısızlık aktivasyonu asla düşürmesin.
  # Lutris'in kendi .desktop'ı iGPU env'iyle açılır; oyunlar runner/prefix üzerinden gamerun alır, ek bir şey gerekmez.
  home.activation.lutrisSync = lib.hm.dag.entryAfter [ "writeBoundary" "linkGeneration" ] ''
    run mkdir -p ${home}/Games/PS3 ${home}/Games/PS4
    run ${lutris-sync}/bin/lutris-sync || true
  '';

  # Klasör içeriği değişince senkron. PathChanged yalnız kökün doğrudan çocuklarını görür: yeni oyun klasörü
  # boşken tetiklenir, içine EBOOT/PARAM.SFO kopyalanınca tekrar tetiklenmez. Bu yüzden lutris-sync eksik
  # klasör görürse kendini 30 sn / 2 dk / 10 dk sonra (en çok 3 kez, systemd-run geçici zamanlayıcı) yeniden çalıştırır.
  systemd.user.services.lutris-sync = {
    Unit = {
      Description = "Lutris kütüphane senkronu (PS3/PS4 emülatör oyunları)";
      After = [ target ];
    };
    Service = {
      Type = "oneshot";
      ExecStart = "${lutris-sync}/bin/lutris-sync";
    };
  };

  systemd.user.paths.lutris-sync = {
    Unit = {
      Description = "Oyun klasörleri değişince Lutris senkronu";
      PartOf = [ target ];
      After = [ target ];
    };
    Path = {
      PathChanged = watched;
      Unit = "lutris-sync.service";
    };
    Install.WantedBy = [ target ];
  };
}
