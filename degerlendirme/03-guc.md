# Güç yönetimi ve termal

## Kapsam (incelenen dosyalar)

Kod:
- `system/kernel/power.nix` (95 satır): PPD, kernel parametreleri, HDA/rtw89 modprobe, sysctl, udev PCI/USB runtime PM, logind kapak.
- `system/kernel/power-display.nix` (145 satır): AC/BAT betiği, PPD/EPP uygulaması, boost ve maksimum frekans, affinity, WiFi PS, nvidia-powerd, VRR tetiği.
- `system/kernel/cores.nix` (Zen5c maskesi, satır 1-10), `system/kernel/sched.nix` (game-perf, satır 14-58, 0xED ve platform_profile yazımları), `system/drivers/gpu.nix` (nvidia powerManagement, satır 13-56), `system/arch/aerox16/wmi.nix` (fanMode, chargeLimit satır 15, ACBT satır 17-19).
- `home/desktop/hyprland/lua/main.lua` (`power_sync`, satır 115-135).
- `lib/gamerun.nix` (game-perf tetikleyicisi, satır 319-393), `home/desktop/hyprland/scripts.nix` (fan okuyucu).
- `CLAUDE.md` satır 15 (tek otorite iddiası).
- Doğrulamada eklenen: aero-eg61h flake girdisi `nix/aero-eg61h.nix` (`aero-power-profile`, satır 160-196), `system/kernel/linux.nix:40-55`, `system/arch/aerox16/mux.nix` (AEROMUX SSDT).

Betikler:
- `scripts/idle-baseline.sh` (61 satır), `scripts/psr-idle-watts.sh` (167 satır), `scripts/power-ab.sh` (311 satır, başlık ve kol tanımları), `scripts/power-audit.sh` (173 satır, başlık), `scripts/tclt-probe.sh` (210 satır, başlık ve güvenlik notu), `scripts/als-probe.py` (115 satır, yalnız docstring okundu).

Belgeler (bağlayıcı değil): `Documentation/aerox16/power.md` (444 satır, tamamı).

Canlı okumalar (salt-okunur): `/sys/devices/system/cpu/cpufreq/*` (politika başına `boost` dahil), `/sys/devices/system/cpu/cpu*/topology/*`, `/sys/firmware/acpi/platform_profile*`, `powerprofilesctl`, `/sys/class/power_supply/{ACAD,BAT1}`, `/sys/bus/pci/devices/*/power/*` ve `firmware_node`, `/proc/driver/nvidia/gpus/*/power`, `/proc/driver/nvidia/params`, `nvidia-smi` (sorgu), `systemctl is-active`, `/proc/*/fd` (yalnız `/dev/nvidia` taraması), `/proc/cmdline`, `/proc/config.gz`, `/sys/module/rcutree/parameters/enable_rcu_lazy`, `iw dev wlan0 get power_save`, `journalctl -k` (bu ve önceki dört boot), PPD 0.30 ikilisinin dizgeleri.

Sınır: Sistem fişte (AC=1) okundu. Pil dalı canlı sysfs ile sınanamadı (fiş çekilmedi, `switch`/`build` yapılmadı); ancak bu boot'un journal'ı üç pil dönemi ve bir s2idle döngüsü içeriyor, sayaç türünden kanıtlar (ör. `runtime_suspended_time`) bu dönemleri de kapsıyor. Pil dalına dair diğer yargılar koda ve PPD ikilisine dayanır.

## Genel yargı

Güç katmanı, bu tür bir dizüstü için olağanüstü ayrıntılı. PPD'ye geçiş (TLP'nin amd-pstate ile çatışmasının kaldırılması), EPP'yi ham yazmadan PPD üzerinden okuyup doğrulayan `ppd_apply` (power-display.nix:16-31), PCI/USB runtime PM'in tek geçişli udev ile sağlanması (power.nix:70-83), ve en önemlisi ölçüm altyapısı (psr-idle-watts.sh, idle-baseline.sh, power-ab.sh; ölçüm penceresinde fork yok, minimum/yayılım metriği, ABBA sırası) ciddi bir mühendislik emeği. Ölçümlerin kendisi de yöntemsel olarak dürüst: kirli koşuların atıldığı, "psr_state poll'unun idle optimizasyonunu bozduğu" gibi tuzaklar belgelenmiş.

