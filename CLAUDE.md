Tek host `nixos` (AERO X16 EG61H: Ryzen AI 7 350 = 4 Zen5 + 4 Zen5c, 860M + RTX 5060 PRIME), kullanıcı `zixar`. Yorum/commit Türkçe.

Ağaç: `system/` `usr/` = NixOS, `home/` = HM; birbirini import etmez, ortak kod `lib/` (`{ pkgs }:`).
Oturumlar: Hyprland/UWSM (varsayılan, HM rice'ı) ve Ryoku (`system/desktop/ryoku.nix`, katmanlı XDG_CONFIG_HOME). HM servisleri yalnız `wayland-session@hyprland.desktop.target`'a bağlanır.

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

`Documentation/` eski ölçüm defteri: bağlayıcı değil, gerekince oku.
