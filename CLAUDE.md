Tek host `nixos` (AERO X16 EG61H: Ryzen AI 7 350 = 4 Zen5 + 4 Zen5c, 860M + RTX 5060 PRIME), kullanıcı `zixar`. Yorum/commit Türkçe.

Ağaç: `system/` `usr/` = NixOS, `home/` = HM; birbirini import etmez, ortak kod `lib/` (`{ pkgs }:`).
Oturum: zixar için yalnız Hyprland/UWSM (HM rice'ı). HM servisleri yalnız `wayland-session@hyprland.desktop.target`'a bağlanır.
İkinci kullanıcı `abla`: yalnız macOS temalı KDE Plasma 6 (`system/desktop/plasma.nix`, HM `home/abla/` plasma-manager ile). Plasma SDDM seçicisinde gizli; `login.nix` sessionStart'ı `desktop.plasma.forceUsers`'ı Plasma'ya yönlendirir. `qt.enable` açık kalır (`QT_PLUGIN_PATH`/`QML2_IMPORT_PATH` şart); yalnızca sistem `stylix.targets.qt` ve fontconfig varsayılanları bilerek ezildi.

Doğrulama:
- Eval: `nix eval --raw .#nixosConfigurations.nixos.config.system.build.toplevel.drvPath`; tam kapı `scripts/verify-context.sh`.
- Davranış değişmeyen iş (taşıma, yorum) drvPath öncesi/sonrası eşit olmalı.
- Davranışsal değişiklik: `nh os build`, ardından canlı sistemde ölç (sysfs, `systemd-analyze`, journal). `switch`'i kullanıcı yapar.

Tuzaklar:
- Flake yalnız git'in izlediği dosyayı görür: yeni dosyada önce `git add`.
- `''…''` içi script metnidir, `#` dahil hash'e girer; wmi/openrgb/ryzen-smu/çekirdek değişimi uzun yerel derleme demek.
- `nixfmt`'i ağaç geneline çalıştırma (hizalı yorumlar).
- Güç/CPU yazıcıları (hepsi bu kadar; yenisini ekleme, birine bağla): AC/BAT CPU kararı `power-display.nix` (PPD profili, frekans tavanı, boost, affinity maskesi, WiFi PS); oyun yolu `lib/gamerun.nix` ↔ `sched.nix` game-perf (PPD, 0xED, fan, reload); fan_mode + ACBT aero-eg61h'nin `aero-power-profile`'ı; pilde boost'u PPD'nin kendisi kapatır. Azaltmalar derleme zamanında (`linux.nix`).
- Yorumlardaki ölçümler (W, ms, tarih) gerekçedir. Yeni ölçüm olmadan geri alma; ölçüm eskidiyse yeniden ölç.
- Apple Music: `home/apps/adam.nix` Adam 1.5.0 AppImage'ı sabit SHA ile paketler. Resmi Apple Linux uygulaması değildir; FairPlay/ALAC runtime'ını ilk çalışmada `~/.config/adam/drm/` altına indirir ve Apple hesabı ile ayrı Lossless oturumu ister. `--no-sandbox` Electron ve üçüncü taraf DRM güven riskleri nedeniyle Sidra/Adam'ı Nix'e gömerken kullanıcı onayı olmadan sürüm yükseltme veya otomatik switch yapma. Adam'ın `Lossless` rozeti kaynak codec'i, PipeWire ise decode edilmiş PCM'i gösterir; 24/96 ancak `Hi-Res Lossless` + PipeWire 96 kHz birlikte doğrulanır.

`Documentation/` eski ölçüm defteri: bağlayıcı değil, gerekince oku.