En önemli sorun dGPU: NVIDIA dGPU (0000:64:00.0) bu boot boyunca hiç askıya alınmamış (`runtime_status=active`, `runtime_suspended_time=0`), `nvidia-smi` P8'de ~3.25 W gösteriyor ve sürücü "Runtime D3 status: Not supported" diyor. Bu boot'ta üç pil dönemi ve bir s2idle döngüsü olduğu halde (journal: 07:36, 08:16, 17:35 güç kaynağı olayları; 17:36 suspend) askı süresi sıfır kaldı. Belge 2026-09-01 ölçümünde "dGPU `suspended`" koşulunu kaydettiği için bu bir gerileme (regresyon); `/dev/nvidia` tutan Zen tarayıcısının RDD süreci ikincil bir engel, kök neden değil: sürücü RTD3'ü baştan "desteklenmiyor" olarak raporluyor.

İkinci önemli sorun lazy RCU: `rcutree.enable_rcu_lazy=1` canlıda `Y`, ama hiçbir CPU'da RCU geri çağrıları offload edilmemiş (`rcu_nocbs=` yok, `CONFIG_RCU_NOCB_CPU_DEFAULT_ALL` kapalı, boot günlüğünde "Offload RCU callbacks" satırı yok). Lazy RCU yalnız offload edilmiş CPU'larda çalıştığı için parametre işlevsiz; power.nix:31 ve linux.nix:49'daki "+0.88 W / −0.88 W" gerekçesi bu yapılandırmada doğru olamaz.

"Tek otorite" iddiası (CLAUDE.md:15) kesin konuşuyor ama tamamen yanlış değil: cümle oyun yolunu (gamerun ↔ sched.nix) ikinci otorite olarak zaten adlandırıyor. Asıl eksik, AC/BAT olayına ayrıca tepki veren `aero-power-profile` (aero-eg61h modülü; fan_mode + ACBT) ve PPD'nin kendi batarya-farkında boost yönetimi; bunlar cümlede yok. Oyun ortasında fişi çıkarıp yeniden takma senaryosunda 0xED oyun profili kaybolur (dar, kod okumasına dayalı).

