# ~ → Google Drive (AI Pro 5 TB): restic, rclone arka ucu üzerinden şifreli, artımlı yedek.
# Bildirimsel olmayan iki parça elle bir kez kurulur:
#   rclone config                     → "gdrive" adlı drive remote'u (OAuth jetonu rclone.conf'ta yenilenir;
#                                       kendi OAuth client_id'ni oluşturman gerekir)
#   ~/.config/restic/gdrive.pass      → depo parolası; kaybolursa yedek açılamaz, ayrıca sakla
# Eksikken yedek artık sessizce atlanmaz (eskiden ConditionPathExists 13-20 Ekim'de her gün atladı,
# kimse fark etmedi): ön kontrol servisi "failed" yapar + masaüstü bildirimi + journal uyarısı verir.
# Ayrıca günlük sağlık zamanlayıcısı son başarılı yedeğin yaşına bakar (eşik: maxAgeDays).
# Parola düz dosyada: 0600 olmalı (ön kontrol gevşekse uyarır). Bu depoda sops/agenix yok; tek
# kullanıcılı makinede dosya izni yeterli sayıldı. Parola ~ içinde olduğundan anlık görüntüye de girer
# (zaten şifreli depoda, açılamayan depoda işe yaramaz): kurtarma için parolayı ayrıca sakla.
# Elle: `restic-gdrive snapshots`, `restic-gdrive mount ~/mnt`; tetik: `systemctl --user start restic-backups-gdrive`.
{ config, lib, pkgs, ... }:

let
  home = config.home.homeDirectory;
  steam = "${home}/.local/share/Steam";
  pass = "${config.xdg.configHome}/restic/gdrive.pass";
  rcloneConf = "${config.xdg.configHome}/rclone/rclone.conf";
  stateDir = "${config.xdg.stateHome}/restic-gdrive";
  stamp = "${stateDir}/last-success";
  maxAgeDays = 3;
  # Ryoku oturumu XDG_CONFIG_HOME'u kendi katmanına çeviriyor; terminal ile servis aynı
  # rclone.conf'u görsün diye yol sabit (--config / RCLONE_CONFIG yine üstün gelir).
  rclone = pkgs.symlinkJoin {
    name = "rclone-pinned";
    paths = [ pkgs.rclone ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = "wrapProgram $out/bin/rclone --set-default RCLONE_CONFIG ${rcloneConf}";
    meta.mainProgram = "rclone";
  };
  # Yedekten önce: parola ve rclone.conf var mı? Yoksa sesli başarısız ol.
  preflight = pkgs.writeShellApplication {
    name = "restic-gdrive-preflight";
    runtimeInputs = [ pkgs.libnotify pkgs.coreutils pkgs.gnugrep pkgs.systemd ];
    text = ''
      fail() {
        echo "restic-gdrive: $1" | systemd-cat -t restic-gdrive -p err
        echo "restic-gdrive: $1" >&2
        notify-send -u critical -a restic-gdrive "Yedek ÇALIŞMADI" "$1" || true
        exit 255
      }
      [ -s "${pass}" ] || fail "restic parolası yok: ${pass}"
      [ -s "${rcloneConf}" ] || fail "rclone.conf yok (rclone config ile 'gdrive' remote'u kur): ${rcloneConf}"
      grep -q '^\[gdrive\]' "${rcloneConf}" || fail "rclone.conf içinde [gdrive] remote'u yok"
      mode=$(stat -c %a "${pass}")
      if [ "''${mode: -2}" != "00" ]; then
        echo "restic-gdrive: ${pass} izni $mode, 600 olmalı" | systemd-cat -t restic-gdrive -p warning
        notify-send -a restic-gdrive "Yedek parolası izni gevşek" "${pass} izni $mode; chmod 600 çalıştır." || true
      fi
    '';
  };

  # Yedek başarıyla bitince damga; sağlık kontrolü damganın yaşına bakar.
  markOk = pkgs.writeShellScript "restic-gdrive-mark-ok" ''
    # Tam yol: HM restic birimi Environment=PATH'i yalnız openssh'e indiriyor; çıplak mkdir/touch
    # bulunamaz, başarılı yedek "failed" + OnFailure bildirimi olur, damga hiç yazılmazdı.
    ${pkgs.coreutils}/bin/mkdir -p "${stateDir}" && ${pkgs.coreutils}/bin/touch "${stamp}"
  '';

  onFail = pkgs.writeShellApplication {
    name = "restic-gdrive-onfail";
    runtimeInputs = [ pkgs.libnotify pkgs.systemd ];
    text = ''
      echo "restic-gdrive: yedek başarısız (journalctl --user -u restic-backups-gdrive)" | systemd-cat -t restic-gdrive -p err
      notify-send -u critical -a restic-gdrive "Yedek başarısız" "journalctl --user -u restic-backups-gdrive" || true
    '';
  };

  health = pkgs.writeShellApplication {
    name = "restic-gdrive-health";
    runtimeInputs = [ pkgs.libnotify pkgs.coreutils pkgs.systemd ];
    text = ''
      warn() {
        echo "restic-gdrive: $1" | systemd-cat -t restic-gdrive -p warning
        echo "restic-gdrive: $1" >&2
        notify-send -u critical -a restic-gdrive "Yedek bayat" "$1" || true
        exit 1
      }
      [ -e "${stamp}" ] || warn "hiç başarılı yedek kaydı yok (rclone config kuruldu mu?)"
      age=$(( ( $(date +%s) - $(stat -c %Y "${stamp}") ) / 86400 ))
      [ "$age" -le ${toString maxAgeDays} ] || warn "son başarılı yedek $age gün önce (eşik ${toString maxAgeDays})"
    '';
  };
in
{
  home.packages = [ rclone ];

  services.restic = {
    enable = true;
    backups.gdrive = {
      repository = "rclone:gdrive:restic/nixos";
      passwordFile = pass;
      initialize = true;
      # Servis PATH'i yalnız openssh içerir; restic rclone'u PATH'te arar.
      extraOptions = [ "rclone.program=${lib.getExe rclone}" ];
      rcloneOptions = {
        drive-use-trash = false; # prune'un sildiği paketler çöpte kotayı 30 gün tutmasın
        drive-chunk-size = "64M";
      };

      paths = [ home ];
      exclude = [
        "${home}/.cache"
        "${home}/.local/share/Trash"
        "${home}/.local/share/baloo"
        "${home}/Downloads"
        "${home}/Games" # PS3 imajları; kayıtlar ~/.config/rpcs3'te
        "${home}/nixos-zixar/DLC.7z"
        "${home}/nixos-zixar/result*"

        # Steam: oyunlar yeniden indirilir; userdata + Proton öneklerindeki kullanıcı dizinleri kalır.
        "${steam}/steamapps/common"
        "${steam}/steamapps/shadercache"
        "${steam}/steamapps/downloading"
        "${steam}/steamapps/temp"
        "${steam}/steamapps/compatdata/*/pfx/drive_c/windows"
        "${steam}/steamapps/compatdata/*/pfx/drive_c/Program Files"
        "${steam}/steamapps/compatdata/*/pfx/drive_c/Program Files (x86)"
        "${steam}/ubuntu12_32"
        "${steam}/ubuntu12_64"
        "${steam}/steamrt64"
        "${steam}/package"
        "${steam}/appcache"
        "${steam}/depotcache"
        "${steam}/logs"
        "${steam}/config/htmlcache"

        # Minecraft: yeniden indirilen kütüphane/varlıklar
        "${home}/.local/share/PrismLauncher/libraries"
        "${home}/.local/share/PrismLauncher/assets"
        "${home}/.local/share/PrismLauncher/cache"
        "${home}/.local/share/PrismLauncher/meta"

        # Ad bazlı önbellekler (Chromium/Electron tabanlılar, araç zincirleri)
        "Cache"
        "Code Cache"
        "GPUCache"
        "CacheStorage"
        "ScriptCache"
        "node_modules"
        ".venv" # Python sanal ortamları (facefusion CUDA tekerlekleri tek başına ~3 GB)
        "__pycache__"
        ".mypy_cache"
        ".pytest_cache"
        ".ruff_cache"
        ".direnv"
        "${home}/Projects/facefusion/.assets" # indirilen modeller ~1,4 GB
        "${home}/.local/share/dlssnr/prefix*/drive_c/windows" # Wine önekleri ~1,3 GB
        "drive_c/windows" # Steam dışındaki her Wine/Proton öneki (ad sonu eşleşmesi)
        "${home}/.npm"
        "${home}/.cargo/registry"
        "${home}/.config/Deezer"
        "${home}/.config/deezer-enhanced"
        "${home}/steam-*.log"
      ];

      pruneOpts = [
        "--keep-daily 7"
        "--keep-weekly 4"
        "--keep-monthly 12"
      ];

      timerConfig = {
        OnCalendar = "daily";
        Persistent = true;
        RandomizedDelaySec = "1h";
      };
    };
  };

  systemd.user.services.restic-backups-gdrive = {
    Unit = {
      # ConditionPathExists kaldırıldı: koşul sessizce atlıyordu. Eksikse ön kontrol (ExecCondition, çıkış 255) servisi başarısız kılar.
      ConditionACPower = true;
      OnFailure = [ "restic-gdrive-onfail.service" ];
    };
    Service = {
      Nice = 19;
      IOSchedulingClass = "idle";
      # ExecCondition: çıkış 255 = unit "failed" (1-254 sessiz atlama olurdu); ExecStartPre HM modülünün.
      ExecCondition = [ (lib.getExe preflight) ];
      ExecStartPost = [ "${markOk}" ];
    };
  };

  systemd.user.services.restic-gdrive-onfail = {
    Unit.Description = "restic-gdrive başarısızlık bildirimi";
    Service = {
      Type = "oneshot";
      ExecStart = lib.getExe onFail;
    };
  };

  # Sağlık: son başarılı yedek maxAgeDays günden eskiyse bildir (servis failed olur).
  systemd.user.services.restic-gdrive-health = {
    Unit.Description = "restic-gdrive son yedek yaşı denetimi";
    Service = {
      Type = "oneshot";
      ExecStart = lib.getExe health;
    };
  };
  systemd.user.timers.restic-gdrive-health = {
    Unit.Description = "restic-gdrive sağlık denetimi (günlük)";
    Timer = {
      OnCalendar = "daily";
      Persistent = true;
      RandomizedDelaySec = "30m";
    };
    Install.WantedBy = [ "timers.target" ];
  };
}
