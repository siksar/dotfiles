# Çekirdek, zamanlayıcı ve bellek

## Kapsam (incelenen dosyalar)

- `system/kernel/linux.nix` (136 satır): çekirdek tanımı, Kconfig override'ları, cmdline
- `system/kernel/linux/README.md`, `0001-cachyos-base-7.3.patch` (14 688 satır), `0002-bore-cachy-7.3.patch` (1 322 satır), `0003-x86-add-MZEN5.patch`, `nvidia-open-7.3-dmem-cgroup.patch`, `kernel.afdo` (2 MB, git'te ikili)
- `system/kernel/sched.nix` (217 satır): scx_lavd, game-perf servisleri, `vm.max_map_count`
- `system/kernel/memory.nix` (34 satır): zram, swappiness, oomd, /tmp tmpfs
- `system/kernel/cores.nix` (15 satır): Zen5c maskesi (boot/pil)
- `system/kernel/ryzen-smu.nix` (81 satır): ryzen_smu modülü
- `system/init/limine.nix` (46 satır): önyükleyici (kapsam gereği yalnız göz gezdirildi)
- `scripts/kernel-afdo.sh` (151 satır)
- Bağlam (kapsam dışı, yalnız doğrulama için): `system/kernel/power.nix` (cmdline, sysctl), `system/kernel/power-display.nix` (affinity/cpufreq), `system/drivers/gpu.nix:38-40`, `Documentation/gaming.md`, `Documentation/aerox16/power.md`, `Documentation/aerox16/cpu-hybrid.md`, `git show 92759a2`

Canlı okumalar (salt okunur): `uname -a`, `/proc/cmdline`, `journalctl -k -b`, `zramctl`, `/proc/swaps`, `/proc/sys/vm/*`, `/sys/kernel/mm/*`, `/sys/kernel/sched_ext/state`, `/proc/sys/kernel/sched_*`, `/sys/devices/system/cpu/*` (topoloji, cpufreq, `amd_pstate_prefcore_ranking`), `/sys/devices/system/cpu/vulnerabilities/*`, `/sys/module/rcutree/parameters/*`, `/proc/pressure/*`, `/proc/config.gz`, `/sys/kernel/notes` ile vmlinux build-id karşılaştırması. Çekirdek kaynağı (store'daki `linux-7.3.tar.xz`) ve scx 1.1.4 kaynağı okundu. Derleme ve `nix build` yapılmadı.

## Genel yargı

Bu branş, dikkatle kurulmuş ve kendini belgeleyen bir özel çekirdek yapısı sunuyor. Canlı durum yapılandırmayla büyük ölçüde tutarlı: çalışan çekirdek `7.3.0-cachyos-lto`, `/proc/config.gz` içinde `CONFIG_SCHED_BORE=y`, `CONFIG_MZEN5=y`, `CONFIG_LTO_CLANG_THIN=y`, `CONFIG_AUTOFDO_CLANG=y`, `CONFIG_SCHED_CLASS_EXT=y`, `CONFIG_PREEMPT_DYNAMIC=y`, `CONFIG_HZ=1000` değerleri var; `sched_bore=1`, MGLRU (`lru_gen/enabled=0x0007`), THP `always`, zram0 prio 5 ve nvme swap prio -1 beklenen gibi. vmlinux'un build-id'si (`8a40e648...`) çalışan çekirdekle eşleşiyor, yani AutoFDO profilli derleme gerçekten boot edilmiş. Bellek tarafında `vm.swappiness=180` + `page-cluster=0` + zram (zstd, 15,2 GiB) kombinasyonu zram için uygun; swap şu an neredeyse hiç kullanılmıyor (zram DATA 4 KiB), memory PSI düşük.

Asıl zayıflıklar dört yerde toplanıyor. Birincisi güvenlik: azaltmalar derleme zamanında kapatılmış (`linux.nix:72-78`, `CPU_MITIGATIONS`, `MITIGATION_SLS`, `X86_KERNEL_IBT`); cmdline'daki `mitigations=off` (`power.nix:22`) bu yüzden ölü: çekirdek boot'ta "Kernel compiled without mitigations, ignoring 'mitigations'" yazıyor. Canlı sysfs: `spectre_v2` "Vulnerable; IBPB: disabled; STIBP: disabled", `spec_store_bypass`, `spec_rstack_overflow` ve `vmscape` "Vulnerable". Buna ek olarak sertleştirmeler de kapalı (`linux.nix:80-90`). Kazanç iddiası ("~%3-7", `power.nix:21`) ölçümsüz ve Zen 5'te (AutoIBRS, retbleed etkisiz) muhtemelen abartılı. İkincisi ölçümle çelişen ya da işlemeyen güç ayarları: `rcutree.enable_rcu_lazy=1` hiçbir CPU offload edilmediği için etkisiz (rcuo iş parçacığı yok); pil maskesi ise reponun kendi ölçümüne göre Zen5c'de ×1,10 daha fazla enerji harcatıyor. Üçüncüsü bakım: elle üretilmiş 14 688 satırlık taban yaması ve 7.3.x sürümlerini haber veren bir sinyalin olmaması. Dördüncüsü ölçümsüz kazançlar: AutoFDO, BORE, znver5.

Genel puan: **5,5/10** (doğrulama sonrası; ayrıntı en altta). Mühendislik disiplini (kaynak-kod düzeyinde gerekçeler, build-id kontrolü, `replace-fail` ile fail-loud yamalar, `kernel-afdo.sh` ile tekrarlanabilir profil akışı) yüksek; ama güvenlik azaltmalarının kapatılması ölçülmüş bir kazançla dengelenmemiş ve iki güç kararı (lazy RCU, pil maskesi) iddia ettiği şeyi yapmıyor.

## Güçlü yönler

- **Yapılandırma sahiplenmesi:** `linux.nix:1-4` ve `linux/README.md` hangi yamanın nereden geldiğini (CachyOS rc6 → merge-tree, BORE, MZEN5, nvidia) açıkça yazıyor; yeniden üretme komutları (`README.md:27-42`) ve bir bump kontrol listesi (`README.md:44-49`) verilmiş.
- **Derleyici zinciri tutarlılığı:** `linux.nix:14` ile çekirdek ve dış modüller (nvidia, ryzen_smu) aynı LLVM 22'yi görüyor; `lld 21` hatası (nixpkgs#571232) gerekçesiyle belgelenmiş. `ryzen-smu.nix:19-24` kernel.stdenv.cc ve `LLVM=1` ile aynı zinciri kullanıyor.
- **AutoFDO akışı:** `scripts/kernel-afdo.sh` `check` adımında amd_lbr_v2, AUTOFDO_CLANG ve build-id eşleşmesini kontrol ediyor (satır 68-85); profili üreten LLVM sürümü ile derleyici aynı tutuluyor (satır 48-49). Canlı build-id eşleşmesi bunu doğruluyor.
- **Hibrit topoloji doğru okunmuş:** `cpuinfo_max_freq` ile Zen5 (cpu 0,2,4,6 + SMT 8,10,12,14: 5 090 910 kHz) ve Zen5c (cpu 1,3,5,7 + SMT 9,11,13,15: 3 506 494 kHz) ayrımı `cores.nix:1,7` ve `power-display.nix:80` ile birebir uyuşuyor.
- **sched_ext yaşam döngüsü:** `sched.nix:142-147` scx servisini boşta hiç başlatmıyor (`wantedBy = mkForce []`, `partOf game-perf`); canlı durumda `sched_ext/state = disabled`. Boşta sched_ext maliyeti sıfır. Start-limit'in `mkForce 0` ile kaldırılması da belgelenmiş bir gerçek hatanın (`Documentation/gaming.md:128-142`) çözümü.
- **Sıkı hata yakalama:** `ryzen-smu.nix:26-60` `--replace-fail` kullanıyor; upstream değişirse derleme sessizce bozulmak yerine patlıyor. Pinli `rev` + `hash` de mevcut.
- **Zram ayarı:** `memory.nix:8-12` zram'ı (`memoryPercent=50`) ve `swappiness=180` + `page-cluster=0` ile zram'a uygun biçimde ayarlamış; zswap'ı kapatma gerekçesi (çift sıkıştırma) `power.nix:28-29` ve canlı durumla tutarlı.
- **Kapsam dışı alt sistemlerin kapatılması:** `XEN/HYPERV/STAGING/INFINIBAND/...` (`linux.nix:102-118`) ve `MODULE_COMPRESS_ZSTD` gerçek derleme süresi ve boyut kazancı. `MEM_ALLOC_PROFILING` kapatılmasının gerekçesi (`nvidia-open` allowedReferences) somut ve doğrulanabilir.
- **Kullanıcı alanı oomd** `enableUserSlices` ile sınırlanmış (`memory.nix:16-20`); sistem dilimi kapalı, bu bilinçli bir seçim.

## Bulgular (önem sırasına göre)

**[Yüksek] Güvenlik azaltmaları derleme zamanında kapalı; cmdline ölü, kazanç ölçülmemiş** — `system/kernel/linux.nix:72-78` (CPU_MITIGATIONS, MITIGATION_SLS, X86_KERNEL_IBT), `system/kernel/power.nix:21-22`, `linux.nix:80-90` (sertleştirmeler) — Canlı: `spectre_v2 = Vulnerable; IBPB: disabled; STIBP: disabled`, `spec_store_bypass = Vulnerable`, `spec_rstack_overflow = Vulnerable`, `vmscape = Vulnerable`, `spectre_v1` yalnız kısmi azaltma. `CONFIG_CPU_MITIGATIONS` kapalı olduğu için `kernel/cpu.c` `mitigations=` parametresini yok sayıyor; boot günlüğünde "Kernel compiled without mitigations, ignoring 'mitigations'; system may still be vulnerable" satırı var. Yani `power.nix:22` hiçbir şey yapmıyor ve önerilebilecek "`mitigations=on` ile A/B" bu çekirdekte cmdline ile yapılamaz. Ek olarak `HARDENED_USERCOPY`, `SLAB_FREELIST_HARDENED`, `LIST_HARDENED`, `INIT_STACK_NONE`, `RANDOMIZE_KSTACK_OFFSET_DEFAULT` ve `KMALLOC_PARTITION_RANDOM` de kapalı; bunlar bellek bozulması hatalarının istismarını zorlaştıran katmanlar ve yorumdaki "her ayırma/kopyada maliyet" gerekçesi de ölçümsüz. Neden önemli: tarayıcıda güvenilmeyen kod çalıştıran, uzun süre açık kalan bir dizüstü. Bu CPU'da (`ibrs_enhanced` = AutoIBRS bayrağı var, `retbleed: Not affected`) çalışma zamanı azaltmalarının maliyeti zaten düşük olmalı, yani "~%3-7" büyük olasılıkla bu donanım için abartılı. Somut öneri: `power.nix:22`'deki ölü parametreyi kaldır ya da yorumu "derleme zamanı tek otorite" diye düzelt. Ölçmek istenirse `CPU_MITIGATIONS` açık bir derlemeyle (ya da açık bir derlemede `mitigations=off/auto`) oyun kare süresi ve derleme süresi A/B'si yap. Kullanıcı kararı olarak kalacaksa yorum "ölçülmedi, bilinçli risk" demeli.

**[Orta] Kendi çekirdeğin güncelleme sinyali yok** — `system/kernel/linux.nix:25-30`, `system/kernel/linux/README.md:44-49` — Sorun: `src` sabit `linux-7.3.tar.xz`. nixpkgs `linuxPackages` yolu `nix flake update` ile stable sürümleri kendiliğinden alır; bu yol almaz. 7.3.x geçişi README'de yazılı (`version` + `src` hash; 0001/0002 "genelde temiz uygulanır"), yani "elle rebase" yalnız büyük sürümde ya da CachyOS final çıkınca gerekiyor. Eksik olan tetikleyici: kimin hangi sinyalle 7.3.x'e geçeceği tanımlı değil. kernel.org'a göre 7.3 2026-10-18'de çıktı ve henüz 7.3.1 yok; açık şu an süreç açığı, yamalanmamış bilinen bir hata değil. Mitigation ve sertleştirmelerin kapalı olması bu açığın ağırlığını artırıyor. Somut öneri: kernel.org `releases.json`'u okuyup `linux.nix` sürümüyle kıyaslayan küçük bir kontrol (ör. `scripts/verify-context.sh` içine uyarı) ve README'ye "CachyOS 7.3 final çıkınca 0001'i sil" tetikleyicisi.

**[Orta] Lazy RCU etkisiz: hiçbir CPU offload edilmemiş** — `system/kernel/power.nix:31-32`, `system/kernel/linux.nix:49-50` — Canlı: `enable_rcu_lazy = Y`, ama `CONFIG_RCU_NOCB_CPU_DEFAULT_ALL` kapalı, cmdline'da `rcu_nocbs=` ya da `nohz_full=` yok ve `rcuo*` çekirdek iş parçacığı sayısı 0. 7.3 kaynağında `kernel/rcu/Kconfig:349-350` "These delays happen only on rcu_nocbs CPUs" diyor; `kernel/rcu/tree.c:3202-3205` `lazy` bayrağını yalnız `rcu_rdp_is_offloaded()` dalında kullanıyor. Yani `rcutree.enable_rcu_lazy=1` bu yapılandırmada hiçbir şey yapmıyor. `linux.nix:49`'daki "NO_HZ_FULL: RCU_NOCB → RCU_LAZY zinciri bunu istiyor" gerekçesi de eksik: `RCU_NOCB_CPU` `RCU_EXPERT || NO_HZ_FULL` istiyor ve canlıda `CONFIG_RCU_EXPERT=y`; `NO_HZ_FULL` ise `CONTEXT_TRACKING_USER` ve `VIRT_CPU_ACCOUNTING_GEN` getiriyor. Neden önemli: `power.md:308-348`'deki +0,88 W boşta farkının birincil adayı olarak eklenen ayar fiilen hiç devreye girmedi; bu farkın kapanıp kapanmadığı bu yüzden bilinemiyor. Somut öneri: `rcu_nocbs=all` ekleyip (davranışsal değişiklik, `nh os build` + reboot) `rcuo` iş parçacıklarının oluştuğunu doğrula ve `power.md` protokolüyle boşta W ölç. Kazanç yoksa hem parametreyi hem `tickrate = "full"` gerekçesini kaldır.

**[Orta] Pil maskesi "bedava" değil: reponun kendi ölçümü Zen5c'yi pahalı buluyor** — `system/kernel/cores.nix:1,7`, `system/kernel/power-display.nix:80` (`MASK=1,3,5,7,9,11,13,15`), `Documentation/aerox16/cpu-hybrid.md:145-210`, `git show 92759a2` — Sorun: "bedava" ifadesi koddaki yorumda değil, commit mesajında ve `cpu-hybrid.md:149`'da. Aynı belgenin ölçümü pilde iso-frekansta (2,0 GHz) Zen5c'nin 14/14 turda daha fazla enerji harcadığını (medyan ×1,10, ana tabloda ×1,141) ve maskeli masaüstü yüzünden Zen5c çekirdeklerinde %4,9-10,4 arka plan meşguliyeti olduğunu gösteriyor. Üstüne maske pilde 16 mantıksal CPU'yu 8'e indiriyor; çok iş parçacıklı yük ölçülmemiş (belge bunu sınır olarak kendisi yazıyor). Not: nix derlemeleri maskeden muaf (`cores.nix:10`, `power-display.nix:89`), yani kayıp tarayıcı/Electron gibi kullanıcı yüklerinde. Neden önemli: pilde enerji kazandıran şey PPD'nin 2,0 GHz tavanı; maske ise ölçüme göre küçük ama tutarlı bir enerji ve paralellik bedeli ödetiyor. Somut öneri: pilde maskesiz (0-15) ve maskeli boşta + hafif yük W ölçümü; fark yoksa ya da maskesiz daha iyiyse pil kolunu kaldır, maske yalnız `cores.nix` boot değeri olarak bile gereksizleşir.

**[Düşük] AutoFDO profili: 2 MB ikili, sürüm-bağlı ve kazancı ölçülmemiş** — `system/kernel/linux/kernel.afdo` (git'te, 667fa0f), `linux.nix:17-21,54` — Sorun: profil o kaynak+config+LLVM 22 için üretildi; 7.3.x bump'ında README profili silmeyi söylemiyor (yalnız 7.4 için söylüyor), bayatlayan profil kısmen eşleşir ve kazanç sessizce azalır. `Documentation/` içinde AutoFDO için ölçüm yok; `~/.cache/kernel-afdo` 722 MB. Önem düşürüldü: maliyet tek seferlik ve README'de bump davranışı kısmen yazılı. Somut öneri: README'ye "7.3.x'te profil korunur/yenilenir" kararını ekle; istenirse profilsiz/profilli A/B; `~/.cache/kernel-afdo` profil üretildikten sonra silinebilir.

**[Düşük] `ryzen_smu` her açılışta yükleniyor, repoda tüketicisi yok** — `system/kernel/ryzen-smu.nix:79-80` (`boot.kernelModules`), `:26-60` (postPatch), `:12-17` (pinli rev 2025-09-21) — Canlı: modül yüklü, `/sys/kernel/ryzen_smu_drv/{smn,rsmu_cmd,mp1_smu_cmd}` root yazılabilir. Yorumun işaret ettiği `~/aero-eg61h` içinde ve depoda `ryzen_smu` geçen başka bir dosya yok. Her çekirdek değişiminde modül yeniden derleniyor ve postPatch bakımı istiyor. Somut öneri: tüketici yoksa `boot.kernelModules`'tan çıkar (modül paket olarak kalabilir, gerekince `modprobe`), ya da tüketiciyi yorumda adıyla yaz.

**[Düşük] Çok sayıda `lib.mkForce`** — `system/kernel/linux.nix:58-118` — `structuredExtraConfig` içinde 39 `mkForce` var (sayıldı). Yorum (`linux.nix:56-57`) nedenini "nixpkgs common-config ile çelişen düz değer eval hatası" olarak veriyor; bu doğru bir mekanizma ve gereksiz kalan bir `mkForce` zararsız, gerekli olan biri kaldırılırsa eval hatası verir, yani bozulma sessiz değil. Önem Orta'dan düşürüldü. Somut öneri: istenirse `.config` çıktısını baseline olarak saklayıp bump'ta fark kontrolü.

**[Düşük] Dirty writeback 60 sn ve commit=60 veri kaybı penceresini genişletiyor** — `system/kernel/power.nix:58-59` (`dirty_writeback_centisecs=6000`, `dirty_expire_centisecs=6000`), `power.nix:63` (`commit=60`) — Canlı: 6000/6000. Güç kesintisinde (dizüstünde batarya bitmesi, çekirdek çökmesi) kayıp penceresi bir dakikayı aşabiliyor. Gerekçe (NVMe uyanmaları) `Documentation/aerox16/power.md`'de var. Öneri: kayıp riski/kazanç dengesini yorumda belirt; istenirse 30 sn ile yeniden ölç. Güç tarafı kapsam dışı, yalnız bellek yazım politikası olarak not düşüldü.

**[Düşük] Askıda kalmış yorum** — `system/kernel/sched.nix:124` — `# Gerçek RT değil: scx_lavd'ı bypass eder.` satırı yanlış girintili ve altındaki `ioprio = 0` ile ilgisi yok; büyük olasılıkla kaldırılmış bir `softrealtime` ayarından kalmış. Öneri: neyi anlattığını yazarak düzelt ya da sil; `nixfmt` ağaç geneline çalıştırılmamalı (CLAUDE.md).

**[Öneri] `CONFIG_ZSWAP` derlemede açık, boot'ta kapalı** — `system/kernel/power.nix:28-29` — Canlı: `CONFIG_ZSWAP=y`, `CONFIG_ZSWAP_DEFAULT_ON=y`, `/sys/module/zswap/parameters/enabled = N`. Çalışma zamanı etkisi yok; `ZSWAP_DEFAULT_ON = mkForce no` ile cmdline parametresi gereksizleşir. Yalnız düzen.

**[Öneri] Kullanılmayan çekirdek özellikleri** — `/proc/config.gz`: `DAMON_RECLAIM`, `DAMON_LRU_SORT`, `DAMON_STAT`, `ZRAM_BACKEND_*` (çoklu backend) derlenmiş. Kazanç küçük (birkaç yüz KB, biraz derleme süresi). `CMA` kapatılmamalı: bazı sürücüler (DMA) ona yaslanabilir, doğrulanmadan dokunma.

## Yorumlarla/belgelerle çelişen veya desteklenmeyen iddialar

| İddia | Yer | Durum |
|---|---|---|
| "mitigations=off ~%3-7 kazanç" | `power.nix:21` | Ölçüm yok. Parametre ayrıca ölü: `CPU_MITIGATIONS=n` çekirdekte `mitigations=` yok sayılıyor (boot günlüğü). |
| "lazy RCU: +0.88 W boşta" | `power.nix:31`, `linux.nix:49` | Ayar etkisiz: offload edilmiş CPU yok (`rcuo` 0, `rcu_nocbs` yok). +0,88 W ölçümü CachyOS↔nixpkgs toplam farkı (`power.md:308-331`), lazy RCU'ya ayrılmamış. |
| "NO_HZ_FULL: RCU_NOCB → RCU_LAZY zinciri bunu istiyor" | `linux.nix:49` | Eksik: `RCU_EXPERT=y` olduğu için `RCU_NOCB_CPU` NO_HZ_FULL olmadan da seçilebilir. |
| "Zen5c maske pilde bedava" | `92759a2`, `cpu-hybrid.md:149` | Kendi ölçümüyle çelişiyor: iso-frekansta Zen5c ×1,10 enerji, 14/14 tur. |
| "scx_lavd Zen5/Zen5c kapasite farkından habersiz" | `Documentation/gaming.md:631` | scx 1.1.4 için yanlış: `scx_utils` kapasiteyi `amd_pstate_prefcore_ranking`'den okuyor (canlı 202/196 vs 135, oran ≥1,3 → big/LITTLE), lavd performans modunda büyük çekirdeği tercih ediyor; `cpu-hybrid.md:218` ölçümü de bununla uyumlu. |
| "Çekirdek -mno-sse/-mno-avx ile derlenir → Zen 5'in vektör komutları kullanılmaz" | `linux.nix:61-62` | Doğru: `arch/x86/Makefile:76` `-mno-avx` veriyor; asm crypto yolları `-march`'tan bağımsız, çalışma zamanında seçiliyor. Yorum MZEN5'in etkisini anlatıyor, sorun yok. |
| "split_lock_mitigate=0 zaten gecikme cezası vermiyor ama her erişim yine trap" | `linux.nix:130-131` | Tutarlı: canlı `kernel.split_lock_mitigate = 0`, parametre `split_lock_detect=off` trap'i de kaldırıyor. |
| "Önbellek yok → her bump yerel derleme (~40-60 dk ThinLTO)" | `linux.nix:5` | Bu oturumda ölçülmedi (derleme yapılmadı). |
| "AutoFDO ile profilli derleme sıcak yolları iyileştirir" | `linux.nix:17-21`, `kernel-afdo.sh:4-6` | Uygulama doğru, build-id eşleşiyor; kazanç ölçümü yok. |
| "zram 16 GB" | `memory.nix:4` | Doğru (ondalık GB): 50% × 30,47 GiB = 15,24 GiB = 16,4 GB. |
| "BORE ..." | `0002-bore-cachy-7.3.patch` | BORE canlı etkin (`sched_bore=1`). Kazanç ölçümü bu branşta yok. |
| "NR_CPUS=32 (16 thread için yeterli)" | `linux.nix:68-70` | Doğru: 16 mantıksal CPU. |

## Sadeleştirme / silinebilecekler

- **`mitigations=off` (`power.nix:22`):** derleme zamanı kapatmasıyla etkisiz; sil ya da yorumla.
- **`rcutree.enable_rcu_lazy=1` (`power.nix:32`):** `rcu_nocbs=all` olmadan etkisiz; ya tamamla ve ölç ya da sil.
- **`ryzen_smu` `boot.kernelModules`:** repoda tüketici yok; isteğe bağla.
- **Pil afinite maskesi (`power-display.nix:80` pil kolu, `cores.nix:7`):** ölçüm aleyhine; yeniden ölçüp kaldırmaya aday.
- **`~/.cache/kernel-afdo` (722 MB):** profil üretildikten sonra gereksiz (repo dışı).
- **DAMON_* ve fazla zram backend'leri:** küçük kazanç, istenirse `mkForce no`.

## Öncelikli yapılacaklar

1. **Lazy RCU'yu tamamla ya da kaldır:** `rcu_nocbs=all` ile `rcuo` iş parçacıklarını doğrula, `power.md` protokolüyle boşta W ölç; sonuca göre parametreyi ve `NO_HZ_FULL` gerekçesini güncelle.
2. **Güvenlik kararını açık hale getir:** ölü `mitigations=off`'u kaldır; kazanç iddiasını ya bir `CPU_MITIGATIONS=y` derlemesiyle A/B ölç ya da "ölçülmedi, bilinçli risk" diye işaretle.
3. **Pil maskesini yeniden ölç:** maskeli/maskesiz pilde boşta ve hafif çok iş parçacıklı yükte W; ölçüm aleyhine kalırsa pil kolunu kaldır.
4. **7.3.x güncelleme sinyali:** kernel.org sürümünü `linux.nix` ile kıyaslayan bir uyarı; CachyOS 7.3 final çıkınca 0001'i silme tetikleyicisi.
5. **Küçük temizlik:** `sched.nix:124` askıdaki yorum, `ryzen_smu` boot yüklemesi, `gaming.md:631`'deki lavd iddiası.

## Sonuç (yapılandırılmış özet)

- Puan: **5,5/10** (ilk rapor 6/10)
- En önemli bulgular: güvenlik azaltmalarının derleme zamanında kapalı olması ve kazancın ölçülmemesi (Yüksek); güncelleme sinyalinin olmaması (Orta); lazy RCU'nun etkisiz olması (Orta); pil maskesinin kendi ölçümüyle çelişmesi (Orta).
- Canlı doğrulamalar: çalışan çekirdek yapılandırmayla uyumlu; build-id eşleşiyor; BORE, LTO, MZEN5, MGLRU, THP etkin; lazy RCU parametresi açık ama offload edilmiş CPU yok; scx inactive (boşta sıfır maliyet); zram 15,2 GiB, swap kullanılmıyor; Zen5 (0,2,4,6 + SMT) ve Zen5c (1,3,5,7 + SMT) topolojisi `cores.nix` ile uyumlu.
- Bu branşta derleme/switch yapılmadı; tüm kanıtlar salt-okunur okumalardan.

## Doğrulama notu

Doğrulama tarihi: 2026-10-20. Önceki (zayıf model) doğrulama notu bu bölümle değiştirildi. Yöntem: her Yüksek/Orta bulgu kod satırıyla karşılaştırıldı; salt-okunur canlı okumalar (`/proc/cmdline`, `journalctl -k -b`, `/proc/config.gz`, `/sys/devices/system/cpu/vulnerabilities/*`, `/sys/module/rcutree/parameters/*`, `ps` ile `rcuo*` sayımı, `amd_pstate_prefcore_ranking`, `zramctl`, `/proc/swaps`, `/proc/meminfo`, `lsmod`); store'daki `linux-7.3.tar.xz` kaynağından `kernel/rcu/Kconfig`, `kernel/rcu/tree.c`, `kernel/cpu.c`, `arch/x86/Makefile`, `arch/x86/Kconfig`; scx 1.1.4 kaynağından `scx_lavd/src/cpu_order.rs` ve `scx_utils/src/topology.rs`; kernel.org `releases.json`. Build, switch, git yazma ve sudo yapılmadı.

**Doğrulanan:**
- Güvenlik azaltmaları (Yüksek): `linux.nix:75-78` ve canlı config'te `CPU_MITIGATIONS`, `X86_KERNEL_IBT` kapalı; canlı `spectre_v2`, `spec_store_bypass`, `spec_rstack_overflow`, `vmscape` Vulnerable. `Documentation/` içinde mitigation ölçümü yok. Yüksek korundu.
- Pil maskesi (Orta): maske ve nix-daemon muafiyeti kodla uyumlu; "bedava" iddiası çürük. Ancak gerekçe değiştirildi (aşağıda).
- AutoFDO: `kernel.afdo` 2 076 040 bayt, 667fa0f'te git'te; `~/.cache/kernel-afdo` 722 MB; ölçüm yok.
- `ryzen_smu`: `boot.kernelModules` satır 80, modül canlı yüklü; `--replace-fail` ve pinli rev var.
- zswap, dirty writeback (6000/6000, `commit=60`), DAMON/zram backend derlenmiş, `sched.nix:124` girinti bozukluğu.

**Çürütülen veya düzeltilen:**
- "Kendi çekirdeğin bakım maliyeti belgelenmemiş" (Yüksek → Orta): README'de bump kontrol listesi var (`README.md:44-49`); 7.3.x geçişi yalnız `version` + `src` hash, "elle rebase" değil. 7.3 iki gün önce çıktı, 7.3.x yok. Kalan açık yalnız güncelleme sinyali.
- `mkForce` sayısı 39, 41 değil (önceki not da 41 diyordu, yanlıştı). "Sessiz bağımlılık" yanlış: gerekli bir `mkForce` kaldırılırsa eval hatası verir. Orta → Düşük.
- AutoFDO Orta → Düşük: tek seferlik maliyet, README bump davranışını kısmen yazıyor.
- scx_lavd bulgusu silindi: belge iddiası (`gaming.md:631`) scx 1.1.4 için yanlış; `scx_utils` kapasiteyi `amd_pstate_prefcore_ranking`'den (canlı 202/196 ve 135) okuyup big/LITTLE ayrımı yapıyor, lavd performans modunda büyük çekirdeği seçiyor. Belgedeki iddia "çelişen iddialar" tablosuna taşındı.
- "-mno-avx ifadesi fazla genel" bulgusu silindi: `arch/x86/Makefile:76` `-mno-avx` veriyor ve yorum MZEN5'in etkisini doğru anlatıyor; asm crypto yolları `-march`'tan bağımsız.
- "`memory.nix:4` zram 16 GB yanlış" bulgusu silindi: 15,24 GiB = 16,4 GB (ondalık), yorum doğru.
- "`vm.max_map_count` yanlış dosyada" bulgusu silindi: gerekçesi oyun (`sched.nix:209`), oyun dosyasında durması savunulabilir.
- zswap Düşük → Öneri: çalışma zamanı etkisi yok.
- "Mitigation compile-time kapatmasının geri dönüşü pahalı" düzeltildi: asıl sorun cmdline'ın ölü olması; A/B önerisi buna göre yeniden yazıldı.
- Önceki notun "`split_lock_mitigate=0` yorumu yanlış mekanizma" eki çürütüldü: canlı `kernel.split_lock_mitigate = 0`, yorum bu durumda trap'in sürdüğünü ve `split_lock_detect=off`'un onu da kaldırdığını anlatıyor; tutarlı.
- Önceki notun "lazy RCU yalnız atıf/hipotez" yorumu eksikti: ayar fiilen etkisiz (aşağıda).
- Önceki notun "`-mno-avx` kanıtlanmadı" ifadesi: çekirdek Makefile'ı ile kanıtlandı.

**Eklenen (rapor kaçırmış):**
- **[Orta] Lazy RCU etkisiz:** `rcu_nocbs=` yok, `RCU_NOCB_CPU_DEFAULT_ALL` kapalı, `rcuo*` iş parçacığı 0; `Kconfig:349-350` ve `tree.c:3202-3205` lazy'nin yalnız offload edilmiş CPU'larda çalıştığını gösteriyor. `NO_HZ_FULL` gerekçesi de eksik (`RCU_EXPERT=y`).
- **Yüksek bulguya ek:** `mitigations=off` ölü (boot günlüğü: "Kernel compiled without mitigations, ignoring 'mitigations'"); sertleştirmeler de kapalı (`linux.nix:80-90`); Zen 5'te AutoIBRS var, "~%3-7" muhtemelen abartılı.
- **Pil maskesine ek:** `cpu-hybrid.md`'nin kendi ölçümü (iso-frekansta Zen5c ×1,10 enerji, 14/14 tur, Zen5c'lerde %4,9-10,4 arka plan meşguliyeti) maskenin aleyhine; raporun "make -j16" deney önerisi nix-daemon muafiyeti nedeniyle yanlış hedefti.
- **`ryzen_smu` tüketicisi yok:** `~/aero-eg61h` ve depoda kullanan dosya bulunamadı.

**Puan:** 6/10 → **5,5/10**. Çürütülen dört düşük bulgu ve iki önem düşürmesi raporu hafifletiyor, ama eklenen iki somut sorun (lazy RCU'nun hiç devreye girmemesi, mitigations cmdline'ının ölü olması) ve pil maskesinin kendi ölçümüyle çelişmesi, branşın "ölçüme dayalı" iddiasını raporun ilk hâlinden daha fazla zayıflatıyor.
