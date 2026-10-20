# Nix daemon, sistem temeli ve sürdürülebilirlik

## Kapsam (incelenen dosyalar)

- `system/nix.nix` (45 satır): substituters, trusted-users, nh GC, haftalık optimise, direnv, nix-ld
- `system/init/locale.nix`, `system/init/limine.nix` (bootloader, nesil sayısı)
- `system/sound.nix` (PipeWire, DSP zinciri), `system/virt.nix`
- `scripts/verify-context.sh` ve betik dizini (listeleme), `statix.toml`
- `flake.nix` (girdiler, `follows`), `configuration.nix` (import listesi), `lib/kor/schema.json` (gc/boot varsayılanları)
- `home/apps/backup.nix` ve `home/shell/fish.nix` (yedek ve elle GC yolu)
- `Documentation/` (dizin yapısı ve `aerox16/`, `upstream/`), `README.md`, `CLAUDE.md`, `.gitignore`
- `system/kernel/linux/README.md` yalnız bakım yükü bağlamı için
- Git geçmişi: `git log --stat`, `--shortstat`, çalışma ağacı (`git status`), iki deponun uzak dal durumu
- Canlı salt-okunur ölçümler: profil nesilleri, `nix path-info -sS`, `systemctl list-timers`, `journalctl --user`, `nix config show`, `nix eval …options.nix.settings.definitionsWithLocations`, `pactl list short sinks` / `pactl list cards`, `/sys/firmware/efi/efivars` (önyükleme girdileri), `df`
- Çalıştırılan araçlar: `statix check .` (temiz), `deadnix --fail . --exclude ./hardware-configuration.nix` (temiz), `nix eval --raw .#…toplevel.drvPath` (eval, ~10 sn). Derleme ve switch yapılmadı.

Kapsam dışında kalan modüller (kernel, Ryoku, Hyprland) yalnız bağlam için okundu.

## Genel yargı

Temel katman tek bir kullanıcının kendi laptopu için ayrıntılı ve kendi kendini denetleyen bir yapıda. `nix.nix` kısa ve gerekçeli: `connect-timeout`/`fallback` ile üçüncü taraf önbellek arızası switch'i kilitlemiyor, nh GC `keep-since`+`keep` ile çalışıyor (19 Eki çalıştı, 19 nesil hepsi son 4 güne ait, yani politika tutarlı), optimise haftalık. `statix` ve `deadnix` sıfır bulgu veriyor; eval hatasız ve yaklaşık 10 saniyede dönüyor. `verify-context.sh` grep yerine eval'e dayanıyor.

Asıl zayıflık kod kalitesinde değil, **felaket kurtarmada**: yapılandırmanın makine dışında kullanılabilir bir kopyası yok. Restic yedeği her gün "skipped" oluyor (rclone yapılandırması yok), `aero-eg61h` girdisi yerel yola bağlı ve kilitli rev uzak depoda yok, ana depo uzaktan 1 commit (+16.439 satır) ve ~99 çalışma ağacı kaydı geride. Disk ölürse GitHub'daki sürüm değerlendirilemez. İkinci zayıflık belgelenmemiş rollback yolu: Limine menüsü ve GC politikası doğru, ama `ngc` alias'ı politikayı atlayıp tek nesil bırakıyor ve README geri alma adımı içermiyor.

Genel puan **5,5/10**. Temel ayarlar ve doğrulama kapısı sağlam; bir yıl sonra yazarı tarafından bakılabilir. Ama bugünkü haliyle tek bir disk arızası, bu depodaki son haftaların işini ve sürücü girdisini birlikte kaybettirir.

## Güçlü yönler

