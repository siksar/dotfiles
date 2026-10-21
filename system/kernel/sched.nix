{ lib, pkgs, ... }:

let
  # Betiklerde tekrar eden iki parça (interpolasyonla gömülü). /nix/store değil:
  # koşan sistemin systemd'siyle konuşmalı.
  systemctl = "/run/current-system/sw/bin/systemctl";
  uidZixar = "UID_ZIXAR=$(${pkgs.coreutils}/bin/id -u zixar 2>/dev/null || echo 1000)";

  # gamemoded user servisi; modül PATH'i pkexec-only linkfarm'a mkForce'lar → mutlak store yolları.
  gameStart = pkgs.writeShellScript "gamemode-start" ''
    ${systemctl} start game-perf.service
  '';
  gameEnd = pkgs.writeShellScript "gamemode-end" ''
    ${systemctl} stop game-perf.service
  '';

  # 0xED oyun profili (2): aero_eg61h platform_profile handler'ı aynı register'ı yazıyor, PPD set'i
  # 0xED'i ezer → her PPD set'inden SONRA. Bedel: sürücü önbelleği EC ile uyuşmaz; gamePerfStop senkronlar.
  # İki çağıran: game-perf başlangıcı ve ExecReload (power-display, oyun ortası fiş geri takılınca).
  gameEd = pkgs.writeShellScript "game-perf-ed" ''
    [ "$(cat /sys/class/power_supply/ACAD/online 2>/dev/null)" = "1" ] || exit 0
    if [ -w /proc/acpi/call ]; then
      echo '\_SB.PCI0.AMW0.WMBD 0 0xED 2' > /proc/acpi/call
      cat /proc/acpi/call > /dev/null
    fi
  '';

  # 0xED profil 2 + fan_mode gaming, yalnız AC (turbo çok gürültülü — kullanıcı isteği, 8 Eki 2026).
  gamePerfStart = pkgs.writeShellScript "game-perf-start" ''
    if [ "$(cat /sys/class/power_supply/ACAD/online 2>/dev/null)" = "1" ]; then
      # Oyun fan eğrisi (gaming). Yazma tutmazsa -EIO (yutulur: yan etki oyunu engellemez).
      F=$(echo /sys/bus/wmi/devices/ABBC0F75-*/fan_mode)
      [ -w "$F" ] && echo gaming > "$F"
      # PPD varsayılan balanced (GPU-öncelik): performance CPU STAPM'ini yükseltip ortak Dynamic Boost
      # bütçesini yer, dGPU ~30W'a düşer. GR_CPUMAX=1 işaret dosyasıyla performance.
      ${uidZixar}
      if [ -f "/run/user/$UID_ZIXAR/gamerun-cpumax" ]; then PROF=performance; else PROF=balanced; fi
      ${pkgs.power-profiles-daemon}/bin/powerprofilesctl set "$PROF" 2>/dev/null || true

      # 0xED oyun profili PPD'DEN SONRA yazılmalı (gameEd).
      ${gameEd}

      # power-saver'dan kalan ~2 GHz scaling_max_freq'i aç ve cpufreq/boost=1 (yalnız AC, oyun başında).
      for C in /sys/devices/system/cpu/cpu[0-9]*/cpufreq; do
        MAX=$(cat "$C/cpuinfo_max_freq" 2>/dev/null) || continue
        CUR=$(cat "$C/scaling_max_freq" 2>/dev/null) || continue
        [ "$CUR" != "$MAX" ] && echo "$MAX" > "$C/scaling_max_freq" 2>/dev/null || true
      done
      B=/sys/devices/system/cpu/cpufreq/boost
      [ -w "$B" ] && [ "$(cat "$B" 2>/dev/null)" != "1" ] && echo 1 > "$B" 2>/dev/null || true
    fi
  '';
  # OYUN ÇIKIŞI: fanı + ACBT'yi geri kuran birim aero-eg61h modülünün aero-power-profile.service'i
  # (modül yoksa `|| true` yutar). Ham 0xED 0 yazma (balanced = 1); platform_profile düğümüne yaz ki
  # EC + sürücü önbelleği senkron kalsın.
  gamePerfStop = pkgs.writeShellScript "game-perf-stop" ''
    # GR_CPUMAX işaret dosyasını ÖNCE temizle: aşağıdaki power-display onu okuyor,
    # kalırsa oyun bitmişken performance'ta bırakır.
    ${uidZixar}
    rm -f "/run/user/$UID_ZIXAR/gamerun-cpumax" 2>/dev/null || true

    # Fan + ACBT: aero-power-profile hesaplar. ExecStopPost'ta birim "deactivating" → is-active başarısız, yazım koşar.
    ${systemctl} start aero-power-profile.service || true

    # 0xED'i platform_profile düğümünden geri getir (ham acpi_call değil: önbellek senkron kalsın).
    PP=/sys/firmware/acpi/platform_profile
    if [ -w "$PP" ]; then
      if [ "$(cat /sys/class/power_supply/ACAD/online 2>/dev/null)" = "0" ]; then
        echo low-power > "$PP" 2>/dev/null || true
      else
        echo balanced > "$PP" 2>/dev/null || true
      fi
    fi

    # CPU tarafı: power-display.service AC/BAT'a göre PPD profilini, 4.5 GHz tavanını
    # ve affinity maskesini geri hesaplar. Sabit yazmıyoruz → AC/BAT CPU kararının sahibi orası.
    ${systemctl} start power-display.service || true
  '';

  # scx 1.1.4 (nixpkgs pin'i 1.1.2): lavd p->scx.slice/dsq_vtime'a doğrudan yazmayı bıraktı
  # (7.3 sched_ext bunu "deprecated" diye her attach'te ~10 satır basıyordu) ve setter'lara geçti.
  # cargoDeps ayrıca verilmeli: overrideAttrs'teki cargoHash vendor türevine yansımıyor.
  # Liste denetimi kapalı: 1.1.4 yeni zamanlayıcılar getirdi (eevdf, mavd, mlfq, nitosis).
  # nixpkgs ≥ 1.1.4 olunca bu override'ı sil.
  # BPF derleyicisi clang 22: cid-form zamanlayıcılar (eevdf, mavd, nitosis) clang < 22'yi reddediyor —
  # arena belleğine memset adres alanı dönüşümü olmadan indiriliyor. Çekirdek de 22 ile (linux.nix).
  scxRustscheds = pkgs.scx.rustscheds.overrideAttrs (o: rec {
    version = "1.1.4";
    src = pkgs.fetchFromGitHub {
      owner = "sched-ext";
      repo = "scx";
      tag = "v${version}";
      hash = "sha256-V+YokID74tDLR1urSeinsX3HePLBP9HFeo/NYMolH1A=";
    };
    cargoDeps = pkgs.rustPlatform.fetchCargoVendor {
      inherit src version;
      pname = "scx_rustscheds";
      hash = "sha256-ZXn8wko5rthNkpu6BaVciKDYb1CXUQvfSmH3iSSjLZ0=";
    };
    env = o.env // { BPF_CLANG = lib.getExe pkgs.llvmPackages_22.clang; };
    doInstallCheck = false;
  });

  # SIGKILL'de game-perf active kalır, fan/affinity yazıcıları susar → canlı gamerun PID'i yoksa durdur.
  gamePerfReap = pkgs.writeShellScript "game-perf-reap" ''
    ${systemctl} is-active --quiet game-perf.service || exit 0

    ${uidZixar}
    STATE="/run/user/$UID_ZIXAR/gamerun.d"

    if [ -d "$STATE" ]; then
      for F in "$STATE"/*; do
        [ -e "$F" ] || continue
        PID="''${F##*/}"
        # Canlı bir gamerun varsa oyun sürüyor — dokunma.
        if kill -0 "$PID" 2>/dev/null; then exit 0; fi
        rm -f "$F" 2>/dev/null || true    # ölü kayıt
      done
    fi

    echo "game-perf sizintisi toplandi (canli gamerun yok)" >&2
    ${systemctl} stop game-perf.service || true
  '';
