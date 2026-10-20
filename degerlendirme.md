# NixOS Kurulumu — Tarafsız Değerlendirme (2026-10-20)

## Yönetici özeti

Genel puan: **6,3 / 10**. Bu değer on branşın doğrulama sonrası puanlarının ortalamasıdır: (6,5 + 5,5 + 6 + 6,5 + 7 + 5 + 6,5 + 7 + 7 + 5,5) / 10 = 62,5 / 10 = **6,25**.

Kurulum, tek kullanıcılı bir dizüstü için olağanüstü ayrıntılı. Kendini belgeleyen yorumları, eval tabanlı bir doğrulama kapısı ve büyük ölçüde ölçümle gerekçelendirilmiş kararları var. `statix` ve `deadnix` temiz, eval hatasız; çekirdeğin build-id'si, PRIME busId'leri, NVIDIA sürücü sürümü ve Zen5/Zen5c topolojisi canlı sistemle birebir eşleşiyor. Kor arka ucu (tek kaynaklı şema, Lua kaçışı, argv ile `pkexec`, atomik yazım) güvenli tasarlanmış. Puanı aşağı çeken sorunlar kod kalitesinde değil, dört kümede toplanıyor:

1. **Felaket kurtarma.** Canlı sistem commit edilmemiş bir ağaçtan üretildi. HEAD ve kilitli `aero-eg61h` rev'i push edilmemiş. Restic yedeği 13 Ekim'den beri her gün sessizce atlanıyor.
2. **Fiziksel ve yerel güvenlik.** Disk şifresiz. Azaltmalar derleme zamanında kapalı. API anahtarı tüm oturum ortamına sızıyor. Syncthing ve CDP uçları 127.0.0.1'de kimliksiz duruyor.
3. **Ölçülmemiş ya da hiç çalışmayan güç kararları.** dGPU hiç uyumuyor ve bu gerileme fark edilmemiş. Lazy RCU parametresi etkisiz. `mitigations=off` ölü.
4. **Bakım yükü.** Seçilmeyen waybar kolu, ölü QML, kullanılmayan niri-glass, iki AERO GUI ve yoğun yerel derleme var.

Bulguların hiçbiri sistemi bugün kırmıyor. Ama tek bir disk arızası son haftaların işini ve sürücü girdisini birlikte kaybettirir.

## Branş puan tablosu

| Branş | Puan (doğrulama sonrası) | Tek cümle | Rapor |
|---|---|---|---|
| 01 Mimari (flake, modül yapısı) | 6,5 (ilk 7,0) | Girdi kararları gerekçeli ve eval/lint kapısı gerçek. Buna karşılık canlı sistem kirli ağaçtan üretilmiş, Kor kapıları arasında gizli bağımlılık var ve `hermesAgent` closure'a ikinci bir glibc getiriyor. | [degerlendirme/01-mimari.md](degerlendirme/01-mimari.md) |
| 02 Çekirdek, zamanlayıcı, bellek | 5,5 (ilk 6,0) | Özel 7.3 + AutoFDO çekirdeği disiplinli kurulmuş. Ama azaltmalar ve sertleştirmeler ölçümsüz kapatılmış, lazy RCU etkisiz ve pil maskesi reponun kendi ölçümüyle çelişiyor. | [degerlendirme/02-cekirdek.md](degerlendirme/02-cekirdek.md) |
| 03 Güç yönetimi ve termal | 6,0 (ilk 6,0) | PPD/EPP tasarımı ve ölçüm altyapısı çok iyi. Ancak dGPU RTD3 gerilemesi (~3,25 W) ve işlevsiz lazy RCU bu altyapıya rağmen fark edilmemiş. | [degerlendirme/03-guc.md](degerlendirme/03-guc.md) |
| 04 Platform, ACPI, sürücüler | 6,5 (ilk 6,5) | SSDT9 yapı zinciri iyi korunuyor. Fakat BIOS güncellemesine karşı çalışma zamanı denetimi yok, PATH'teki OpenRGB yamasız ve fn-bridge gereksiz yere sertleştirmesiz root çalışıyor. | [degerlendirme/04-donanim.md](degerlendirme/04-donanim.md) |
| 05 Grafik yığını ve oyun | 7,0 (ilk 6,0) | Pinleme, game-perf yaşam döngüsü ve güç koordinasyonu sağlam. Kalan sorunlar elle bırakılmış bir `local.env` ayar kayması ve mfgctl'nin anti-cheat kapısı. | [degerlendirme/05-oyun.md](degerlendirme/05-oyun.md) |
| 06 Ağ, gizlilik, güvenlik | 5,0 (ilk 6,0) | DoH zinciri ve sır/store ayrımı iyi. Ama disk şifresiz, API anahtarı oturum ortamına sızıyor, Syncthing ve CDP kimliksiz, yedek hiç çalışmamış. | [degerlendirme/06-ag-guvenlik.md](degerlendirme/06-ag-guvenlik.md) |
| 07 Masaüstü oturumları | 6,5 (ilk 6,0) | UWSM hedef disiplini ve yama doğrulaması iyi. Buna karşılık UWSM rice'ı Ryoku'ya gizlice bağımlı ve ~2.560 satırlık waybar kolu ile niri-glass seçilmeden duruyor. | [degerlendirme/07-masaustu.md](degerlendirme/07-masaustu.md) |
| 08 Özel arayüz kodu (QML, Python, JS) | 7,0 (ilk 6,5) | Kor arka ucu olgun ve güvenli. Pano geçmişinin şifresiz diskte süresiz durması, CDP portu, test yokluğu ve Nix/Python çift doğrulamasının ayrışması puanı düşürüyor. | [degerlendirme/08-arayuz-kodu.md](degerlendirme/08-arayuz-kodu.md) |
| 09 Uygulamalar ve kabuk | 7,0 (ilk 6,0) | Modüller küçük ve kapılı, kabuk ~40 ms. Yedek çalışmıyor, helium politikaları ölü ve fish'in `grep`/`find` takma adları sessizce yanlış sonuç veriyor. | [degerlendirme/09-uygulamalar-kabuk.md](degerlendirme/09-uygulamalar-kabuk.md) |
| 10 Nix daemon, temel, sürdürülebilirlik | 5,5 (ilk 6,0) | GC, optimise ve doğrulama kapısı sağlam. Ama makine dışında çalışan bir kopya yok, rollback belgelenmemiş ve `@wheel` parolasız root eşdeğeri. | [degerlendirme/10-surdurulebilirlik.md](degerlendirme/10-surdurulebilirlik.md) |

