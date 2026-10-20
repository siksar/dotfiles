# Grafik yığını ve oyun

## Kapsam (incelenen dosyalar)

Depo: `/home/zixar/nixos-zixar`. Salt-okunur inceleme; hiçbir izlenen dosya değiştirilmedi, build/switch yapılmadı, yalnızca eval ve sysfs/procfs/systemctl/journal okuması yapıldı.

- `system/drivers/gpu.nix` (70 satır): NVIDIA open, PRIME offload, özel `nvidia` paketi, Mesa/VA-API ortam değişkenleri
- `lib/gamerun.nix` (416 satır): ortak oyun sarmalayıcısı (PRIME, Vulkan seçimi, DXVK/NVAPI DRS, MFG, DLSS 5, Smooth Motion, lsfg, MangoHud, gamescope, taskset, game-perf sayacı)
- `lib/mfg.nix` (68 satır): Streamline ve OptiScaler fetch/derivasyonları, lsfg explicit manifesti
- `lib/mfg/mfgctl.py` (450 satır): Streamline yükseltme, OptiScaler kurulum/kaldırma, durum
- `lib/dlssnr.nix` (151 satır): DLSS 5 Vulkan katmanı, yardımcı, Proton sarmalayıcısı
- `usr/steam.nix` (53 satır): Steam, Proton-GE/CachyOS, gamescope oturumu, chaotic önbelleği, udev/uinput
- `usr/dlss5.nix` (22 satır): DLSS 5 paket bağlaması
- `home/apps/games.nix` (102 satır): oyun başına `gamerun/<appid>.env` ve MangoHud ayarları
- `home/apps/emu.nix` (29 satır), `home/apps/minecraft.nix` (39 satır): emu-run, mc-run
- `system/kernel/sched.nix` (217 satır): game-perf, gamemode, scx, polkit, reaper
- `scripts/diag-game.sh` (93 satır), `scripts/verify-dlss-dll.sh` (104 satır)
- `flake.nix:28-45` (chaotic girdisi), `flake.lock` (nixpkgs düğümleri)
- Bağlam için: `system/kernel/power-display.nix:46,77`, `system/arch/aerox16/wmi.nix` (aero-eg61h modülü), `system/kernel/linux/nvidia-open-7.3-dmem-cgroup.patch` (varlık), `Documentation/gaming.md:77-87`, `configuration.nix:104` (jq)

Canlı kontroller: `/proc/driver/nvidia/version` (615.71.09), `nix eval .#...hardware.nvidia.package.version` (615.71.09, eşleşiyor), `systemctl is-active game-perf scx` (ikisi de inactive), `/sys/kernel/sched_ext/state` (disabled), PCI kimlikleri (`0000:65:00.0` = `1002:1114`, `0000:64:00.0` = `10de`), `~/.config/gamerun/` içeriği, `mfgctl status` (üç oyun), gamemoded ve game-perf journal kayıtları, Vulkan layer manifestleri, `/nix/store/...mangohud-0.8.4/bin/mangohud` sarmalayıcısı. Oyun çalıştırılmadı; FPS/ms/W ölçüm yorumları yeniden üretilemedi.

## Genel yargı

Grafik yığını teknik olarak ciddi bir iş: PRIME offload doğru kurulmuş, NVIDIA sürücüsü canlı sistemde değerlendirilen sürümle birebir eşleşiyor, dış tarball ve zip bağımlılıklarının hepsi sabit hash ile pinli, game-perf için referans sayaçlı bir yaşam döngüsü ve sızıntı toplayıcı (reaper) var; reaper'ın gerçekten çalıştığı journal'da görülüyor (17 Eki 22:32:03 "game-perf sizintisi toplandi"). Güç yazarları arasında koordinasyon kodda mevcut: `aero-power-profile` (aero-eg61h modülü) game-perf aktifken fan kipini yazmıyor, `power-display` oyun sırasında affinity'ye dokunmuyor. Yorumların büyük kısmı gerekçe taşıyor ("ÖLÇÜLMEDİ" diye açıkça işaretlenmiş alanlar dahil). Canlı durum temiz: boşta game-perf ve scx kapalı, sched_ext devrede değil.

