# ~ → Google Drive (AI Pro 5 TB): restic, rclone arka ucu üzerinden şifreli, artımlı yedek.
# Bildirimsel olmayan iki parça elle bir kez kurulur; eksikken zamanlayıcı sessizce atlar:
#   rclone config                     → "gdrive" adlı drive remote'u (OAuth jetonu rclone.conf'ta yenilenir)
#   ~/.config/restic/gdrive.pass      → depo parolası; kaybolursa yedek açılamaz, ayrıca sakla
# Elle: `restic-gdrive snapshots`, `restic-gdrive mount ~/mnt`; tetik: `systemctl --user start restic-backups-gdrive`.
{ config, lib, pkgs, ... }:

let
  home = config.home.homeDirectory;
  steam = "${home}/.local/share/Steam";
  pass = "${config.xdg.configHome}/restic/gdrive.pass";
  rcloneConf = "${config.xdg.configHome}/rclone/rclone.conf";
  # Ryoku oturumu XDG_CONFIG_HOME'u kendi katmanına çeviriyor; terminal ile servis aynı
  # rclone.conf'u görsün diye yol sabit (--config / RCLONE_CONFIG yine üstün gelir).
  rclone = pkgs.symlinkJoin {
    name = "rclone-pinned";
    paths = [ pkgs.rclone ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = "wrapProgram $out/bin/rclone --set-default RCLONE_CONFIG ${rcloneConf}";
    meta.mainProgram = "rclone";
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
      ConditionPathExists = [ pass rcloneConf ];
      ConditionACPower = true;
    };
    Service = {
      Nice = 19;
      IOSchedulingClass = "idle";
    };
  };
}