## Kesişen temalar

1. **Felaket kurtarma ve tekrarlanabilirlik zayıf (01, 04, 06, 09, 10).**
   - Değerlendirilen drv'nin çıktısı (`3zm1b482…`) `/run/current-system` ile aynı, yani canlı sistem çalışma ağacının kendisi.
   - `system.configurationRevision` tanımlı değil. `warn-dirty = false` (`system/nix.nix:20`) gerekçesiz.
   - HEAD `ahead 1`. Kilitli `aero-eg61h` rev'i `a047d3f` uzak depoda yok.
   - `restic-backups-gdrive` `ConditionPathExists=…/rclone.conf` yüzünden 13-20 Ekim arasında her gün "skipped" oldu. Koşul atlaması başarısızlık sayılmadığı için hiçbir uyarı çıkmadı.
   - AERO Kontrol flake dışında, 8 Eylül'den kalma `gui-env` ile çalışıyor (`usr/aero-eg61h.nix:9`).
2. **Commit edilmemiş iş yığını (01, 04, 10).**
   - Ana depoda ~99 `git status` kaydı var: 56 dosyada +7.928 satır staged, 49 dosyada +2.490/−1.135 satır unstaged. Kor Merkezi'nin tamamı bunların içinde.
   - `~/aero-eg61h` çalışma kopyası kirli (6 değişmiş, 3 izlenmeyen dosya). Bu yüzden menüdeki iki AERO GUI iki ayrı kod sürümünden çalışıyor.
   - `git commit -a` izlenmeyen `mux.rs`'i almaz. `lib.rs` commit edilip kilit güncellenirse derleme o zaman kırılır.
3. **Sessiz başarısızlık ve görünmez durum (01, 04, 05, 07, 08, 09).**
   - Yedek atlaması uyarı vermiyor.
   - `apps.ryoku=false` UWSM barını uyarısız kaldırıyor.
   - Ryoku'nun `optionalApps` listesi yamasız OpenRGB'yi PATH'e koyuyor.
   - SSDT9 guard'ı BIOS'u değil depo dosyasını denetliyor.
   - fish'te `grep -r` çıkış kodu 0 ile yanlış çıktı veriyor.
   - `2215430.local.env` Tsushima'yı repodaki 4x yerine 6x ile açıyor.
   - `fn-bridge.pl:187` hidraw kaybında boş döngüye girer.
   - `cmd_terminal` başarısız switch'te de "çıkış kodu 0" yazıyor.
   - imgborders filtresi kendini doğrulamıyor.
4. **Ölçümle desteklenmeyen ya da hiç çalışmayan performans kararları (02, 03, 06).** CLAUDE.md "ölçüm gerekçedir" diyor, ama birkaç kritik kararın ölçümü ya yok ya da ayar hiç devreye girmiyor:
   - `mitigations=off` için yazılan "~%3-7" kazancın ölçümü yok. Parametre zaten ölü: `CONFIG_CPU_MITIGATIONS=n` olduğu için boot günlüğü "ignoring mitigations" diyor.
   - Lazy RCU'nun "−0,88 W" kazancı bu yapılandırmada mümkün değil, çünkü offload edilmiş CPU yok.
   - Pil maskesi kendi ölçümüne göre Zen5c'de ×1,10 enerji harcıyor.
   - AutoFDO'nun kazancı ölçülmemiş.
   - dGPU RTD3 gerilemesi ölçüm altyapısına rağmen fark edilmemiş.