- **Nix daemon ayarları gerekçeli ve küçük.** `system/nix.nix:14-16` `connect-timeout = 5` ve `fallback = true`; `system/nix.nix:23-27` auto-optimise yerine haftalık optimise. `nix-optimise.timer` aktif (son çalışma 19 Eki).
- **GC gerçekten çalışıyor ve politika tutarlı.** `nh-clean.timer` aktif, son çalışma Pzt 19 Eki 00:09, sonraki 26 Eki. Retention `--keep-since 4d --keep 3` (`system/nix.nix:33-34`, varsayılanlar `lib/kor/schema.json:420-422`). Canlıda 19 nesil (`system-228`…`system-246`) var ve hepsi 17-19 Eki tarihli; yani 4 günlük pencereyle uyumlu, GC'nin bozuk olduğu anlamına gelmiyor.
- **Doğrulama kapısı eval tabanlı.** `scripts/verify-context.sh:39-49` sistem ve HM `drvPath` değerlendiriyor; `:70` deadnix tek istisnalı; `statix.toml` kapatılan iki kuralı gerekçeli. Üç kontrol de temiz.
- **Bootloader nesil eşlemesi tek kaynaktan.** `system/init/limine.nix:13` `maxGenerations = boot.generations` ← `lib/kor/schema.json:427` (varsayılan 10). ESP %50 dolu (506M/1022M), 10 nesil için yer var.
- **Gizli veriler.** `.gitignore` `secrets/` içeriğini dışlıyor; dizin `drwx------`; geçmişte hiç commit edilmemiş. Yalnız varlık ve izin değerlendirildi.
- **Ses yığını modern.** `system/sound.nix:25-32` PulseAudio kapalı, PipeWire+ALSA+Pulse, 32-bit ALSA, `security.rtkit`.
- **Flake girdi yönetimi bilinçli.** `flake.nix:33-50` Ryoku/niri-glass için `follows`/`flake=false` kararları glibc uyumsuzluğu gerekçesiyle yazılı.
- **Yedek kapsamı iyi düşünülmüş** (çalışmasa da): `home/apps/backup.nix` `DLC.7z`, `result*`, Steam oyun dosyaları ve önbellekleri dışlıyor.

## Bulgular (önem sırasına göre)

**[Yüksek] Yapılandırmanın makine dışında çalışan bir kopyası yok** — `home/apps/backup.nix:27-39`, `flake.nix:56-60`, `flake.lock:3-16`, git uzak dalları — Üç olgu birleşiyor:
1. `restic-backups-gdrive.timer` aktif görünüyor, ama servis her tetikte `ConditionPathExists=/home/zixar/.config/rclone/rclone.conf was not met` ile atlanıyor (`journalctl --user -u restic-backups-gdrive`: 13-20 Eki her gün "skipped"). Koşul atlaması `failed` sayılmadığı için hiçbir uyarı üretmiyor. Yedek fiilen hiç alınmamış.
2. `aero-eg61h` girdisi `git+file:///home/zixar/aero-eg61h`; lock `rev a047d3f…` ile sabitli, ama bu commit uzak depoda **yok**: `/home/zixar/aero-eg61h` `master...origin/master [ahead 1]`, `git branch -r --contains a047d3f` boş; ayrıca o depoda 6 değişmiş ve 3 izlenmeyen dosya var. `origin/zixar` dalındaki `flake.lock` da aynı rev'i istiyor. Yani GitHub'dan klonlanan bu depo, yol düzeltilse bile değerlendirilemez.
3. Ana depo `zixar...origin/zixar [ahead 1]` (`667fa0f`, çekirdek işi) ve çalışma ağacında ~99 kayıt (46 `A`, 39 `M`, 9 `AM`, 1 `MM`, 4 `??`; sayı oturum boyunca değişiyor), bunların içinde Kor Merkezi uygulamasının tamamı.
Neden önemli: tek NVMe arızasında hem son haftaların işi hem sürücünün kilitli commit'i kaybolur. Öneri: `aero-eg61h`'yi push edip girdiyi `github:siksar/aero-eg61h` yapın (uzak zaten var, öneri ucuz); ana depoyu push edin; yedek ertelendiyse timer'ı kapatın ya da koşulsuz başarısız olacak biçimde bırakın ki sessiz "aktif" görüntüsü yanıltmasın.