Raporun ilk sürümündeki "pil dalı boost'u kurmuyor" bulgusu çürütüldü: PPD 0.30'un amd_pstate sürücüsü power-saver'da (ve pilde balanced'da) çekirdek başına `boost`'u kapatıyor; pilde boost kapatma örtük ama gerçek.

Puan: 6/10. Gerekçe: ölçüm disiplini ve PPD/EPP tasarımı çok iyi; ancak dGPU RTD3 gerilemesi ölçülmemiş ve fark edilmemiş (pilde boşta ~3 W, tabanın yarısından fazlası), lazy RCU parametresi işlevsiz olduğu halde ölçülmüş bir kazanç gibi korunuyor, belgeler birkaç yerde eskimiş.

## Güçlü yönler

- **PPD + amd-pstate-epp seçimi ve TLP'nin kaldırılma gerekçesi** (power.md:58-67): TLP'nin EPP/platform_profile kavgası belgelenmiş ve çözülmüş. Canlı durum (`scaling_driver=amd-pstate-epp`, `amd_pstate_status=active`, PPD `balanced`, EPP `balance_performance`, `platform_profile=balanced`) tutarlı. TLP, auto-cpufreq, thermald servisleri çalışmıyor.
- **EPP doğrulama döngüsü** (power-display.nix:16-31): PPD'nin "zaten bu profildeyim" no-op'unu, EPP okuyup uyuşmazsa başka profile uğrayıp dönerek aşmak, sorunu gerçekten çözen, iyi gerekçelendirilmiş bir çözüm.
- **Zen5c maskesi**: canlı topoloji (`thread_siblings_list`: cpu1↔9, cpu3↔11, ...; cpuinfo_max 3506494 yalnız 1,3,5,7,9,11,13,15 için) cores.nix:1 ve power-display.nix:80'deki `1,3,5,7,9,11,13,15` maskesiyle birebir uyuşuyor.
- **PCI/USB runtime PM tek geçişte** (power.nix:70-83): canlı tüm PCI cihazlar `control=auto`; mkBefore ile sıralama mantığı ve `/proc/acpi/wakeup` toggle uyarısı (power.nix:69) doğru yerde.
- **Ölçüm altyapısı** (psr-idle-watts.sh:10-15, 113-121, 127-132; idle-baseline.sh:51-53): ölçüm penceresinde fork ve çıktı yok, `read -t` ile bekleme, µA×µV saf bash aritmetiği, minimum-odaklı kalite metriği, PSR'yi yanlışlıkla ölçmeyi engelleyen kontroller. Belgelenmiş tuzaklar (psr_residency sayaç değil, psr_state poll'u idle'ı bozar) gerçekten kodlanmış.
- **power-ab.sh** (başlık 1-50): ABBA sıralı çalışma-anı A/B ve EXIT tuzağıyla geri alma; güç kararlarının ölçülerek verildiğinin en güçlü kanıtı.
- **nvidia-powerd fişe bağlı** (power-display.nix:40, 43): Dynamic Boost'un pilde gereksiz çalışmaması; canlıda AC'de servis `active`.
- **WiFi PS fişe bağlı** (power-display.nix:94-104): canlıda AC'de `iw dev wlan0 get power_save` → `off`, kodla uyumlu.
- **Hibernate kapatma gerekçesi** (power.nix:85-86, power.md:101-177): TTM kaynaklı oyun kilitlenmesinin kök nedeni ve geri açma koşulu açıkça yazılmış.
- **Kernel 7.3 canlı durumu**: `abmlevel=4`, `pcie_aspm=force`, `zswap.enabled=0`, `workqueue.power_efficient=1`, `nohibernate` cmdline'da mevcut; `journalctl -k -b` içinde termal throttle günlüğü yok.

## Bulgular (önem sırasına göre)

**[Yüksek] dGPU RTD3 gerilemesi: dGPU boot boyunca hiç uyumamış, sürücü "Runtime D3 Not supported" diyor** — `system/drivers/gpu.nix:47-49` (`powerManagement.finegrained = true`), `Documentation/aerox16/power.md:48` (tahmini "dGPU D3cold ~0.05W") ve `:330` (2026-09-01 ölçümü: "dGPU `suspended`")
- Canlı: `/sys/bus/pci/devices/0000:64:00.0/power/runtime_status=active`, `runtime_suspended_time=0`, `runtime_active_time` ≈ 19.7 milyon ms (boot 19 Eki 19:45'ten beri), `power/control=auto`, `power_state=D0`. `/proc/driver/nvidia/gpus/*/power` → "Runtime D3 status: Not supported" (Video Memory Off: Supported; S0ix: Disabled). `nvidia-smi` → P8, ~3.25 W, %0 kullanım.
- Modprobe doğru: `NVreg_DynamicPowerManagement=0x02` yüklü (`/proc/driver/nvidia/params`: `DynamicPowerManagement: 2`). Köprü 00:03.1'in ACPI düğümünde (`\_SB_.PCI0.GPP9`) `power_resources_D3hot` var. Yani yapılandırma fine-grained istiyor, sürücü probe'da reddediyor; kök neden (615.71.09 açık sürücü + 7.3 çekirdek, AEROMUX SSDT eki, ya da firmware) bu oturumda ayrılamadı.
- Bu boot'ta pil dönemleri ve bir s2idle döngüsü yaşandı (journal: 07:36, 08:16, 17:35 "Power Source change"; 17:36-17:39 suspend), askı süresi yine sıfır. Yani sorun yalnız AC'de değil, pilde de var.
- `/dev/nvidia0` + `/dev/nvidiactl` tutucusu pid 23282 "RDD Process"; bu süreç Firefox değil **Zen tarayıcısı** (zen-beta 1.23.1b; LD_LIBRARY_PATH'te ffmpeg/libva). RTD3 destekli olsaydı bu tutucu da askıyı engellerdi, ama bugünkü durumda "Not supported" kararı tutucudan bağımsız; tarayıcıyı kapatmak tek başına dGPU'yu uyutmaz.
- Neden önemli: pilde boşta ~3 W fazladan tüketim, 5.16 W'lık tabanın yarısından fazlası. Kullanıcı notu boşta watt'ı "kural" olmaktan çıkardı; bu bulgu kural ihlali değil, pil ömrü kaybı.
- Somut öneri: (1) önceki generation'lardan biriyle (7.2.11 çekirdek) boot edip `/proc/driver/nvidia/gpus/*/power` satırını karşılaştır; gerileme çekirdek/sürücü mü, AEROMUX SSDT mi ayrılsın. (2) RTD3 geri gelince tutucuyu ele al: tarayıcıda NVDEC/CUDA denemesini kapat (ör. RDD'nin libcuda'yı açmasını engelleyen ortam) ve `runtime_status`'u pilde kaydet. (3) power.md:48'i ölçülmüş değerle güncelle.

**[Orta] `rcutree.enable_rcu_lazy=1` işlevsiz: hiçbir CPU'da RCU offload yok; "+0.88 W" gerekçesi bu yapılandırmada doğru olamaz** — `system/kernel/power.nix:31-32`, `system/kernel/linux.nix:49` ("lazy RCU boşta -0.88 W"), `Documentation/aerox16/power.md:346-348`
- Canlı: `/sys/module/rcutree/parameters/enable_rcu_lazy=Y`; `/proc/config.gz`: `CONFIG_RCU_LAZY=y`, `CONFIG_RCU_LAZY_DEFAULT_OFF=y`, `CONFIG_RCU_NOCB_CPU=y`, `# CONFIG_RCU_NOCB_CPU_DEFAULT_ALL is not set`; cmdline'da `rcu_nocbs=` yok; boot günlüğünde (bu ve önceki boot'lar) "Offload RCU callbacks from CPUs" satırı yok; `nohz_full` boş.
- Çekirdekte lazy kuyruklama yalnız offload edilmiş (nocb) CPU'lara uygulanır (`__call_rcu_common` lazy bayrağını yalnız `call_rcu_nocb`'a geçirir; Kconfig yardımı "Requires rcu_nocbs=all"). Offload yoksa parametre hiçbir şey yapmaz.
- Belge bile bunu "ilk şüpheli, reboot sonrası yeniden ölçülecek" diye bırakmış; o ölçüm yok. 0.88 W, iki çekirdek arasındaki toplam farktı (BORE, PREEMPT, config farkları), tek parametreye atfedilmemeliydi.
- Ek etki: linux.nix:49 `NO_HZ_FULL`'u bu zincir gerekçesiyle seçiyor; `nohz_full` CPU'su olmadığı için o da pratikte etkisiz.
- Somut öneri: ya `rcu_nocbs=all` ekleyip (rcuo kthread maliyetiyle birlikte) power-ab/idle-baseline ile tek değişkenli A/B yap, ya da parametreyi ve "±0.88 W" yorumlarını kaldır. Kaldırma davranışı değiştirmez (bugün de etkisiz).

**[Düşük] Oyun ortasında fiş çıkar-tak: 0xED oyun profili kaybolur, fan pilde gaming'de kalır** — `system/kernel/power-display.nix:36-50`, `system/kernel/sched.nix:17-34`, aero-eg61h modülü `nix/aero-eg61h.nix:165-196` (`aero-power-profile`)
- Akış (kod okuması, canlı tetiklenmedi): oyun AC'de başlar → PPD balanced/performance + 0xED=2 + fan gaming. Fiş çekilir → `power-display` `ppd_apply power-saver` → PPD platform_profile'ı low-power'a yazar, 0xED ezilir (pilde oyun profili zaten istenmiyor; sched.nix:19 yalnız AC). Fiş geri takılır → `ppd_apply balanced` → platform_profile balanced, 0xED oyun profili oyun bitene kadar geri gelmez.
- Fan: ilk sürümdeki "fan modu sessizce düşer" iddiası yanlış. `aero-power-profile` game-perf aktifken fan_mode yazmaz; tersine, pilde fan `gaming` kalır. ACBT (0x4C) ise koşulsuz yazılır (pilde 0, fişte 10): doğru davranış.
- `ppd_apply` istenen profil zaten etkinse ve EPP uyuşuyorsa no-op olur (power-display.nix:26-28); yani AC'de tek başına bir ACAD olayı 0xED'i ezmez.
- Önem: nadir senaryo, sonuç oyunun geri kalanında performans kaybı; Düşük.
- Somut öneri: `power-display` AC dalında `GAME=1` ise ppd_apply'dan sonra 0xED=2'yi yeniden yaz (ya da `systemctl restart game-perf` yerine yalnız 0xED adımını çağıran küçük bir yardımcı); pil dalında `GAME=1` ise fan'ı battery moduna çekmeyi düşün.

**[Düşük] "Tek otorite" cümlesi eksik: AC/BAT'a tepki veren üçüncü yazıcı (`aero-power-profile`) ve PPD'nin batarya-farkında boost'u adlandırılmıyor** — `CLAUDE.md:15`, `system/kernel/sched.nix:67-69`
- Cümle zaten "oyun yolu lib/gamerun.nix ↔ sched.nix" diyor; ilk sürümdeki "en az dört yazıcı, iddia yanlış" yorumu abartılıydı. power.nix'teki udev PCI/USB `auto` kuralları cihaz ekleme anında tek seferlik ayardır, AC/BAT kararı değildir.
- Gerçek eksik: aero-eg61h modülündeki `aero-power-profile` aynı ACAD udev olayında fan_mode ve ACBT yazar; PPD 0.30 da kendi başına pilde boost'u kapatır. Bunlar "tek otorite"nin dışında.
- Somut öneri: CLAUDE.md:15'e "fan/ACBT: aero-power-profile (aero-eg61h); boost: PPD amd_pstate" notunu ekle.

**[Düşük] Pilde boost kapatması örtük, kodda belgelenmemiş** — `system/kernel/power-display.nix:5, 36-40, 52`
- İlk sürümdeki Orta bulgu ("pil dalı boost'u kurmuyor, değer son AC durumuna bağlı") çürütüldü. PPD 0.30 ikili dosyasındaki amd_pstate sürücüsü çekirdek başına `boost` ve `scaling_min_freq` yazıyor (ikili içinde `PpdDriverAmdPstate` bloğunda `boost` dizgesi); PPD'nin yayımlanmış davranışı "boost balanced+AC ve performance'ta açık, power-saver ve balanced+pil'de kapalı". Kernel 7.3'te `cpufreq/policy*/boost` düğümleri mevcut (canlıda AC'de 16'sı da 1).
- Pilde ~2 GHz tavan da buradan geliyor: boost kapanınca amd-pstate politika tavanını nominale indiriyor, AC'de geri açılmıyor; power-display.nix:52'deki elle açma bu yüzden doğru.
- Kalan tek sorun okunabilirlik: power-display.nix:52 yorumu "power-saver scaling_max_freq'i yazar" diyor; yazan PPD değil, boost kapanınca amd-pstate. PPD dizgelerinde `scaling_max_freq` yok.
- Somut öneri: yoruma "pilde boost'u PPD amd_pstate kapatır (per-policy boost), tavanı çekirdek nominale çeker" ekle; pilde bir kez `cat /sys/devices/system/cpu/cpufreq/policy*/boost` kaydet.

**[Düşük] Belge: şarj limiti %80 iddiası kodla ve canlı durumla çelişiyor** — `Documentation/aerox16/power.md:41` ("şarj limiti %80"; 2026-07-02 tarihli, aorus-laptop dönemi); `system/arch/aerox16/wmi.nix:15` (`chargeLimit = 100;`); canlı `charge_control_end_threshold=100`
- Kod ve canlı durum uyumlu (100). Belge tarihsel. Pil ömrü açısından kalıcı tam şarj bir karar, hata değil.
- Somut öneri: karar kullanıcıya ait; belgeye "eski sürücü dönemi" notu düş, ya da `chargeLimit = 80` yap.

**[Düşük] Belge: "iGPU dpm low" kalıcı kazanç olarak yazılmış, kendi sonraki ölçümü bunu reddediyor, repo'da yazıcı yok** — `Documentation/aerox16/power.md:40`, 2026-10-05 bölümündeki "low +1678 mW" satırı; tek yazıcı `scripts/power-ab.sh:140` (A/B aracı, geri alır)
- Canlı: `power_dpm_force_performance_level=auto`. Somut öneri: 40. satırı tarihçe olarak işaretle.

**[Düşük] Belge: `power-tunables-restore.service` artık yok** — `Documentation/aerox16/power.md:93`; `system/kernel/power.nix:65-69`
- Belge 2026-08-16 bölümünde servisi "uygulanan" diye anlatıyor; power.nix'teki yorum (powertop ve restore yok) güncel. Somut öneri: bölümü "kaldırıldı" diye işaretle.

**[Düşük] Belgedeki "4.28 W sert kısıt" ölü bir referansa bağlı** — `Documentation/aerox16/power.md:1-5` ("bkz. `system/kernel/sched.nix` başındaki tasarım notu"), `system/drivers/usb-dac.nix:20`, aero-eg61h `nix/aero-eg61h.nix:163-164`
- sched.nix'in başında böyle bir not yok (dosya doğrudan `let` ile başlıyor); ilk sürüm ve önceki doğrulama notu bunu yanlışlıkla sched.nix'e bağlamıştı. İfade kod tabanında yalnız usb-dac.nix ve aero-eg61h yorumlarında kalmış. Kullanıcı notuna göre bu artık kural değil, tarihçe.
- Somut öneri: power.md başlığını "tarihsel taban" olarak yeniden yaz.

**[Düşük] NVIDIA her güç kaynağı değişiminde hata basıyor** — journal: `NVRM: rm_power_source_change_event: Failed to handle Power Source change event, status=0x11` (07:36, 08:16, 17:35) ve 08:16'da `RmHandleDNotifierEvent: Failed to handle ACPI D-Notifier event, status=0x11`
- Raporun ilk sürümü kaçırmıştı. Dynamic Boost/D-Notifier yolu (nvidia-powerd fişe bağlı başlatılıp durduruluyor, power-display.nix:40,43) güç kaynağı olayını işleyemiyor. RTD3 "Not supported" ile aynı kökten olabilir; ayrılmadı.
- Somut öneri: dGPU bulgusundaki generation karşılaştırmasında bu satırların da varlığını kontrol et.

**[Düşük] Karışık komut yolu: power-display.nix:107 çıplak `systemctl`** — `system/kernel/power-display.nix:107`
- NixOS servis PATH'i varsayılan olarak systemd'yi içerdiği için çalışır; yalnız tutarlılık. Somut öneri: `"$SYSTEMCTL"` (satır 34'te zaten tanımlı) kullan.

**[Düşük] `idle-baseline.sh` ve `psr-idle-watts.sh` donanım yollarını sabit kodluyor** — `scripts/idle-baseline.sh:13-15`, `scripts/psr-idle-watts.sh:33-35` (`BAT1`, `card1`, `0000:65:00.0/eDP-1`)
- Canlıda yollar mevcut; MUX dGPU moduna geçerse ya da kart sırası değişirse betik sessizce yanlış sayaç okur. Somut öneri: başta yolları doğrula, yoksa açık hata ver.

**[Öneri] `scripts/tclt-probe.sh` termal setpoint'e acpi_call ile yazıyor** — `scripts/tclt-probe.sh:1-10`
- Betik yalnız aşağı yönlü yazıyor, N>95'i reddediyor ve trap ile 95'e geri yazıyor; SIGKILL'de trap çalışmaz. Somut öneri: yazan probe'ları başlıkta "YAZAR" diye işaretle, ayrı dizine al.

**[Öneri] per-CPU frekans döngüsü** — `system/kernel/power-display.nix:60-67`
- Yalnız ACAD olayında koşar, maliyet ihmal edilebilir; amd-pstate'te politika başına tavan gerçekten ayrı. Değiştirmeye değmez.

**[Öneri] Fan belgesi AC koşulunu kapsamıyor** — `Documentation/aerox16/power.md:40-41`, `system/arch/aerox16/wmi.nix:12-13`
- Belge pil/silent koşulunu (eski sürücü) ölçmüş; bugünkü AC `responsive` modunda ~1850 RPM beklenir. Çelişki değil, güncellik sorunu.

## Yorumlarla/belgelerle çelişen veya desteklenmeyen iddialar

| İddia | Kaynak | Durum |
|---|---|---|
| dGPU D3cold ~0.05 W / "dGPU suspended" | `power.md:48` (tahmin), `power.md:330` (2026-09-01 koşulu) | Canlıda geçersiz: sürücü "Runtime D3 Not supported", boot boyunca askı süresi 0 (pil dönemleri dahil). Gerileme. |
| lazy RCU −0.88 W | `power.nix:31`, `linux.nix:49` | Bu yapılandırmada imkânsız: nocb offload yok, parametre işlevsiz. Ölçüm de yapılmamış. |
| "Güç/CPU kararlarının tek otoritesi power-display.nix; oyun yolu gamerun ↔ sched.nix" | `CLAUDE.md:15` | Kısmen doğru; `aero-power-profile` (fan/ACBT) ve PPD'nin pil boost'u adlandırılmamış. |
| "power-saver scaling_max_freq'i ~2 GHz'e yazar" | `power-display.nix:52` | Yazan PPD değil: PPD boost'u kapatır, amd-pstate tavanı nominale çeker. Davranış doğru, faile yanlış. |
| Pilde CPU boost=0 | `power.md:39` | Destekleniyor: PPD amd_pstate power-saver'da boost'u kapatıyor (ilk sürümdeki "desteklenmiyor" yanlıştı). |
| iGPU dpm low kalıcı kazanç | `power.md:40` | Kendi sonraki A/B'si reddediyor; canlı `auto`. |
| Şarj limiti %80 | `power.md:41` | Kod ve canlı 100. |
| power-tunables-restore.service var | `power.md:93` | Kaldırılmış. |
| 4.28 W "sert kısıt", sched.nix başındaki not | `power.md:1-5` | sched.nix'te böyle bir not yok; kullanıcı kuralı kaldırdı, tarihçe. |
| Pilde 60 Hz kararı | `power.md:260-270` | Kodda uygulanmıyor; pilde yalnız VRR (`main.lua:131-133`, `vrr_battery` varsayılan 3). Belge güncellenmeli. |
| Fan idle 0 RPM | `power.md:40-41` | Eski sürücü + pil/silent koşulu; AC responsive'de ~1850 RPM. |
| PPD AC/BAT'a göre kendiliğinden profil değiştirmiyor | `power-display.nix:4` | Doğru (profil değişmiyor); ancak PPD 0.30 batarya-farkında, balanced'da pilde boost'u kendisi kapatır. |
| `nowatchdog` ile dedektörler kapalı | `power.nix:34` | Doğru (cmdline'da mevcut). |

## Sadeleştirme / silinebilecekler

- `power.nix:31-32` lazy RCU: bugün işlevsiz; ya `rcu_nocbs=all` ile ölç, ya kaldır (kaldırmak davranışı değiştirmez).
- `power-display.nix:107` çıplak `systemctl`: satır 34'teki `$SYSTEMCTL` ile değiştir.
- `Documentation/aerox16/power.md`: 1-5 (sert kısıt), 40, 41, 48, 93 satırları tarihçe olarak işaretlenmeli.
- `scripts/tclt-probe.sh` ve `scripts/als-probe.py`: bitmiş araştırma probe'ları; `scripts/probes/` altına taşınabilir.
- `power.nix:9`'daki `services.printing.enable = false;`: güç modülüne ait değil.

## Öncelikli yapılacaklar (en fazla 5 madde)

1. **dGPU RTD3 gerilemesini ayır**: 7.2.11 çekirdekli eski bir generation ile boot edip `/proc/driver/nvidia/gpus/*/power` ve `runtime_suspended_time`'ı karşılaştır; çekirdek/sürücü mü, AEROMUX SSDT mi, firmware mi belirlensin. Ardından tarayıcı RDD tutucusunu ele al.
2. **Lazy RCU'yu dürüstleştir**: ya `rcu_nocbs=all` ekleyip tek değişkenli A/B yap, ya parametreyi ve power.nix:31/linux.nix:49'daki "0.88 W" yorumlarını kaldır.
3. **Oyun-ortası fiş çıkar-tak**: AC dalında `GAME=1` iken ppd_apply'dan sonra 0xED=2'yi yeniden yaz.
4. **Yorumları fail'e göre düzelt**: power-display.nix:52 (boost kapatan PPD, tavanı çeken amd-pstate), CLAUDE.md:15 (aero-power-profile ve PPD boost'u adlandır).
5. **Belgeyi kodla senkronla**: power.md 1-5, 40, 41, 48, 93.

## Doğrulama notu

Bu bölüm, önceki (zayıf model) doğrulama notunun yerine yazıldı; o not da sınandı ve birkaç hatası düzeltildi. Doğrulama 2026-10-20'de AC=1 iken salt-okunur canlı okumalar, journal (bu ve önceki dört boot), PPD 0.30 ikili dizgeleri, `/proc/config.gz` ve aero-eg61h flake girdisinin kaynağı ile yapıldı. Hiçbir dosya (bu rapor dışında) değiştirilmedi, build/switch yapılmadı.

**Doğrulanan**
- dGPU uyumuyor (Yüksek korunur, gerekçe güçlendi): `runtime_suspended_time=0`, "Runtime D3 status: Not supported", `DynamicPowerManagement: 2` yüklü, `nvidia-smi` ~3.25 W P8. Bu boot'ta üç güç kaynağı olayı ve bir s2idle döngüsü olduğu halde askı süresi sıfır; yani pilde de uyumuyor. power.md:330 eylülde "dGPU suspended" kaydettiği için bu bir gerileme.
- Lazy RCU kanıtsız (Orta korunur, gerekçe güçlendi): offload yok, parametre işlevsiz.
- Şarj limiti (100), iGPU dpm (`auto`, kalıcı yazıcı yok), `power-tunables-restore` yokluğu, WiFi PS (AC'de canlı `iw dev wlan0 get power_save` → off), nvidia-powerd ve PPD `active`, TLP/auto-cpufreq/thermald `inactive`, AC tavanı (`scaling_max_freq=4500000`), Zen5c maskesi doğrulandı.

**Çürütülen veya düzeltilen**
- "Pil dalı boost'u kurmuyor, pildeki boost son AC durumuna bağlı" (Orta) çürütüldü → Düşük okunabilirlik notuna indirildi. PPD 0.30 amd_pstate sürücüsü power-saver'da çekirdek başına boost'u kapatıyor; önceki notun "paketlenmiş PPD 0.30 içinde boost yönetimi görünmüyor" iddiası yanlıştı (ikili içinde `boost` dizgesi amd_pstate bloğunda).
- dGPU kök nedeni: "Firefox RDD tutucusu" yanlış atfedilmişti. Süreç Zen tarayıcısı ve "Not supported" kararı tutucudan bağımsız; tarayıcıyı kapatma önerisi tek başına sonuç vermez.
- ACAD yarışı Orta'dan Düşük'e indi: yalnız oyun ortasında fiş çıkar-tak döngüsünde 0xED kaybolur; "fan modu düşer" iddiası yanlış (aero-power-profile game-perf sırasında fan yazmıyor; pilde fan gaming kalıyor).
- "Tek otorite iddiası yanlış, en az dört yazıcı" abartılıydı: cümle oyun yolunu zaten adlandırıyor, udev PCI/USB `auto` bir AC/BAT kararı değil. Gerçek eksik `aero-power-profile` ve PPD'nin pil boost'u → Düşük.
- "4.28 W sert kısıt sched.nix başında yazılı" (ilk sürüm tablosu ve önceki not) yanlış: sched.nix'te böyle bir not yok, ölü referans power.md'de.
- power-display.nix:107 çıplak `systemctl`: NixOS servis PATH'i systemd'yi içerdiği için risk yok, yalnız tutarlılık (Düşük kalır).

**Eklenenler**
- Lazy RCU'nun işlevsizliği (nocb offload yok) ve linux.nix:49'daki NO_HZ_FULL gerekçesinin de aynı zincire dayanması.
- NVRM `rm_power_source_change_event ... status=0x11` ve `RmHandleDNotifierEvent ... status=0x11` hataları her güç kaynağı değişiminde.
- `aero-power-profile` (aero-eg61h) üçüncü AC/BAT yazıcısı; ACBT'yi oyun sırasında da koşulsuz yazıyor.
- power-display.nix:52 yorumu davranışı doğru, faili yanlış adlandırıyor (scaling_max_freq'i PPD değil amd-pstate düşürüyor).

**Doğrulanamayan**: pilde `policy*/boost=0` ve ~2 GHz tavan canlı okunmadı (sistem fişte); PPD davranışı ikili dizgeler ve yayımlanmış sürüm notlarına dayanıyor. dGPU RTD3 gerilemesinin hangi değişiklikle geldiği eski generation boot edilmeden ayrılamaz.

**Puan düzeltmesi**: 6/10 korunur. Bir Orta bulgu çürüdü, biri Düşük'e indi; buna karşılık dGPU bulgusu gerileme olarak ve lazy RCU bulgusu "işlevsiz parametre" olarak güçlendi. Ölçüm altyapısı güçlü, ama bu iki sorunun ölçüm altyapısına rağmen fark edilmemiş olması puanı yukarı çekmeye engel.