5. **Yerel güvenlik sınırı varsayılandan geniş (04, 06, 08, 10).** 127.0.0.1 bir UID sınırı değildir; aynı ağ ad alanındaki her süreç bu uçlara ulaşabilir:
   - Syncthing REST'e bir CSRF çereziyle tam erişim var.
   - Chromium CDP 9333 kimliksiz.
   - `NVIDIA_API_KEY` systemd kullanıcı ortamında duruyor.
   - `trusted-users` içindeki `@wheel` parolasız root eşdeğeri ve yazılı gerekçesi geçersiz.
   - fn-bridge root olarak çalışıyor, sertleştirme skoru 9.6 UNSAFE. zapret 7.5 EXPOSED.
   - Disk şifresiz olduğu için 60 kayıtlık pano geçmişi de düz metin duruyor.
6. **Aşırı mühendislik, ölü ve tekrar eden UI'lar (01, 02, 04, 07, 08, 09).**
   - Seçilmeyen waybar/hypr-launcher kolu ~2.560 satır.
   - Ölü Kairos QML zinciri 910-996 satır, ölü `lyrics/Panel.qml` 277 satır.
   - niri-glass 11 Ekim'den beri kullanılmıyor (son oturum 34 sn).
   - ghostty koşulsuz yapılandırılıyor ama kullanılmıyor.
   - İki AERO GUI var; `ryokuBin` üç kopya; üç ayrı `fold` var ve ikisinde `İ` hatası bulunuyor.
   - Kor tip doğrulaması Nix ve Python'da çift yazılmış ve ayrışmış.
   - Dört quickshell süreci toplam ~565 MB Pss kullanıyor.
   - `ryzen_smu` tüketicisi olmadan her açılışta yükleniyor.
   - `lib/theme-standalone.nix` hiçbir yerden referans almıyor.
7. **Yerel derleme ve closure yükü (01, 02, 04, 05, 07, 09, 10).**
   - Elle tutulan 7.3 çekirdeği: 14.688 satırlık taban yaması, 2 MB AutoFDO profili, 722 MB `~/.cache/kernel-afdo`.
   - Diğer yerel derlemeler: NVIDIA override, boşa giden OpenRGB yamalı derlemesi, niri-glass Rust, scx 1.1.4, ryzen_smu.
   - Sistem closure'u 39,9 GB. `hermesAgent`'in follows-sız nixpkgs'i 459 yol / ~3,3 GiB ve ikinci bir glibc getiriyor.
   - chaotic substituter yalnız `steam` kapısında. `dlss5` açık, `steam` kapalıyken Proton yerelde derlenir.
   - 7.3.x güncelleme sinyali yok.
8. **Belge ve yorum kayması (02, 03, 04, 05, 07, 08, 10).**
   - `power.md`'deki %80 şarj limiti, dpm low ve 4.28 W "sert kısıt" kodla çelişiyor.
   - `CLAUDE.md:15`'teki tek otorite tanımı `aero-power-profile`'ı ve PPD'nin pil boost'unu içermiyor.
   - `power-display.nix:52` faili yanlış adlandırıyor; `acpi.nix:12` "build DURSUN" diyor ama durmuyor.
   - Bayat yorumlar: `sched.nix:216` gamescope, `gamerun.nix:96-97` ve `games.nix` çelişkisi, `limine.nix:15` "yedek", `Sys.qml:72` saatleri, `gaming.md:631` lavd iddiası.
9. **Sabit `/home/zixar` yolları (01, 04, 07, 08, 09).** 12 `.nix` eşleşmesi var, artı `schema.json:336` ve `korctl.py:35`. Tek host olduğu için tüm doğrulayıcılar Düşük önemde birleşti.

## En önemli 10 bulgu

Bu listede yalnız doğrulama notlarında teyit edilen ya da doğrulayıcıların ölçerek eklediği bulgular var. Önem doğrulama sonrası değerdir.