**[Orta] Rollback yolu belgelenmemiş ve elle GC politikayı atlıyor** — `README.md`, `home/shell/fish.nix:10`, `system/nix.nix:34` — Mekanizma var (Limine'de 10 nesil, GC en az 3 nesil / 4 gün), ama README Limine'i ve geri almayı hiç anmıyor (`grep -i 'limine\|rollback\|geri al' README.md` boş). `ngc = "nh clean all"` `--keep` vermiyor; nh 4.4.2 varsayılanı `--keep 1` (`nh clean all --help`). Kötü bir switch'ten sonra alışkanlıkla `ngc` çalıştırılırsa Limine'de yalnız güncel (bozuk) nesil kalır. Öneri: alias'ı `nh clean all --keep 3 --keep-since 4d` yapın (ya da şemadaki değeri kullanın); README'ye kısa bir "geri alma" bölümü ekleyin (Limine'den önceki nesil, `nixos-rebuild switch --rollback`, GC'nin tuttuğu nesil sayısı).

**[Orta] `trusted-users` içinde `@wheel` parolasız root eşdeğeri; yorumdaki gerekçe geçersiz** — `system/nix.nix:11-12` — Wheel'in tek üyesi `zixar`; `security.sudo.wheelNeedsPassword` tanımlı değil, yani sudo parola istiyor. Trusted user ise daemon'a imzasız yol ve keyfi substituter verebildiği için kullanıcı olarak çalışan herhangi bir süreç parolasız root'a yükselebilir. Yorum "flake nixConfig önbellekleri (extra-substituters) için şart" diyor, ama `accept-flake-config = false` (`nix config show`), `flake.nix`'te `nixConfig` yok ve üç önbellek de sistem düzeyinde NixOS modüllerinden geliyor (bkz. sonraki madde). Yani yazılı gerekçe bu yapılandırmada karşılıksız. Etkin değerdeki ikinci `root` nixpkgs `nixos/modules/config/nix.nix` varsayılanından birleşiyor, kaynakta tekrar yok. Öneri: `@wheel`'i kaldırıp `nh`/`nix build`'in hâlâ çalıştığını deneyin; kalacaksa yorumu gerçek gerekçeyle ve risk kabulüyle değiştirin.

**[Düşük] `ryotunes.cachix.org` önbelleği bir üçüncü taraf modülden sessizce geliyor** (Orta'dan düşürüldü; kaynak bulundu) — `system/desktop/ryoku.nix:147` — `definitionsWithLocations` ile ölçüldü: `ryotunes.cachix.org` ve anahtarı, `ryoku.nixosModules.default` (upstream `nix/modules/ryoku.nix:987-991`) üzerinden geliyor; flake `nixConfig`'den değil. `nyx-cache.chaotic.cx` ise `usr/steam.nix:50-51`'de açıkça tanımlı. Üçüncü taraf bir NixOS modülünü içe aktarmak zaten root düzeyinde güven demek, bu yüzden ek önbelleğin marjinal riski küçük; sorun görünürlük: depoda bu güveni söyleyen tek satır yok. Öneri: `system/desktop/ryoku.nix:147` yanına bir yorum satırı.

**[Düşük] Büyük commit'ler** (Yüksek'ten düşürüldü) — `667fa0f` — 13 dosya, +16.439 satır; ama bunun 14.688 + 1.322 satırı CachyOS/BORE'dan alınmış dış yamalar ve 2 MB'lık `kernel.afdo` profili. Commit tek bir konuyu (7.3 çekirdeğe geçiş) taşıyor; yamalar birbirine bağımlı, ayrı commit'lere bölmek bisect'e bir şey kazandırmaz. Gerçek kusur geçmişteki `474a56e` ("ana checkout'un commit edilmemiş çalışması…") ve `ebff2db` ("wip") gibi kapsamsız commit'ler ve büyük çalışma ağacı (yukarıdaki Yüksek bulguda). Son 38 commit'te ortalama ~1040 ekleme.

**[Düşük] Ses DSP hedef sink'inin yokluğu bir hata değil, profil davranışı** (Orta'dan düşürüldü) — `system/sound.nix:101` — `pactl list cards`: `alsa_card.pci-0000_65_00.6` için UCM iki ayrı profil sunuyor, `HiFi (Headphones, Mic1)` ve `HiFi (Mic1, Speaker)`; etkin profil Headphones ve Headphones sink'i `RUNNING`. Yani kulaklık takılıyken Speaker sink'i tasarım gereği yok; rapordaki "DSP sessizce boşa düşüyor" yorumu ölçümle desteklenmiyor. Kalan küçük risk: kulaklık takılıyken de `effect_input.hoparlor` sink'i (priority 2000) listede duruyor ve hedefi yok; kullanıcı onu seçerse ses hedefsiz bir zincire gider. PCI adresi bu sabit donanımlı laptopta pratikte değişmez. `sound.nix:91` "gerçek hoparlör sink'i 1000'de" iddiası, Speaker profili etkin değilken ölçülemedi. Öneri: hoparlör profiline geçince `pw-dump` ile önceliği ölçüp tarihli not düşün.