Zayıf taraf bakım yükü ve ayar kayması. `gamerun.nix` 416 satırlık bash (shellcheck ile ölçüldüğünde neredeyse temiz, ama shellcheck build'e bağlı değil). Panel sabitleri birkaç yerde elle tekrarlanıyor (tek host için düşük risk). Bazı yorumlar eskimiş (`sched.nix:216` gamescope, `emu.nix:6-8` gamemode). En somut sorun canlı sistemde: elle bırakılmış `~/.config/gamerun/2215430.local.env` Tsushima'yı repodaki `GR_MFG=4` yerine `GR_MFG=6` ile çalıştırıyor, yani etkin ayar repo kararından ve repo yorumlarından sapmış durumda.

Oyun dosyalarına müdahale tarafında `mfgctl`'de anti-cheat kapısı yok (Orta; opt-in, hedef oyunlar tek kişilik). gamemode `custom.end` kancası game-perf'i sayaç dışında durdurabiliyor; ama bugün bunu tetikleyen bir istemci yok (Düşük; Prism açılışta gamemoded'u yalnız D-Bus ile uyandırıyor, oyun kaydetmiyor).

Puan: **7/10**. Mimari, pinleme ve güç koordinasyonu güçlü; kalan sorunlar çoğunlukla bakım/yorum düzeyinde. Kritik veya Yüksek bulgu yok; iki Orta bulgu (mfgctl anti-cheat kapısı, Tsushima ayar kayması) öncelikli.

## Güçlü yönler

- **PRIME offload doğru kurulmuş.** `system/drivers/gpu.nix:51-58` `offload.enable`, `enableOffloadCmd`, `nvidiaBusId = "PCI:100:0:0"` ve `amdgpuBusId = "PCI:101:0:0"`; `games.nix:74` `pci_dev = "0000:64:00.0"` ile decimal 100 = hex 0x64 tutarlı. Canlıda `0000:64:00.0` NVIDIA (`0x10de`), `0000:65:00.0` `1002:1114` (gamerun/gamescope'taki `igpuVk` ile aynı).
- **Sürücü sürümü eval ile canlı sistem arasında birebir eşleşiyor** (615.71.09). Yerel `nvidia` override'ı (`gpu.nix:22-44`) gerekçesini ve geri alma koşulunu (`615.78+`) yazıyor; eval'deki sürüm 615.71.09 olduğu için patch bugün gerçekten gerekli.
- **Dış bağımlılıklar sabit hash ile pinli**: Streamline zip (`lib/mfg.nix:24`), OptiScaler zip (`lib/mfg.nix:43`), DLSS5 tarball (`lib/dlssnr.nix:37`), scx kaynağı ve cargo vendor (`system/kernel/sched.nix:85,90`).
- **Proton-CachyOS gerçekten önbellekten geliyor**: kurulu `proton-cachyos` store yolu `nyx-cache.chaotic.cx` imzası taşıyor; `flake.nix:33`'teki "follows EKLEME" gerekçesi geçerli.
- **DLSS 5 ve lsfg katmanları izole.** `lib/dlssnr.nix` manifesti implicit ama `enable_environment: VKLayer_DLSS5=1` ister; `lsfg-vk` manifesti `lib/mfg.nix:61-67` içinde `disable_environment` silinip explicit yapılmış, yalnız gamerun `VK_INSTANCE_LAYERS` ile çağırıyor.
- **Game-perf yaşam döngüsü sağlam.** PID dosyalı referans sayacı, ölü kayıt temizliği ve `trap` ile çıkış temizliği (`lib/gamerun.nix:335-346, 373-394`); Steam'in SIGKILL senaryosu için 30 sn'lik reaper zamanlayıcısı (`sched.nix:171-190`) ve resume/AC udev kancaları. Steam FHS sarmalayıcısında `--unshare-pid` yok, yani gamerun'ın yazdığı `$$` ana makine PID'i ve root reaper'ın `kill -0` denetimi doğru çalışıyor. Polkit kuralı yalnız `game-perf.service` ile sınırlı (`sched.nix:193-204`).
- **Güç yazarları koordineli.** `aero-power-profile` (`~/aero-eg61h/nix/aero-eg61h.nix`, `system/arch/aerox16/wmi.nix:6` ile içe aktarılıyor) `systemctl is-active game-perf` ise fan kipini yazmıyor; `power-display.nix:72-77` oyun sırasında affinity'ye dokunmuyor; `game-perf-stop` CPU tarafını `power-display.service`'e devrediyor.
- **taskset "ilke A"**: maske önce kuru çalıştırılıyor, geçersizse oyun düşürülmüyor (`lib/gamerun.nix:308-313`).
- **mfgctl güvenli varsayılanlar**: mevcut `dxgi.dll` başka bir modsa dokunmuyor (`mfgctl.py:265-267`), Streamline yedeği `.mfg-sl-backup/<sürüm>/` altına alınıyor (`mfgctl.py:181-186`), `sl-restore` ve `opti remove` tersini yapıyor (`mfgctl.py:201-215, 323-337`). Tarama maliyeti ihmal edilebilir: Tsushima dizininde `mfgctl opti active` 28 ms ölçüldü.
- **Ölçüm belirsizliği açıkça işaretli**: `gamerun.nix:233` "ÖLÇÜLMEDİ", `usr/dlss5.nix:7-8` "(ölçülmedi)", `gamerun.nix:224-225` bilinen KCD kilitlenmesi.
- **Yerel `sched_ext` kullanımı**: `scx` `--performance` ile, `wantedBy` boşta kapalı (`sched.nix:136-147`), başlatma limiti kaldırılmış (`sched.nix:146`). nixpkgs pin'i scx 1.1.2'de, override 1.1.4; gerekçe yorumda.

## Bulgular

**[Orta] Elle bırakılmış `2215430.local.env` Tsushima'nın etkin ayarını repodan saptırıyor** (doğrulamada eklendi) — `~/.config/gamerun/2215430.local.env` (18 Eki 23:32, HM yönetmiyor): `# Claude 18 Eki — DLSS 5 (OptiScaler NR) açıkken 6x; games.nix kalıcı ayarı 4x` ve `GR_MFG=6`. `lib/gamerun.nix:45` okuma sırasında `.local.env` önce okunduğu ve "önce tanımlanan kazanır" kuralı geçerli olduğu için (`:52`) Tsushima bugün `GR_MFG=4` değil `GR_MFG=6` ile açılıyor. Gerekçesi olan OptiScaler NR kurulumu artık yok (`mfgctl status 2215430`: yalnız Streamline 2.14.16, OptiScaler yok). Repo yorumları 6x için "154/26" ve "4x+ … gecikmeyi ağırlaştırıyor" diyor (`games.nix:44-48`). Yani kullanıcı repodaki kararı değil, unutulmuş bir deneme dosyasını çalıştırıyor. gamerun her okunan dosyayı `gamerun: ayar: …` ile stderr'e yazıyor, ama bu Steam konsol logunda kalıyor. **Öneri:** Dosyayı sil ya da bilinçli bir kararsa `games.nix`'e taşı; `scripts/diag-game.sh`'e `*.local.env` varlığını raporlayan bir satır ekle. Yanında duran `*.env.hm-backup` artıklarını da temizle.

**[Orta] mfgctl oyun dosyalarını anti-cheat kontrolü olmadan değiştiriyor** — `lib/mfg/mfgctl.py:166-198` (sl_upgrade), `lib/mfg/mfgctl.py:259-320` (opti_install), `lib/gamerun.nix:120-136` (otomatik tetik) — Araç AppID verilen herhangi bir Steam oyununun `sl.*.dll` dosyalarını değiştirip `dxgi.dll` proxy'si yerleştirebiliyor; `gamerun` GR_MFG 3-6 ya da `dyn*` ayarlıysa açılışta `sl-upgrade` çağırıyor (`GR_SL_UPGRADE` varsayılanı `1`). `mfgctl.py:42`'deki `easyanticheat` yalnız exe seçimini filtreliyor. Risk sınırlı: otomatik yol oyun başına opt-in (bugün yalnız Tsushima'da GR_MFG var, `default.env` yok), `sl-upgrade` NVIDIA imzalı resmî DLL'leri koyuyor; asıl riskli olan imzasız `dxgi.dll` proxy'si ve o yalnız elle `opti install` ile kuruluyor. Hedef oyunlar (Tsushima, KCD, Sekiro) tek kişilik. Yan kusur: `pe_version` oyunun interposer sürümünü okuyamazsa (`cur = None`) `--min` denetimi atlanıp koşulsuz yükseltme yapılıyor ve yedek `.mfg-sl-backup/?/` adlı dizine gidiyor (`mfgctl.py:174-181`). **Öneri:** `opti install` ve `sl-upgrade` öncesi oyun kökünde `EasyAntiCheat`, `BattlEye`, `vgk`/`Vanguard`, `EOSSDK` izlerini tara; bulunursa reddet, yalnız açık bir bayrakla geçir. `cur is None` durumunda yükseltmeyi reddet.

**[Düşük] gamemode `custom.end` kancası game-perf'i referans sayacı olmadan durduruyor** (Yüksek/Orta'dan düşürüldü) — `system/kernel/sched.nix:10-15`, `:118-133`, `:134` — gamemode bağlantısı doğrudan `systemctl stop game-perf.service` çağırıyor; gamerun'ın PID sayacına bakmıyor. Bir libgamemode istemcisi oyun kaydedip bitirirse hâlâ çalışan gamerun'ın fan/0xED/scx ayarları sökülür. Canlı kanıt: `gamemoded` 17 Eki 15:30:33'te Prism Launcher açılışıyla aynı saniyede D-Bus ile etkinleşti (kanca erişilebilir), ama Prism'in GameMode seçeneği kapalı, Heroic yapılandırması yok ve journal'da gamemode kaynaklı bir game-perf başlat/durdur kaydı yok. Yani bugün tetikleyici yok; zarar da kalıcı değil (yalnız profil oyun ortasında düşer). Yorum `sched.nix:149-150` "İki otorite: aynı anda ikisini koşturma" diyor ama bunu kod zorlamıyor. Ayrıca `general.renice = 20` gamemode'un en agresif değeri (nice −20) ve bitişik yorum (`:124`) yanlış satırda duruyor. **Öneri:** `programs.gamemode.enable = false` ve `extraGroups`'taki `gamemode` satırını kaldır (Ryoku `optionalApps`'teki `gamemode` paketi ayrıca kurulu kalır, kancasız zararsız); gerekiyorsa `custom.end` içinde `game-perf-reap` benzeri sayaç denetimi çalıştır.

**[Düşük] Tsushima ayarında yorumlar tek karar anlatmıyor** — `home/apps/games.nix:36-52`, `:56` (`GR_MFG=4`), `lib/gamerun.nix:96-97` — `games.nix` yorumu zaman çizgisi olarak okununca kodla tutarlı ("en akıcısı FG KAPALI … aynı gece temiz ölçümle MFG 4x'e geçildi"; `GR_MFG=4` + `fg = "0"` = oyun içi FG açık, Smooth Motion kapalı). Ama `gamerun.nix:96-97` "5060 Laptop'ta tatlı nokta 2x–3x ya da dyn:3" diyerek bu kararla çelişiyor; `games.nix:40` "kullanıcı gecikme fark etmedi" ile `:47-48` "4x+ … gecikmeyi ağırlaştırıyor" farklı kip/preset ölçümlerinden geliyor ve bağlam yazılmamış. Etkin ayar ise üstteki bulgudaki `local.env` yüzünden 6x. **Öneri:** Son kararı tek cümleyle `games.nix`'e yaz, `gamerun.nix:96-97`'yi genel bir not olarak yeniden ifade et, ham ölçüm satırlarını `Documentation/gaming.md`'ye taşı.

**[Düşük] `sched.nix:216` gamescope yorumu eskimiş** (Orta'dan düşürüldü: tek satırlık yorum, davranış etkisi yok) — `system/kernel/sched.nix:216` "gamescope bilinçli yok: bu hibritte çöküyor." — `lib/gamerun.nix:6-8` eski çöküşün cihaz seçimi olduğunu yazıyor, `usr/steam.nix:20-37` gamescope oturumunu ve `programs.gamescope.enable = true`'yu tanımlıyor, `lib/gamerun.nix:281-293` gamescope sarmalayıcısı var. **Öneri:** Satırı sil.

**[Düşük] Panel/donanım sabitleri birkaç yerde elle tekrarlanıyor** (Orta'dan düşürüldü: tek host, sabit dizüstü paneli, değerler canlıda doğrulandı) — `lib/gamerun.nix:16` ve `usr/steam.nix:23` (`1002:1114`); `lib/gamerun.nix:282` ve `usr/steam.nix:24` (`-W 2560 -H 1600 -r 165`); `home/apps/games.nix:74` (`0000:64:00.0`) ve `system/drivers/gpu.nix:56` (`PCI:100:0:0`). **Öneri:** İstenirse `lib/hw.nix` benzeri tek kaynak; acil değil.

**[Düşük] gamerun.nix bash betiği shellcheck'e bağlı değil** (Orta'dan düşürüldü: ölçüldüğünde betik neredeyse temiz) — `lib/gamerun.nix:20` (`writeShellScriptBin`), `:52` (`eval`), `:292` — Kurulu betikte (`/nix/store/…-gamerun/bin/gamerun`) shellcheck 0.11 yalnız şunları buldu: bir SC2155 uyarısı (`export DLSSNR_SHM=$(…)`, `:208`), iki "kullanılmayan fonksiyon" notu (trap ile çağrılan `gr_forward`/`gr_cleanup`, yanlış pozitif) ve **`:292`'deki `# shellcheck disable=SC2086 — …` yönergesinin bozuk olması (SC1125)**: yönergeden sonra gelen açıklama metni yüzünden shellcheck onu hiç uygulamıyor. `:52`'deki `eval` güvenli (`:51` anahtarı `[A-Za-z0-9_]` ile süzüyor); yalnız okunabilirlik sorunu. **Öneri:** `:292` yönergesini `# shellcheck disable=SC2086  # bayrak listesi…` biçimine çevir; `eval` yerine `[ -n "''${!GR_K+x}" ]`. `writeShellApplication`'a geçilecekse `bashOptions = [ "nounset" ]` ver: varsayılan `errexit`/`pipefail`, "yan etki başarısızsa oyun yine açılır" tasarımını bozar.

**[Düşük] chaotic girdisi nixpkgs'i takip etmiyor** (Orta'dan düşürüldü: gerekçe doğrulandı) — `flake.nix:33-34`, `flake.lock` (`chaotic.inputs.nixpkgs = nixpkgs_2`; ayrıca `nixpkgs_3`, `nixpkgs_4` başka girdilerin) — Kurulu `proton-cachyos` `nyx-cache.chaotic.cx` imzalı, yani önbellek isabeti var ve "follows EKLEME" gerekçesi geçerli. Bedel yalnız ek bir nixpkgs eval'i ve lock büyüklüğü; closure'a yalnız kullanılan `proton-cachyos` girer. **Öneri:** Değişiklik gerekmiyor.

**[Düşük] Binary cache güven anahtarı Steam modülünde** (Orta'dan düşürüldü: düzen meselesi) — `usr/steam.nix:48-52` — `trusted-public-keys` global bir güven kararı (o anahtarla imzalı her yol kabul edilir); bunu `system/nix.nix`'e taşımak düzeni iyileştirir ama güven yüzeyini değiştirmez. **Öneri:** İstenirse taşı, yorumla kapsamı belgele.

**[Düşük] NVIDIA paket override'ı bakım yükü taşıyor** (Orta'dan düşürüldü: kendi 7.3 çekirdeğinin zorunlu sonucu, geri alma koşulu yazılı) — `system/drivers/gpu.nix:17-44` — Çekirdek modülü clang ile, kullanıcı alanı stdenv ile; `-Wno-error=incompatible-pointer-types-discards-qualifiers` (`:36-37`); 7.3'e özgü `nvidia-open-7.3-dmem-cgroup.patch` (`:38-40`). Eval'deki sürücü 615.71.09, yani yorumdaki "615.78+ → sil" koşulu henüz gelmedi ve patch gerekli. **Öneri:** Sürücü güncellemesinde `-Wno-error` ve patch'i deneyerek kaldır.

**[Düşük] `verify-dlss-dll.sh` imza kararını metin eşleşmesine dayandırıyor (doğrulanmadı)** — `scripts/verify-dlss-dll.sh:64-67` — `osslsigncode verify` çıkış kodu kullanılmıyor; başarı `Signature verification: ok`/`Succeeded` metninden, kimlik `Subject: CN=NVIDIA Corporation` metninden anlaşılıyor; `-CAfile` verilmiyor. osslsigncode varsayılan olarak sistem CA paketine karşı zincir doğrulaması yaptığı için öz-imzalı sahte sertifikanın "[GEÇTİ]" alması ilk raporun ima ettiği kadar kolay değil. Ters yönde bir olasılık var: osslsigncode subject'i OpenSSL "oneline" biçiminde (`/C=US/…/CN=NVIDIA Corporation`) basıyorsa `Subject: CN=` eşleşmesi gerçek NVIDIA DLL'lerinde de tutmaz ve yanlış "[KALDI]" verir. osslsigncode bu makinede store'da yok; ikisi de test edilmedi. **Öneri:** Gerçek bir NVIDIA DLL'iyle (ör. Streamline SDK'daki `nvngx_dlssg.dll`) bir kez çalıştır; `$?`'ı kullan, subject eşleşmesini `CN=NVIDIA Corporation` alt dizesine indir.

**[Düşük] game-perf ve power-display PPD/cpufreq alanlarını ikisi de yazıyor** — `system/kernel/sched.nix:18-45`, `system/kernel/power-display.nix:44-49` — İkisi aynı `gamerun-cpumax` işaretine bakarak aynı kararı veriyor (tutarlı); `game-perf-stop` CPU tarafını `power-display`'e devrediyor. Yine de PPD kararı iki yerde kopya. `sched.nix:31-34` ham ACPI çağrısı (`/proc/acpi/call`, 0xED) cihaza özgü. **Öneri:** PPD seçim mantığını tek yardımcıya indir.

**[Düşük] Oyun başına `.env` `LD_PRELOAD` gibi anahtarları kabul ediyor** — `lib/gamerun.nix:45-53` — Anahtar adı süzülüyor, ama `LD_PRELOAD`, `PATH` gibi değişkenler yazılabiliyor. Dosyalar kullanıcının kendi `~/.config`'inde; yetki yükseltme yok. **Öneri:** İzinli önek listesi (`GR_*`, `DXVK_*`, `VKD3D_*`, `PROTON_*`, `__GL*`, `__NV*`, `__VK*`, `LSFGVK_*`, `MANGOHUD*`, `DLSSNR_*`).

**[Düşük] `LD_LIBRARY_PATH` tüm oyun süreç ağacına dışa aktarılıyor** — `lib/gamerun.nix:262` — Smooth Motion yolunda (bugün Sekiro) `/run/opengl-driver/lib` öne ekleniyor; Proton/Steam runtime kütüphane seçimini de etkileyebilir. Pratik etkisi ölçülmedi. **Öneri:** Mümkünse manifestte mutlak `library_path` kullanan bir kopya üret.

**[Düşük] `mfgctl opti fg` / `sl-upgrade` eksik argümanda traceback veriyor** — `lib/mfg/mfgctl.py:423, 440-442` (`a[0]`, `a[1]` doğrudan) ve `opt()` (`:404`) — gamerun her zaman argüman verdiği için kullanıcıya görünmez. **Öneri:** `len(a)` kontrolü ve `die()`.

**[Düşük] OptiScaler `SHA256SUMS` denetimi yalnız iç tutarlılık** — `lib/mfg.nix:47-48` — Asıl koruma `fetchurl` hash'i (`:43`). **Öneri:** Yorumla netleştir ya da sil.

**[Düşük] DLSS model bağlama mtime'a göre en yeni DLL'i seçiyor, sürüm denetimi yok** — `lib/dlssnr.nix:107-118` — Bağlama stderr'e yazılıyor (sessiz değil), ama sürüm uyumu denetlenmiyor; `gamerun` GR_DLSS5=1 olan her açılışta `status` ile bu `find -maxdepth 6` taramasını tetikliyor (`gamerun.nix:169`). **Öneri:** PE sürümünü logla.

**[Düşük] `gpu.nix` sistem geneli VA-API/VDPAU'yu `radeonsi`'ye sabitliyor; `services.xserver.enable = true`** — `system/drivers/gpu.nix:5, 61-64` — Sabitleme iGPU'da video çözme (güç) için bilinçli görünüyor; NVDEC/CUDA kullanan uygulamalar bu değişkenlerden etkilenmez, yalnız VDPAU'yu NVIDIA'da isteyen uygulama iGPU'ya gider. `xserver.enable`'ın Wayland oturumlarında gerekliliği test edilmedi (NVIDIA modülü `videoDrivers` listesine bakar). **Öneri:** Gerekçeyi yoruma yaz; `xserver.enable`'ı SDDM/XWayland üzerinde deneyerek sadeleştir.

**[Düşük] `scripts/diag-game.sh` eskimiş kontroller içeriyor** — `:91` (`VKREFLEX`), `:84` (`gamemodeauto`), `:43` (`/proc/$P/comm` NUL içermez; `cmdline` kastedilmiş), `:42` (`pgrep -f '\.exe'` yardımcı süreçleri de yakalar). **Öneri:** `:84`, `:91`'i sil; `:43`'ü `cmdline` ile düzelt; `*.local.env` kontrolü ekle.

**[Düşük] `verify-dlss-dll.sh` `jq` hatalarını gizliyor** — `scripts/verify-dlss-dll.sh:86-92` (`2>/dev/null`) — `jq` hata verirse "bu MD5 bilinen yayınlarda YOK" yanlış mesajı çıkar. `jq` sistemde var (`configuration.nix:104`). **Öneri:** Ayrı "kontrol yapılamadı" mesajı.

**[Düşük] `home/apps/emu.nix` eskimiş gamemode yorumu** — `home/apps/emu.nix:6-9` — gamerun gamemode kullanmıyor (`lib/gamerun.nix:3`). **Öneri:** Yorumu düzelt.

**[Düşük] `dlssnr.nix:66` ölü satır** — `dontWrapQtApps = false;` varsayılan değer. İki `runner` yolu (`:26-29`, `:88-94`) bir yedek zinciri, yinelenme değil. **Öneri:** Satırı sil.

**[Öneri] MangoHud katmanının çift listelenmesi** — `lib/gamerun.nix:270` + `:296` — FG/LSFG yolunda MangoHud hem `VK_INSTANCE_LAYERS`'ta hem `mangohud` sarmalayıcısının `MANGOHUD=1`'iyle (implicit katman) etkin. Vulkan loader aynı adlı katmanı bir kez etkinleştirir, çift HUD beklenmez; asıl soru katman sırası (yorum 18 Eki ölçümüyle "altta" çalıştığını söylüyor). Test edilmedi.

**[Öneri] `scx` 1.1.4 yerel derlemesi** — `system/kernel/sched.nix:72-94` — nixpkgs pin'i 1.1.2; 1.1.4'e ulaşınca override'ı sil.

**[Öneri] Steam Remote Play ve LAN aktarım portları açık** — `usr/steam.nix:13-14` — Yorum kullanım amacını yazıyor; kullanılmıyorsa kapat.

**[Öneri] Sabit ev dizini** — `home/apps/games.nix:72` — `config.home.homeDirectory` tutarlılık için daha iyi.

## Yorumlarla/belgelerle çelişen veya desteklenmeyen iddialar

- **`system/kernel/sched.nix:216`** "gamescope bilinçli yok: bu hibritte çöküyor" — `lib/gamerun.nix:6-8`, `usr/steam.nix:20-37`, `lib/gamerun.nix:281-293` ile çelişiyor. **Eskimiş.**
- **`lib/gamerun.nix:96-97`** "tatlı nokta 2x–3x ya da dyn:3" — `games.nix:56` `GR_MFG=4` kararıyla ve canlıdaki `GR_MFG=6` (`2215430.local.env`) ile çelişiyor. **Çelişki.**
- **`home/apps/games.nix:40`** ("kullanıcı gecikme fark etmedi") ve `:47-48` ("4x+ … gecikmeyi ağırlaştırıyor") — farklı kip/preset ölçümleri, bağlam yazılmamış. **Kısmen çelişki.**
- **`home/apps/emu.nix:6-8`** "gamemode … gamerun'dan miras" — `lib/gamerun.nix:3` ile çelişiyor. **Eskimiş.**
- **`system/kernel/sched.nix:149-150`** "İki otorite: aynı anda ikisini koşturma" — kod zorlamıyor. **Desteklenmiyor.**
- **`system/kernel/sched.nix:46`** "ölü ad `|| true`'da yutulur" — `aero-power-profile.service` canlı ve aero-eg61h modülünden geliyor; "ölü ad" ifadesi yanıltıcı. **Belirsiz yorum.**
- **`~/aero-eg61h/nix/aero-eg61h.nix:97-103`** `fanMode.game` varsayılanı `turbo` ("yalnız belgeleme"), `sched.nix:22` ise `gaming` yazıyor. **Belge-kod uyuşmazlığı (repo dışı).**
- **`lib/gamerun.nix:152-153`**, **`usr/dlss5.nix:6-8`**, **`games.nix:23-26`** ölçümleri — ham veri repoda yok, oyun çalıştırılmadı. **Doğrulanmadı.**
- **`system/drivers/gpu.nix:38-39`** "615.78+ kendi probe'unu getirir" — upstream iddiası. **Doğrulanmadı.**
- **`lib/mfg/mfgctl.py:9`** "MFG Streamline 2.7 ile geldi; dinamik MFG 2.11" — upstream iddiası. **Doğrulanmadı.**
- **`scripts/verify-dlss-dll.sh:6-11`** "truva atı bir DLL imzayı GEÇEMEZ" — ilke doğru; betiğin metin eşleşmesi test edilmedi. **Kısmen destekleniyor.**
- **`system/kernel/sched.nix:172`** "8 Eki 2026, gamescope testinde görüldü" — reaper mekanizmasının çalıştığı 17 Eki journal kaydıyla destekleniyor (ilk olay yeniden üretilmedi).
- **`scripts/diag-game.sh:24, 66`** ve `scripts/verify-dlss-dll.sh:6` "2 Eyl 2026" tarihleri diğer Ekim tarihleriyle tutarsız görünüyor. **Tutarsız tarih.**

## Sadeleştirme / silinebilecekler

- **`~/.config/gamerun/2215430.local.env`** ve `*.env.hm-backup` artıkları (repo dışı, kullanıcı kararı).
- **gamemode modülü** (`system/kernel/sched.nix:9-15, 118-134`): gamerun kullanmıyor; kanca yalnız risk taşıyor.
- **`sched.nix:216`** eskimiş yorum: sil.
- **`lib/dlssnr.nix:66`** `dontWrapQtApps = false;`: sil.
- **`scripts/diag-game.sh:84,91`**: sil.
- **`lib/gamerun.nix:52`** `eval`: `${!GR_K+x}` ile değiştir.
- **`home/apps/games.nix:23-52`** ölçüm günlüğü: `Documentation/gaming.md`'ye taşı; Nix yalnız kararı taşısın.
- **`scxRustscheds`** (`sched.nix:72-94`): nixpkgs 1.1.4'e ulaşınca sil.
- **`lib/mfg.nix:48`** `sha256sum -c`: yorumla netleştir ya da sil.

## Öncelikli yapılacaklar

1. **Tsushima ayar kaymasını gider**: `~/.config/gamerun/2215430.local.env`'i sil ya da `games.nix`'e taşı; `games.nix` ve `gamerun.nix:96-97` yorumlarını tek karara hizala.
2. **mfgctl'e anti-cheat kapısı ekle** (`lib/mfg/mfgctl.py:166-320`) ve `cur is None` durumunda yükseltmeyi reddet.
3. **gamemode'u kaldır** (`system/kernel/sched.nix:118-134`) ya da `custom.end`'e sayaç denetimi ekle.
4. **Eskimiş yorumları temizle**: `sched.nix:216`, `sched.nix:46` ("ölü ad"), `emu.nix:6-8`, `diag-game.sh:84,91`.
5. **`gamerun.nix:292` shellcheck yönergesini düzelt**, istenirse shellcheck'i build'e bağla (`bashOptions = [ "nounset" ]` ile).

## Doğrulama notu

Bu not, raporun ve önceki doğrulama notunun kodla ve salt-okunur canlı okumalarla yeniden sınanmasının sonucudur; önceki notun yerini alır. Yalnız bu dosya düzenlendi; git yazma, rebuild/switch, sudo ve derleme yapılmadı. (Ölçüm için `mfgctl sl-upgrade` Tsushima'da bir kez çalıştırıldı; sürüm zaten 2.14.16 olduğu için "dokunulmadı" dedi, dosya değişmedi.)

**Doğrulanan:**
- Satır referanslarının hemen hepsi doğru (gpu.nix, steam.nix, games.nix, gamerun.nix, sched.nix, mfgctl.py, dlssnr.nix, mfg.nix, scriptler).
- gamemode `custom.start/end` doğrudan game-perf'i başlatıp durduruyor (canlı `/etc/gamemode.ini` aynı); sayaç kontrolü yok.
- mfgctl'de anti-cheat kapısı yok; gamerun tetik koşulları (`GR_MFG` 3-6/dyn, `GR_SL_UPGRADE=force`, kurulu OptiScaler) koddaki gibi.
- `sched.nix:216` gamescope yorumu eskimiş; panel sabitleri dört yerde ve canlıda doğru (`1002:1114`, `0000:64:00.0` = NVIDIA, eDP 2560x1600).
- Sürücü 615.71.09 (canlı + eval), scx pin 1.1.2 / override 1.1.4, game-perf ve scx inaktif, sched_ext disabled.
- `verify-dlss-dll.sh` çıkış kodu yerine metin eşleşmesi kullanıyor; `jq` hataları gizleniyor. `diag-game.sh` eskimiş kontrolleri doğru.

**Çürütülen veya düşürülen:**
- **mfgctl anti-cheat: Yüksek → Orta** (önceki not da indirmişti; gerekçe güçlendirildi): otomatik yol oyun başına opt-in, `sl-upgrade` NVIDIA imzalı DLL koyuyor, imzasız proxy yalnız elle kuruluyor.
- **gamemode `custom.end`: Yüksek → Düşük** (önceki not Orta demişti): bugün oyun kaydeden bir gamemode istemcisi yok; gamemoded'un 17 Eki etkinleşmesi Prism'in açılış yoklaması, journal'da gamemode kaynaklı game-perf kaydı yok; zarar geçici.
- **`aero-power-profile` "repoda tanımlı değil, üçüncü otorite" (önceki notun eklediği Orta bulgu): çürütüldü.** Birim `system/arch/aerox16/wmi.nix:6`'nın içe aktardığı aero-eg61h flake girdisinden (`nix/aero-eg61h.nix`) geliyor, `hardware.aero-eg61h` ile repoda yapılandırılıyor ve game-perf aktifken fan kipini yazmıyor. Bulgu silindi, güçlü yönlere taşındı.
- **chaotic follows: Orta → Düşük**: `proton-cachyos` `nyx-cache.chaotic.cx` imzalı, önbellek isabeti var (önceki notun "doğrulanmadı" demesi yanlıştı); "closure büyüyor" iddiası abartılı.
- **gamescope yorumu, panel sabitleri, cache anahtarı yeri, NVIDIA override: Orta → Düşük**: davranış etkisi yok ya da tek host için zorunlu/düzen meselesi; NVIDIA patch'i 615.71.09'da gerçekten gerekli.
- **gamerun bash kırılganlığı: Orta → Düşük**: shellcheck ölçümü yalnız bir SC2155 uyarısı ve bozuk bir yönerge (SC1125) buldu. `writeShellApplication` önerisi olduğu gibi uygulanırsa `errexit` tasarımı bozar; düzeltildi. "`pipefail` yok" ilgisiz.
- **"mfgctl her açılışta tarıyor, açılış gecikmesi": çürütüldü**: Tsushima'da `opti active` 28 ms, `sl-upgrade` 30 ms. Bulgu silindi.
- **MangoHud çift yükleme: Düşük → Öneri**: loader aynı adlı katmanı bir kez etkinleştirir; çift HUD beklenmez.
- **verify-dlss-dll zincir doğrulaması**: "öz-imzalı sertifika GEÇTİ alır" iddiası, osslsigncode'un varsayılan CA denetimi nedeniyle büyük olasılıkla abartılı; ters yönde (yanlış KALDI) olasılık eklendi; ikisi de test edilmedi.
- **VA-API/VDPAU**: "NVDEC oynatıcılar sessizce başarısız olur" abartılı; NVDEC/CUDA bu değişkenleri kullanmaz.
- Önceki notun "Tsushima çelişki değil, kronoloji" yorumu `games.nix` için doğru, ama `gamerun.nix:96-97` çelişkisini ve canlıdaki 6x ayarını kaçırmıştı.

**Eklenen:**
- **[Orta] `2215430.local.env` ayar kayması**: canlıda Tsushima `GR_MFG=6` ile açılıyor, repo `GR_MFG=4` diyor; gerekçesi olan OptiScaler NR kurulumu yok.
- **[Düşük] `gamerun.nix:292` bozuk shellcheck yönergesi** (SC1125).
- **[Düşük] `mfgctl` `cur = None` durumunda koşulsuz yükseltme ve `?` adlı yedek dizini.**
- **[Bilgi] Steam FHS'te `--unshare-pid` yok**: gamerun PID sayacı ile root reaper aynı PID ad alanında, yani tasarım doğru çalışıyor; reaper'ın 17 Eki'de bir sızıntıyı topladığı journal'da görülüyor.

**Puan:** 6/10 → **7/10**. Yüksek bulgu yok; Orta'ların çoğu Düşük'e indi, bir bulgu çürütüldü, bir yeni Orta (ayar kayması) eklendi. Kalan iş çoğunlukla yorum/bakım düzeyinde.

**Hâlâ doğrulanmadı:** FPS/ms/W ölçüm yorumları (oyun çalıştırılmadı), osslsigncode'un subject biçimi ve CA davranışı, `LD_LIBRARY_PATH`'in pressure-vessel içindeki etkisi, MangoHud katman sırası, `615.78+` ve Streamline 2.7/2.11 upstream iddiaları, `services.xserver.enable`'ın gerekliliği.