| # | Önem | Dosya:satır | Bulgu (branş) | Öneri |
|---|---|---|---|---|
| 1 | Yüksek | `home/apps/backup.nix:100-103`; `flake.nix:56-60`; `flake.lock`; `system/nix.nix:20` | Yapılandırmanın makine dışında çalışan bir kopyası yok. Restic 13-20 Ekim arasında her gün "skipped" oldu ve uyarı çıkmadı. Kilitli `aero-eg61h` rev'i `a047d3f` uzakta yok. Ana depo `ahead 1` ve ~99 kayıt commit edilmemiş. `configurationRevision` yok. (01, 06, 09, 10) | Önce `aero-eg61h`'yi push edin ve girdiyi `github:siksar/aero-eg61h` yapın, sonra ana depoyu tematik commit'lere bölüp push edin. `system.configurationRevision = inputs.self.rev or inputs.self.dirtyRev or null` ekleyin. `rclone config` ile yedeği kurun ya da kurulana kadar `kor.apps.backup`'ı kapatın. Ardından son anlık görüntünün yaşını denetleyen bir sağlık zamanlayıcısı ekleyin. |
| 2 | Yüksek | `hardware-configuration.nix:11-29`; `lsblk` | Kök (ext4) ve 33,5 GB'lık disk swap LUKS ile şifrelenmemiş. `gdrive.pass`, `opencode.env` ve pano geçmişi diskte düz duruyor. (06, 08) | Planlı LUKS2 geçişi yapın; ara adım olarak swap için `randomEncryption`. Aynı geçişte `boot.shell_on_fail`'ı (`power.nix:46`) kaldırın ve `boot.loader.limine.secureBoot.enable`'ı değerlendirin. |
| 3 | Yüksek | `system/kernel/linux.nix:75-90`; `system/kernel/power.nix:21-22` | `CPU_MITIGATIONS`, `MITIGATION_SLS` ve `X86_KERNEL_IBT` derleme zamanında kapalı. `HARDENED_USERCOPY`, `SLAB_FREELIST_HARDENED` ve diğer sertleştirmeler de kapalı. Canlıda spectre_v2, SSB, SRSO ve vmscape "Vulnerable". `mitigations=off` cmdline'ı ölü. "~%3-7" kazancın ölçümü yok. (02, 06) | Ölü parametreyi kaldırın ya da yorumu "derleme zamanı tek otorite, ölçülmedi, bilinçli risk" diye düzeltin. Karar korunacaksa `CPU_MITIGATIONS=y` bir derlemeyle oyun ve derleme A/B ölçümü yapın. |
| 4 | Yüksek | `system/drivers/gpu.nix:47-49`; `Documentation/aerox16/power.md:330` | dGPU bu boot boyunca hiç uyumadı: `runtime_suspended_time=0`, sürücü "Runtime D3 status: Not supported" diyor, P8'de ~3,25 W. Üç pil dönemi ve bir s2idle döngüsü dahil. Eylülde "dGPU suspended" kaydedildiği için bu bir gerileme. Asıl tutucu Zen tarayıcısı, Firefox değil; ama "Not supported" kararı tutucudan bağımsız. (03) | 7.2.11 çekirdekli eski bir generation ile boot edip `/proc/driver/nvidia/gpus/*/power` satırını karşılaştırın. AEROMUX SSDT'nin etkisini ayrıca sınayın. NVRM `status=0x11` hatalarını da aynı karşılaştırmaya katın. |
| 5 | Orta | `home/apps/opencode.nix:27-33`; `home.nix:57-59` | `NVIDIA_API_KEY` `bash -el` profili üzerinden systemd kullanıcı ortamına giriyor (`show-environment`'ta var) ve her uygulamaya miras kalıyor. (06) | Anahtarı yalnız `opencode` sarmalayıcısında yükleyin. `show-environment` ile kalmadığını doğrulayın ve sızdığını varsayarak yenileyin. |
| 6 | Orta | `home/apps/syncthing.nix:12-15`; `~/.local/state/syncthing/config.xml` | Syncthing GUI'sinde parola yok. `GET /` kimliksiz bir CSRF çerezi veriyor; çerez başlıkta gönderilince REST 200 dönüyor. Global announce, relay ve NAT açık. (06) | `settings.gui.user`/`password` tanımlayın (hash store dışında). LAN yetiyorsa `globalAnnounceEnabled`, `relaysEnabled` ve `natEnabled`'ı `false` yapın. |
| 7 | Orta | `home/desktop/hyprland/claude-voice/voice.py:53, 315-316` | Chromium `127.0.0.1:9333`'te kimliksiz CDP açıyor (`/json/version` → 200). Yerel her UID claude.ai oturumuna ve çerezlere erişebilir. (06, 08) | `--remote-debugging-pipe`'a geçin (fd 3/4); en azından rastgele port kullanın. |
| 8 | Orta | `home/desktop/hyprland/kairos.nix:10-11`; `lyrics.nix:9-12`; `ryoku-bridge.nix:16-17`; `configuration.nix:72`; `lib/kor/schema.json:365` | `apps.ryoku=false` varsayılan UWSM oturumundan barı, başlatıcıyı, pano ve duvar kağıdı seçicisini ve şarkı kartını sessizce kaldırıyor. `extendModules` eval'inde island, waybar ve launcher üçü de false çıkıyor. Super+Space/V/M/W kırılıyor. Şema etiketi yalnız SDDM girdisinden söz ediyor. (01, 07) | Ya `assertions`/`warnings` ekleyip şema etiketini düzeltin, ya da `hypr.bar` varsayılanını `ryogami != null` koşuluna göre seçerek waybar'ı gerçek yedek yapın. Waybar kolunun kaderi bu karara bağlı. |
| 9 | Orta | `system/kernel/power.nix:31-32`; `system/kernel/linux.nix:49` | `rcutree.enable_rcu_lazy=1` etkisiz: `rcu_nocbs=` yok, `RCU_NOCB_CPU_DEFAULT_ALL` kapalı, `rcuo*` iş parçacığı 0. Çekirdek kaynağında lazy yalnız offload edilmiş CPU'larda çalışıyor (Kconfig:349-350, tree.c:3202-3205). "−0,88 W" gerekçesi ve `NO_HZ_FULL` gerekçesi bu yüzden geçersiz. (02, 03) | Ya `rcu_nocbs=all` ekleyip `rcuo` iş parçacıklarını doğrulayın ve tek değişkenli boşta W A/B'si yapın, ya da parametreyi ve "0,88 W" yorumlarını kaldırın. Kaldırmak bugünkü davranışı değiştirmez. |
| 10 | Orta | `flake.nix:39-41`; `flake.lock` (`hermesAgent → nixpkgs_4`) | Ryoku'nun `hermesAgent` girdisi follows almıyor ve sistem closure'una `glibc-2.42-67` getiriyor (`system-path → hermes-agent → tirith`). 459 yol, ~3,3 GiB: clang-21-lib 813 MiB, llvm-21-lib 540 MiB. `zen-browser → home-manager_4` başka bir HM revizyonundan modül kullanıyor. (01) | `ryoku.inputs.hermesAgent.inputs.nixpkgs.follows = "nixpkgs"` ekleyin, `nh os build` sonrası `nix path-info -r` ile tek glibc kaldığını ölçün; kırılırsa geri alıp gerekçeyi yorum olarak yazın. `zen-browser.inputs.home-manager.follows` da ekleyin. |

Listeye sığmayan, doğrulanmış diğer Orta bulgular:

- **Donanım (04):** PATH'teki `openrgb` yamasız; `system/desktop/ryoku.nix:161` ikinci bir `pkgs.openrgb` ekliyor. SSDT9 guard'ı BIOS güncellemesini yakalamıyor (`acpi.nix:7-13`). fn-bridge sertleştirmesiz root çalışıyor ve `sysread … or next` boş döngüsü var (`fn-keys.nix:18-42`, `fn-bridge.pl:187`).
- **Çekirdek (02):** pil maskesi Zen5c'de daha fazla enerji harcıyor (`cores.nix:7`, `power-display.nix:80`); 7.3.x güncelleme sinyali yok.
- **Oyun (05):** `2215430.local.env` ayar kayması; mfgctl'de anti-cheat kapısı yok (`mfgctl.py:166-320`).
- **Ağ (06):** zapret 7.5 EXPOSED (`censorship.nix:56-74`).
- **Masaüstü (07):** niri-glass kolu kullanılmıyor (`ryoku.nix:74-121`).
- **Arayüz (08):** pano geçmişi süresiz ve `pruneWeekly` uygulanmıyor (`clipd.py:31-32`); Nix/Python doğrulama ayrışması; test yok.
- **Uygulamalar (09):** helium politikaları okunmayan yolda (`helium.nix:10-15`); fish `grep`/`find` takma adları (`fish.nix:33-34`).
- **Sürdürülebilirlik (10):** `ngc` GC politikasını atlıyor ve rollback belgelenmemiş (`fish.nix:10`); `trusted-users @wheel` (`system/nix.nix:11-12`).

## Güçlü yönler

- **Eval ve lint kapısı gerçek (01, 10).** `scripts/verify-context.sh` sistem ve HM drvPath'ini değerlendiriyor; `statix` ve `deadnix --fail` temiz, eval ~10 sn sürüyor. `statix.toml` kapatılan kuralları gerekçelendiriyor.
- **Girdi kararları yorumda gerekçeli (01).** `flake.nix:27-50` follows ve `flake = false` kararlarını açıklıyor. cachyos girdisi yalnız kaynak yolu olarak kullanılıyor. chaotic'in follows almaması doğru bir karar: kurulu `proton-cachyos` nyx-cache imzalı (05).
- **`lib/kor` tek kaynak ve tipli (01, 08).** Alan tipi denetimi, aralık kırpma ve `lib.warn` ile varsayılana düşme var. `korctl` tarafında Lua kaçışı (`lua_str`), argv ile `pkexec`, atomik yazım, `flock` ve `doctor` (201 alan temiz) var. Uzun işler `systemd-run --user` ile GUI'den bağımsız yürüyor.
- **Fail-loud yama disiplini (02, 04, 07).** `--replace-fail`, sed sonrası `grep -q` ve SSDT9 için yapı zamanı sha256 + OemRev denetimi kullanılıyor. Yama kırılırsa derleme duruyor.
- **Çekirdek kurulumu tutarlı (02).** Canlı config BORE, MZEN5, ThinLTO ve AutoFDO içeriyor ve build-id eşleşiyor. `kernel-afdo.sh` tekrar üretilebilir bir akış. scx boşta hiç başlamıyor. zram + `swappiness=180` + `page-cluster=0` uyumlu.
- **Güç tasarımı ve ölçüm altyapısı (03).** TLP kaldırılıp PPD + amd-pstate-epp'ye geçilmiş. `ppd_apply` EPP'yi geri okuyarak doğruluyor. `psr-idle-watts.sh` ölçüm penceresinde fork yapmıyor, `power-ab.sh` ABBA sırasıyla çalışıyor. PCI/USB runtime PM tek geçişte ayarlanıyor.
- **Oyun yığını (05).** PRIME offload doğru. Dış zip ve tarball'ların hepsi hash ile pinli. game-perf referans sayaçlı ve reaper'ın 17 Ekim'de bir sızıntıyı topladığı journal'da görülüyor. `aero-power-profile` ile `power-display` oyun sırasında koordineli davranıyor.
- **Ağ ve sırlar (06, 09).** `secrets/` git'e ve store'a girmiyor; `{env:NVIDIA_API_KEY}` referansı kullanılıyor. DoH zinciri `~.` ve `block_ipv6` ile kurulu. Canlı sysctl sertleştirmesi doğru. SSH kapalı, Limine düzenleyicisi kapalı. Polkit kuralları unit ve verb bazında dar.
- **Oturum disiplini (07).** HM servisleri `wayland-session@hyprland.desktop.target`'a bağlı. Ryoku servisleri `ConditionEnvironment=RYOKU_SESSION=1` ile korunuyor ve SIGKILL telafisi var.
- **Kabuk ve sürüm sabitleme (09).** `fish -i -c exit` ~40 ms. claude-desktop, antigravity ve jcode hash'leriyle sabit. NIM kancasında zaman aşımı, önbellek ve geri dönüş zinciri var.
- **GC ve daemon (10).** nh GC `--keep-since 4d --keep 3` ile 19 Ekim'de çalıştı; optimise haftalık. `connect-timeout`/`fallback` tanımlı. Limine nesil sayısı şemadan geliyor.

## Çürütülen/abartılı bulunan iddialar

Doğrulayıcıların notlarından:

- **01 Mimari**
  - Önceki notun kirli ağacı "kasıtlı WIP" diye Orta'ya indirmesi yanlıştı: yedek çalışmıyor, push yok, revizyon kaydı yok. Bulgu Yüksek'e geri alındı.
  - "Kor kapıları tip denetiminden geçmiyor" yanlış: `lib/kor/default.nix:22-40` tipleri denetliyor. Sorun tip değil, kapılar arası bağımlılık.
  - "Gereksiz kilit düğümleri fetch/eval maliyetini büyütüyor" genellemesi kısmen yanlış: chaotic HM ve cachyos nixpkgs tembel olduğu için değerlendirilmiyor. Gerçek maliyet yalnız `hermesAgent`'te.
  - Ryoku `outputs` hatasının "çalışma zamanında görüneceği" iddiası yanlış, hata eval'de düşer. `lib/theme.nix:1` "(NixOS + HM)" başlığı yanıltıcı değil, çünkü Stylix `autoImport` açık.
- **02 Çekirdek**
  - "Kendi çekirdeğin bakım maliyeti belgelenmemiş" (Yüksek → Orta): README'de bump listesi var ve 7.3.x geçişi yalnız version + hash değişikliği.
  - `mkForce` sayısı 39, 41 değil. Gereksiz bir mkForce sessiz bozulma yaratmıyor (Orta → Düşük).
  - "scx_lavd Zen5/Zen5c kapasite farkından habersiz" yanlış: scx 1.1.4 kapasiteyi `amd_pstate_prefcore_ranking`'den okuyor.
  - "`-mno-avx` ifadesi fazla genel", "zram 16 GB yanlış" ve "`vm.max_map_count` yanlış dosyada" bulguları silindi.
  - Önceki notun "split_lock yorumu yanlış mekanizma" iddiası da çürütüldü.
- **03 Güç**
  - "Pil dalı boost'u kurmuyor" (Orta) çürütüldü: PPD 0.30'un amd_pstate sürücüsü pilde boost'u kendisi kapatıyor.
  - dGPU'yu tutan süreç Firefox değil Zen. Tarayıcıyı kapatmak tek başına dGPU'yu uyutmaz.
  - ACAD yarışı Orta → Düşük; "fan modu düşer" iddiası yanlış.
  - "Tek otorite yanlış, en az dört yazıcı var" abartılı (Düşük): udev PCI/USB `auto` kuralları AC/BAT kararı değil.
  - "4.28 W sert kısıt `sched.nix` başında yazılı" yanlış.
- **04 Donanım**
  - "İzlenmeyen `mux.rs` GUI derlemesini kıracak" [Yüksek] çürütüldü: narHash kilitli commit ağacıyla aynı.
  - "EC'ye yazan modül kirli ağaçtan geliyor" yanlış. "zixar uinput'a erişemiyor" da yanlış: ACL `user:zixar:rw-`.
  - "`aero-mux set` sonucu doğrulanmıyor" yanlış. `hardware.aero-eg61h.user` seçeneği zaten var.
  - cpio adı, LIBVA/VDPAU ve `wmi.nix` 0600 bulguları Öneri'ye indi.
- **05 Oyun**
  - "aero-power-profile repoda tanımlı değil, üçüncü otorite" çürütüldü: `wmi.nix:6` ile içe aktarılıyor.
  - "mfgctl her açılışta tarıyor" çürütüldü: ölçülen süre 28-30 ms.
  - gamemode Yüksek/Orta → Düşük: bugün gamemode'u tetikleyen bir istemci yok.
  - chaotic follows, gamerun bash, cache anahtarının yeri ve NVIDIA override Orta → Düşük.
  - "MangoHud çift yükleniyor" ve "VA-API değişkenleri NVDEC'i bozar" abartılı.
- **06 Ağ ve güvenlik**
  - Önceki notun "Syncthing REST 403, yerel erişim yok" çürütmesi yanlıştı (403 yalnız CSRF denetimi). "API anahtarı yalnız bash login'de" düzeltmesi de yanlıştı. İki bulgu Orta'ya geri alındı.
  - Firewall Orta → Düşük: `checkReversePath`/`logRefusedConnections` nixpkgs varsayılanı ve arayüz bazlı öneri tek `wlan0` olduğu için geçersiz.
  - Secure Boot Orta → Düşük (disk şifresizken katkısı yok); lanzaboote Limine'e uymuyor.
  - "Zen 5 donanım azaltmaları etkiyi sınırlıyor" desteklenmiyor. "Zapret tüm paketleri okur" yanlış: yalnız akış başına ilk 6 paket.
  - sqm gateway enjeksiyonu pratikte imkânsız.
- **07 Masaüstü**
  - "VRR 6.09→5.40 W belgede yok" yanlış: `power.md:410`'da var.
  - "`hiddenSessions` içinde yanlış ad" yanlış.
  - external-display etkisi `hyprland.nix:28-32`'de uygulanıyor.
  - İki hypridle birimi çakışmıyor.
  - "cliphist yaşayan yol" abartılı.
  - Katman listesini `xdg.configFile`'dan üretme önerisi listenin anlamını ters okuyor.
- **08 Arayüz kodu**
  - CDP'nin "aynı kullanıcı tehdit modeli" gerekçesiyle Düşük'e indirilmesi yanlıştı; Orta'ya geri alındı.
  - `lastPrune` ölü alan değil, Ryoku Go daemon'unun budama saati.
  - "Bilinmeyen tip sessizce varsayılana düşer" yanlış: `lib.warn` uyarı basıyor.
  - "`a.what` argparse choices ile sınırlı değil" ve "`KorCard.qml` depoda yok" iddiaları yanlış.
  - F-9 ölü QML Orta → Düşük.
- **09 Uygulamalar ve kabuk**
  - Zen politikaları, jcode tarball düzeni, brave'in çift `.desktop`'u, NIM `NON_CHAT` regex'i ve "Netflix komutu PATH'te yok" bulguları silindi.
  - Tarayıcı yığını, ghostty ve gamerun bağımlılığı Orta → Düşük.
  - `games.nix` ölçüm tarihçesi Öneri'ye indi: CLAUDE.md ölçüm yorumlarını gerekçe sayıyor.
- **10 Sürdürülebilirlik**
  - "Ses DSP hedef sink'i yok" bir hata değil, UCM profil davranışı.
  - `limine.nix` yorumu config ile çelişmiyor (NVRAM girdisi var); kalan sorun donmuş yedek.
  - ryotunes önbelleği Ryoku upstream modülünden geliyor.
  - `667fa0f` tek konulu bir commit (Yüksek → Düşük).
  - "69 GB store" iddiası doğrulanamadı.
  - Önceki notun aero-eg61h'yi "rev sabitli" diye Orta'ya indirmesi yanlıştı: kilitli rev uzak depoda yok.

## Önerilen yol haritası

### Hemen (ucuz, yüksek etki)

1. **Makine dışı kopya.** `~/aero-eg61h`'de `mux.rs`'i `git add` edin, commit edip push edin. Girdiyi `github:siksar/aero-eg61h` yapın. Ana depoyu tematik commit'lere bölüp push edin (`flake.lock` ayrı commit). `system.configurationRevision` ekleyin; `warn-dirty = false`'ı gerekçelendirin ya da kaldırın. (`flake.nix:56-60`, `system/nix.nix:20`)
2. **Yedek.** `rclone config` ile yedeği kurun ya da `kor.apps.backup`'ı kapatın. Kurmadan önce dışlama listesine `.venv` ve `prefix*/drive_c/windows` ekleyin (~6 GB). Son anlık görüntünün yaşını denetleyen bir sağlık zamanlayıcısı ekleyin. (`home/apps/backup.nix:40-103`)
3. **Yerel sınırlar.** API anahtarını `opencode` sarmalayıcısına taşıyıp anahtarı yenileyin (`opencode.nix:27-33`). Syncthing GUI'sine parola koyun ve announce/relay/NAT'ı kapatın (`syncthing.nix`). CDP'yi `--remote-debugging-pipe`'a çevirin (`voice.py:315-316`).
4. **Rollback.** `ngc` alias'ını `nh clean all --keep 3 --keep-since 4d` yapın (`fish.nix:10`). README'ye geri alma bölümü ekleyin: Limine'den önceki nesil ve `--rollback`. `limine.nix:15` yorumunu düzeltin.
5. **Sessiz yanlışlar.** `~/.config/gamerun/2215430.local.env`'i silin ya da `games.nix`'e taşıyın. fish'teki `grep`/`find` takma adlarını kaldırın; `open` ve `t` kısayollarını düzeltin (`fish.nix:24-34`). Ryoku `optionalApps` listesinden `openrgb`'yi çıkarın ya da yamalı paketi `hiPrio` ile ekleyin (`ryoku.nix:161`).

### Kısa vade

1. **dGPU RTD3 gerilemesi.** 7.2.11 generation ile karşılaştırın, AEROMUX SSDT'yi ayrıca sınayın; ardından tarayıcı RDD tutucusunu ele alın (`gpu.nix:47-49`).
2. **İşlevsiz güç ayarları.** Lazy RCU'yu `rcu_nocbs=all` ile ölçün ya da kaldırın. Ölü `mitigations=off`'u temizleyin. Pil maskesini maskeli ve maskesiz olarak yeniden ölçün (`power.nix:22,31-32`, `cores.nix:7`, `power-display.nix:80`).
3. **Ryoku bağımlılık kararı.** Assertion ve doğru şema etiketi mi, yoksa otomatik waybar yedeği mi, karar verin. Ardından ölü Kairos QML'i ve `lyrics/Panel.qml`'ı silin, `kairos.nix:54` glob'unu açık listeye çevirin. niri-glass'ı kaldırın ya da tabanını sabitleyin.
4. **`hermesAgent` ve `zen-browser` follows deneyi.** Closure'da tek glibc kaldığını ölçün.
5. **Donanım sağlamlaştırma.** SSDT9 için `bios_version` denetimi ekleyin (`acpi.nix`). fn-bridge'i kullanıcı servisine taşıyın ya da sertleştirin; `sysread` hatasında `die` etsin (`fn-bridge.pl:187`).
6. **Güvenlik temizliği.** zapret'e sertleştirme direktiflerini tek tek ekleyip ölçün. `trusted-users`'tan `@wheel`'i çıkarmayı deneyin. mfgctl'e anti-cheat kapısı ekleyin ve `cur is None` durumunda yükseltmeyi reddettirin. iwd `AddressRandomization = "network"` ayarlayın.
7. **Kor kod kalitesi.** `KOR_DRY=1 korctl doctor`'u `verify-context.sh`'a ekleyin. F-1 (`args = {}`), F-29 (`rc=$?`) ve F-30 (ortak `fold`) düzeltmelerini yapın. clipd'de `pruneWeekly` budamasını uygulayın.
8. **Politika ve bağımlılık düzeltmeleri.** helium politikalarını `programs.chromium.extraOpts`'a taşıyın (`theme.nix:16-19`). mc-run ve emu-run'ı `gamerun` store yoluna bağlayın. chaotic substituter'ı `system/nix.nix`'e taşıyın.

### Uzun vade

1. **Disk şifrelemesi.** LUKS2 ile kök ve swap; sonra Limine Secure Boot. `boot.shell_on_fail`'ı kaldırın.
2. **Güvenlik kararını ölçüyle verin.** `CPU_MITIGATIONS=y` ve sertleştirmeli bir derlemeyle A/B yapın; sonucu yoruma tarihli yazın.
3. **Çekirdek bakımı.** kernel.org `releases.json` ile 7.3.x uyarısı ekleyin. "CachyOS final çıkınca 0001'i sil" tetikleyicisini ve AutoFDO profil politikasını README'ye yazın. Tüketicisi yoksa `ryzen_smu`'yu boot yüklemesinden çıkarın.
4. **AERO Kontrol'ü flake içinde paketleyin** (`rustPlatform.buildRustPackage`) ve tek GUI'ye inin; `usr/aero-eg61h.nix` başlatıcısını kaldırın.
5. **Kor doğrulamasını tek kaynağa indirin.** Kuralları `schema.json`'da tanımlayın. `validate`, `to_lua`, `lua_str` ve clipd `serve` için pytest yazın.
6. **Belge senkronu.** `power.md`'nin 1-5, 40, 41, 48 ve 93. satırlarını güncelleyin. `CLAUDE.md:15`'e `aero-power-profile`'ı ve PPD'nin pil boost'unu ekleyin. `power-display.nix:52`, `acpi.nix:12`, `sched.nix:216` ve `gamerun.nix:96-97` yorumlarını düzeltin.
7. **Sadeleştirme.** ghostty'yi bir kapı arkasına alın ya da kaldırın. lyrics kartını adayla birleştirmeyi ölçerek değerlendirin (117 MB Pss). `ryokuBin`'i tek yardımcıya indirin. Sabit `/home/zixar` yollarını `config.home.homeDirectory` ve `hardware.aero-eg61h.user` üzerinden türetin. `lib/theme-standalone.nix`'i silin.