**[Düşük] systemd-boot "yedeği" donmuş durumda** (Orta'dan düşürüldü; NVRAM ile kısmen doğrulandı) — `system/init/limine.nix:8, 15` — `efivars` okundu: BootOrder `000D` (Limine, `\efi\limine\BOOTX64.EFI`) ilk, `0012` (`\EFI\BOOT\BOOTX64.EFI`) ikinci, `000F` (Linux Boot Manager, `\EFI\systemd\systemd-bootx64.efi`) üçüncü. Yani yorumdaki F12 girdisi NVRAM'de var; "yorum config ile çelişiyor" iddiası yanlış. Ama `systemd-boot.enable = false` olduğu için bu yükleyici ve girdileri switch'lerde güncellenmiyor; büyük olasılıkla GC'lenmiş nesillere işaret ediyor ve gerçek bir yedek değil (ESP okunamadı, doğrulanmadı). Ayrıca NVRAM'de 20 girdi var, bunların 8'i yinelenen "Linux Boot Manager", biri eski `ubuntu\shimx64.efi`. Öneri: yorumu "donmuş, güncellenmeyen girdi" diye düzeltin; gerçek yedek Limine'deki nesil listesidir.

**[Düşük] Doğrulama kapısı untracked .nix dosyalarını göstermiyor** — `scripts/verify-context.sh:39-49` — İçe aktarılan ama `git add` edilmemiş bir modül eval'de yüksek sesle düşer (Nix izlenmeyen yolu görmez); sessiz kalan durum yalnız hiç içe aktarılmayan dosya, yani zaten etkisiz kod. Şu an untracked `.nix` yok. Öneri isteğe bağlı: `git ls-files --others --exclude-standard -- '*.nix'` boş değilse uyarı basın.

**[Düşük] `verify-context.sh` içinde eskimiş "zemin" satırı** — `scripts/verify-context.sh:95` — `cosmic-comp` sürümünü yazdırıyor (`1.9.0` dönüyor); COSMIC `dd11422` ile kaldırıldı. Satır hata vermiyor ama kullanılmayan bileşeni "zemin" diye raporluyor. Öneri: silin.

**[Düşük] Derleme maliyeti depoda kayıtlı değil** (Orta'dan düşürüldü) — `system/kernel/linux.nix`, `system/kernel/linux/README.md` — Sistem closure'u 39.910.692.240 bayt (~39,9 GB; en büyük parçalar proton-cachyos 1,7 GB, GE-Proton kaynağı 1,6 GB, nvidia 0,96 GB, clang 21 ve 22 lib'leri). Kök bölüm 635/904 GB dolu; `/nix/store`'a özgü boyut ölçülmedi ("69 GB" iddiası doğrulanamadı, metinden çıkarıldı). Yerel çekirdek derleme süresi hiçbir yerde yazılı değil. Bu bir eksik belge, işlevsel bir sorun değil.

**[Düşük] Depo kökünde geçici artefaktlar** — `DLC.7z` (2,998 GB), `power-audit.tar.gz`, `result` (18 Eki tarihli bir sistemi GC kökü olarak tutuyor), `.swp`, boş `Claude/`, untracked `ryzen-ai-350-linux-ekim-2026.md`. Git'e girmiyorlar ve yedek tanımı `DLC.7z` ile `result*`'ı zaten dışlıyor (rapordaki "yedek için gürültü" iddiası yanlıştı). Öneri: `DLC.7z`'yi depo dışına taşıyın, `.swp`'yi silin, md dosyasını `Documentation/`'e alın ya da silin.

**[Düşük] Küçük biçim sorunu** — `system/sound.nix:44-46` yorum bloğu çevresindeki attrset'ten 2 boşluk az girintili. (Önceki sürümdeki `console.keyMap` ve `virt.nix` maddeleri çıkarıldı: konsol varsayılanı zaten `us`, xkb ile aynı; `virt.nix:1` amacını, Cowork VM'i için qemu+virtiofsd, açıkça yazıyor ve libvirt'e ihtiyaç yok.)

**[Öneri] Ölçüm eskime eşiği** — `CLAUDE.md` "yeni ölçüm olmadan geri alma" kuralı ve "ölçüm eskidiyse yeniden ölç" eki zaten var; somut bir yaş eşiği (ör. çekirdek/sürücü güncellemesinden sonra güç ölçümleri eskimiş sayılır) kuralı uygulanabilir yapar.

## Yorumlarla/belgelerle çelişen veya desteklenmeyen iddialar

- `system/nix.nix:11` "trusted: flake nixConfig önbellekleri için şart" — `accept-flake-config = false`, `flake.nix`'te `nixConfig` yok, önbellekler NixOS modüllerinden geliyor; gerekçe bu yapılandırmada karşılıksız.
- `system/init/limine.nix:15` "systemd-boot ESP'de yedek olarak kalır (F12 → Linux Boot Manager)" — NVRAM girdisi var (doğrulandı); ama `enable = false` nedeniyle güncellenmiyor, "yedek" sözcüğü işlevsellik ima ediyor ve doğrulanmadı.
- `system/sound.nix:91` "Gerçek hoparlör sink'i 1000'de" — Speaker profili etkin değilken ölçülemedi.
- `system/nix.nix:23` "auto-optimise-store her derlemeyi senkron yavaşlatır" — makul, depoda ölçülmemiş.
- `scripts/verify-context.sh:95` `cosmic-comp` "zemin" bilgisi — kullanılmayan bileşen.
- `statix.toml` "bu ikisi kapalıyken 0 bulgu" — doğrulandı.
- `restic-backups-gdrive.timer` aktif — ama servis hiç çalışmıyor (koşul atlaması); "yedek var" izlenimi yanıltıcı.

## Sadeleştirme / silinebilecekler

- `scripts/verify-context.sh:95` cosmic-comp satırı.
- `system/nix.nix:12` `@wheel` (deneyle doğrulanarak).
- `DLC.7z`, `power-audit.tar.gz`, `Claude/`, `.swp`, eski `result` bağlantısı.
- NVRAM'deki yinelenen "Linux Boot Manager" ve eski Ubuntu girdileri (kullanıcı kararı; sudo gerektirir).
- (Çıkarıldı: `experimental-features` satırı gereksiz değil, `definitionsWithLocations` ile tek tanımın `system/nix.nix` olduğu ölçüldü; `allowed-rates` içindeki 88,2/176,4/352,8 kHz, 44,1 kHz ailesinin USB DAC için dönüşümsüz çalınması içindir ve `sound.nix:34-36` yorumu bunu kapsıyor.)

## Öncelikli yapılacaklar

1. **Makine dışı kopya:** `aero-eg61h`'yi push edin ve girdiyi `github:siksar/aero-eg61h` yapın; ana depoyu push edin; yedek ertelendiyse sessizce atlayan timer'ı kapatın ya da rclone'u yapılandırın. (`flake.nix:56-60`, `home/apps/backup.nix`)
2. **Rollback:** `ngc` alias'ına `--keep 3 --keep-since 4d` ekleyin; README'ye geri alma bölümü yazın; `limine.nix:15` yorumunu düzeltin.
3. **Güven sınırı:** `@wheel`'i `trusted-users`'tan çıkarmayı deneyin ya da gerçek gerekçeyi yazın; `ryoku.nix:147` yanına önbellek notunu ekleyin.
4. **Kapı temizliği:** `cosmic-comp` satırını silin; isteğe bağlı untracked `.nix` uyarısı.

## Doğrulama notu

Doğrulayıcı tarihi: 2026-10-20. Önceki doğrulama notunun yerine yazıldı; o not da sınandı. Yalnız okuma: dosya okuma, `git status/log/show/branch -r`, `git fetch --dry-run` (ref güncellemez), `nix eval` (derleme yok), `nix config show`, `nix path-info`, `nix why-depends`, `nh clean all --help`, `pactl`, `systemctl`/`journalctl`, `/sys/firmware/efi/efivars` okuma, `df`. Git yazma, rebuild, switch, sudo yok. `/boot` okunamadı (izin).

**Doğrulanan:** `system/nix.nix` satır referansları ve değerleri; `lib/kor/schema.json:420-427` varsayılanları; GC ve optimise timer'ları aktif ve 19 Eki'de çalışmış; 19 nesil, hepsi 17-19 Eki; statix/deadnix temiz; README'de Limine/rollback yok; `ngc` alias'ı ve nh `--keep` varsayılanı 1; `cosmic-comp` satırı eskimiş (`dd11422`); `667fa0f` 13 dosya/+16.439, yama 14.688 satır, `kernel.afdo` 2.076.040 bayt; `474a56e`, `ebff2db` var; closure 39,9 GB; `trusted-users` etkin değeri `root root @wheel`, kaynakta tek `root`.

**Çürütülen veya düzeltilen:**
- **Ses DSP (Orta → Düşük):** Speaker sink'in yokluğu UCM'in birbirini dışlayan iki profilinden geliyor; etkin profil Headphones. Önceki notun "doğrulandı" demesi yanlış yorumdu.
- **limine.nix yorumu (Orta → Düşük):** "config çelişiyor" yanlış; NVRAM'de `Linux Boot Manager` girdisi var (BootOrder'da 3.). Kalan sorun: güncellenmeyen, büyük olasılıkla işlevsiz yedek.
- **ryotunes (Orta → Düşük):** "depoda hiçbir yerde yok / muhtemelen nixConfig" yanlış; `system/desktop/ryoku.nix:147` ile içe aktarılan upstream modülden geliyor (`definitionsWithLocations`).
- **Commit büyüklüğü (Yüksek → Düşük):** `667fa0f` tek konulu; satırların çoğu dış yama. Kernel yamalarını ayrı commit'lere bölme önerisi kaldırıldı.
- **aero-eg61h (önceki not Orta'ya indirmişti → Yüksek, birleşik bulgunun parçası):** "rev sabitli, risk yalnız yol" düzeltmesi eksikti; kilitli rev uzak depoda yok, yani sabitleme makine dışında hiçbir şey kurtarmıyor.
- **Derleme maliyeti (Orta → Düşük):** belge eksikliği; "69 GB store" doğrulanamadı, metinden çıkarıldı.
- **Artefaktların yedek gürültüsü:** yanlış; `backup.nix` `DLC.7z` ve `result*`'ı dışlıyor.
- **Biçim maddeleri:** `console.keyMap` ve `virt.nix` maddeleri asılsız, çıkarıldı.
- **Sadeleştirme:** `experimental-features` ve `allowed-rates` maddeleri çürütüldü.
- **Önceki notun eklediği "nh mutlak yolu [Orta]":** tek makinelik bir depoda `programs.nh.flake` mutlak yolu normaldir; asıl sorun yukarıdaki yedek/push bulgusu. Ayrı bulgu olarak kaldırıldı.
- **Önceki notun eklediği "`warn-dirty = false` tek sinyali susturuyor":** bu uyarı yalnız ağacın kirli olduğunu söyler, izlenmeyen dosyayı göstermez; bu depoda ağaç sürekli kirli olduğu için sinyal değeri yok. Kaldırıldı.

**Eklenen (rapor ve önceki not kaçırmış):**
- **[Yüksek] Restic yedeği hiç çalışmıyor:** timer aktif, servis 13-20 Eki her gün `ConditionPathExists=…/rclone/rclone.conf` nedeniyle "skipped"; uyarı yok.
- **[Yüksek'in parçası] Kilitli `aero-eg61h` rev'i ve ana depo push edilmemiş;** `origin/zixar` lock'u da yerel commit'e işaret ediyor.
- **[Orta'nın parçası] `trusted-users` gerekçesi geçersiz:** `accept-flake-config = false`, `nixConfig` yok.
- **[Düşük] NVRAM'de 20 önyükleme girdisi, 8'i yinelenen systemd-boot, biri eski Ubuntu;** `result` bağlantısı 18 Eki sistemini GC kökü olarak tutuyor.

**Puan:** 6 → **5,5/10**. Kod düzeyindeki bulguların çoğu indirildi; ama sürdürülebilirlik sorusu için belirleyici olan felaket kurtarma, raporun gördüğünden daha zayıf çıktı (çalışmayan yedek + push edilmemiş kilitli girdi).