in
{
  programs.gamemode = {
    enable = true;
    enableRenice = true;
    settings = {
      general = {
        # nice -20: normal sınıfın tepesi, scx_lavd ağırlık olarak onurlandırır. Gerçek RT
        # (SCHED_FIFO, softrealtime) bilinçli yok: scx_lavd'ı bypass eder, busy-loop'ta donma riski.
        renice = 20;
        ioprio = 0;
        inhibit_screensaver = 1;
      };
      custom = {
        start = "${gameStart}";
        end   = "${gameEnd}";
      };
    };
  };
  users.users.zixar.extraGroups = [ "gamemode" ];

  services.scx = {
    enable = true;
    package = scxRustscheds;
    scheduler = "scx_lavd";
    extraArgs = [ "--performance" ];
  };
  systemd.services.scx = {
    wantedBy = lib.mkForce [ ];
    partOf = [ "game-perf.service" ];
    # Upstream StartLimitBurst=2/30s iki hızlı oyun açılışında scx'i kalıcı failed'a düşürür → mkForce.
    startLimitIntervalSec = lib.mkForce 0;
  };

  # Birincil tetikleyici gamerun (systemctl start/stop, referans sayaçlı); gamemode kancaları yedek yol.
  # İki otorite: aynı anda ikisini koşturma.
  systemd.services.game-perf = {
    description = "Oyun performans profili (scx_lavd + 0xED) — gamerun tetikler";
    wants = [ "scx.service" "game-perf-reap.timer" ];
    startLimitIntervalSec = 0;
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${gamePerfStart}";
      ExecReload = "${gameEd}";
      ExecStopPost = [ "${gamePerfStop}" ];
    };
  };

  systemd.services.game-perf-reap = {
    description = "Sızmış game-perf oturumunu topla (canlı gamerun kalmadıysa durdur)";
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${gamePerfReap}";
    };
  };

  # Oyun açıkken 30 sn'de bir topla: Steam'in supervisor'ı (Durdur, süreç ağacı sinyali) gamerun'ı
  # SIGKILL'leyebiliyor → trap koşmaz, fan/scx açık kalırdı (8 Eki 2026, gamescope testinde görüldü).
  # PartOf: game-perf durunca zamanlayıcı da durur; boşta hiç uyanmaz.
  systemd.timers.game-perf-reap = {
    partOf = [ "game-perf.service" ];
    timerConfig = {
      OnActiveSec = "30s";
      OnUnitActiveSec = "30s";
      AccuracySec = "5s";
    };
  };

  services.udev.extraRules = ''
    ACTION=="change", SUBSYSTEM=="power_supply", KERNEL=="ACAD", \
      RUN+="${pkgs.systemd}/bin/systemctl start --no-block game-perf-reap.service"
  '';

  powerManagement.resumeCommands = ''
    ${pkgs.systemd}/bin/systemctl --no-block start game-perf-reap.service
  '';

  # zixar game-perf.service'i şifresiz yönetebilsin.
  security.polkit.extraConfig = ''
    polkit.addRule(function(action, subject) {
      if (action.id == "org.freedesktop.systemd1.manage-units" &&
          action.lookup("unit") == "game-perf.service" &&
          subject.user == "zixar") {
        var verb = action.lookup("verb");
        if (verb == "start" || verb == "stop" || verb == "restart") {
          return polkit.Result.YES;
        }
      }
    });
  '';

  boot.kernelModules = [ "ntsync" ];

  boot.kernel.sysctl = {
    "vm.max_map_count" = 2147483642;  # bazı oyunlar varsayılan 1M'yi aşıyor
  };

  environment.systemPackages = with pkgs; [
    vulkan-tools
    nvtopPackages.full
  ];
  # gamescope burada değil: oyun başına sarmalayıcı lib/gamerun.nix (GR_GS), oturum usr/steam.nix.
}
