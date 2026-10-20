# Platform, ACPI ve sürücüler

## Kapsam (incelenen dosyalar)

- `system/arch/aerox16/acpi.nix` (SSDT9 initrd yaması, sha256 guard)
- `system/arch/aerox16/acpi/aeromux.asl`, `patch-ssdt9.py`, `ssdt9-pristine.dat` (sha256 doğrulandı: 03b2207e…cb01dd)
- `system/arch/aerox16/fn-bridge.pl`, `fn-keys.nix`
- `system/arch/aerox16/mux.py`, `mux.nix`
- `system/arch/aerox16/wmi.nix`
- `usr/aero-eg61h.nix`
- Flake girdisi `aero-eg61h` (`flake.nix:56-60`, `flake.lock` kilidi rev a047d3f), kilitli kaynak `/nix/store/rr25npdz…-source` ve yerel `/home/zixar/aero-eg61h` (git durumu, `app/run.sh`, `nix/aero-eg61h.nix`)
- `system/drivers/firmware.nix`, `gpu.nix`, `usb-dac.nix`, `input/openrgb.nix`
- `system/drivers/input/keyboard-rgb/` (`src/main.rs`, `package.nix`, `system.nix`)
- `scripts/fn-probe.pl`, `scripts/isik-probe.pl`
- Bağlam (salt okunur): `system/desktop/ryoku.nix` (optionalApps), `system/kernel/linux/nvidia-open-7.3-dmem-cgroup.patch`, `Documentation/aerox16/*.md`, `Documentation/gaming.md`

Canlı doğrulama (salt okunur): `systemctl show` ve `systemd-analyze blame/security` (aero-fn-bridge, aero-mux-detect), `getfacl -p /dev/hidraw4 /dev/uinput`, `getent group uinput`, `id -nG zixar`, kbd-rgb durum dizini `ls -la`, `journalctl -k -b` (cpio uyarısı, Table Upgrade, taint, suspend/USB olayları), `/proc/sys/kernel/tainted`, `lsmod`, `lspci -D`, render düğümü → sürücü eşlemesi, `vainfo`, `/sys/class/dmi/id/bios_version`, `nix eval` ile `environment.systemPackages` içindeki openrgb yolları, kurulu openrgb ikililerinde bayt araması, `nix hash path` ile kilitli kaynağın narHash'i. Hiçbir derleme, switch veya yazma yapılmadı.

## Genel yargı (2-4 paragraf, puan /10 ve gerekçesi)

Bu branş, dizüstüne özgü donanım kodunun ciddi bir kısmını düzgün yapmış. ACPI SSDT9 yaması yapı zamanında kendini koruyor: depodaki dökümün sha256'sı doğrulanıyor (`acpi.nix:8`, `acpi.nix:13`), `patch-ssdt9.py` boyut, imza, OemId, OemTableId ve OemRevision üzerinden hata veriyor (`patch-ssdt9.py:13-26`), yama sonrası `iasl -d` ile disassemble edilip doğru yol aranıyor (`acpi.nix:19-21`). Canlı sistemde zincir çalışıyor: journal `ACPI: Table Upgrade: override [SSDT-OptRf2-Opt2Tabl]` ve yeni tabloyu `00001001` OemRev ile gösteriyor; `aeromux` tablosu da yüklü. PRIME busId'leri (`gpu.nix:56-57`) `lspci -D` ile birebir eşleşiyor (0000:64:00.0 RTX 5060 Max-Q, 0000:65:00.0 860M). kbd-rgb HID LampArray protokolü, ioctl sabitleri ve struct düzenleri doğru görünüyor.

Ancak sha256 guard'ın koruduğu şey BIOS değil, depodaki dosyadır: BIOS güncellenince hiçbir şey yeniden döküm almaz, yapı yine geçer ve eski yamalı tablo yeni BIOS'un SSDT9'unun yerine sessizce yüklenir (aşağıda Orta bulgu). İkinci gerçek sorun canlıda ölçüldü: OpenRGB yaması derleniyor ama PATH'teki `openrgb` yamasız sürüm, çünkü Ryoku'nun `optionalApps` listesi ikinci bir `pkgs.openrgb` ekliyor ve buildEnv çakışmasında yamasız olan kazanıyor. Üçüncüsü yetki: `aero-fn-bridge` sürekli çalışan, sertleştirmesiz (`systemd-analyze security` 9.6 UNSAFE) bir root süreci; oysa hem `/dev/hidraw4` hem `/dev/uinput` zaten `user:zixar:rw-` ACL'ine sahip, fan döngüsü de polkit ile kullanıcıya açık. Root yalnız touchpad bind/unbind için gerekiyor.

Önceki sürümün "Yüksek" bulgusu (izlenmeyen `mux.rs` yüzünden GUI derlemesinin kırılacağı) çürütüldü: kilit rev a047d3f'i sabitliyor, kilitli kaynağın narHash'i o commit'in ağacıyla birebir aynı ve `pub mod mux;` satırının kendisi commit edilmemiş bir değişiklik. Kirli çalışma kopyası sistem derlemesine girmiyor; gerçek sorun tersine, iki ayrı GUI'nin iki farklı kod sürümünden çalışması.

Genel puan: **6,5 / 10**. ACPI yapı zinciri ve sürücü kodu iyi; eksi puan BIOS güncellemesine karşı çalışma zamanı korumasının olmaması, OpenRGB yamasının PATH'te gölgelenmesi, gereğinden geniş root yetkisi ve store dışı GUI başlatıcısından geliyor. Tek kullanıcılı, tek makineli bir depo olduğu için sabit `zixar`/`/home/zixar` yolları taşınabilirlik riski olarak düşük önemde.

## Güçlü yönler

- **SSDT9 yaması yapı zamanında iyi korunuyor.** Depo dökümünün sha256'sı (`acpi.nix:8`, `:13`), boyut/imza/OemId/OemTableId/OemRev kontrolü (`patch-ssdt9.py:13-26`), disassemble + grep doğrulaması (`acpi.nix:19-21`). Not: guard BIOS değişimini yakalamaz (bkz. Orta bulgu).
- **OemRevision +1 gerekçesi yorumda açık.** `patch-ssdt9.py:3-4`; canlı tablo `00001001` ile yüklenmiş.
- **PRIME busId'leri doğru** (`gpu.nix:56-57`); `lspci -D` ile eşleşiyor. `renderD128` amdgpu, `renderD129` nvidia; `vainfo` radeonsi ile açılıyor.
- **Ters mühendislik gerekçesi dürüst.** `aeromux.asl:1-4` ve `mux.py:3-11` EDPW'nin neden yalnız okunduğunu ve canlı geçişin neden yapılmadığını yazıyor; yazma yolu bilerek kapalı.
- **Fn köprüsü tasarımı.** Varsayılan modda yalnız tuş üretiyor, eylem `--act` ile seçiliyor (`fn-bridge.pl:9-16`); debounce tür bazlı (`fn-bridge.pl:193-198`); HID verisi yalnız sözlük anahtarı olarak kullanılıyor, `eval`/kabuk girdisine akmıyor. uinput yapısı ve ioctl sabitleri doğru.
- **kbd-rgb atomik durum yazımı** (`main.rs:232-246`, tmp + rename) ve çok yazarlı paylaşım açıkça ele alınmış.
- **udev kuralları incelikli.** `usb-dac.nix` `ATTRS{}`/`ATTR{}` farkını ve `0660 + users` kararını gerekçelendiriyor; `kbd-rgb/system.nix:27-33` uaccess sıralama tuzağını belgelemiş.
- **Polkit kuralı dar.** `mux.nix:48-58` yalnız iki birimi ve yalnız `start` fiilini izinli kılıyor; `aero-mux set` değerleri sözlükle sınırlı; root yolu CMOS'u geri okuyup doğruluyor ve oneshot birim olduğu için hata `systemctl start` dönüş koduna yansıyor.
- **Canlı durum tutarlı.** `aero-mux-detect` 87 ms'de bitti (`systemd-analyze blame`), sonuç `mod=hybrid panel=amdgpu cmos=128 edpw=0`; `aero-fn-bridge` `NRestarts=0`, bir günde 13,5 ms CPU.
- **Minimal firmware modülü.** `firmware.nix` yalnız `fwupd`.

## Bulgular (önem sırasına göre)

**[Orta] SSDT9 guard BIOS güncellemesini yakalamıyor; eski yamalı tablo yeni BIOS'un üzerine sessizce yazılabilir (yeni bulgu)**
- Dosya: `system/arch/aerox16/acpi.nix:7-13` (guard `./acpi/ssdt9-pristine.dat` depo dosyasını denetliyor), `acpi.nix:3` ("BIOS güncellenince yamayı yeniden doğrula" yalnız el talimatı), `acpi.nix:36`
- Sorun: `sha256sum -c` depodaki dökümü kendi sabitiyle karşılaştırıyor; BIOS güncellemesi bu dosyayı değiştirmez, yani yorumdaki "dump değiştiyse (BIOS güncellemesi sonrası) build DURSUN" (`acpi.nix:12`) gerçekleşmez. Çekirdeğin initrd override'ı imza + OemId + OemTableId eşleşip mevcut OemRev yeniden küçükse tabloyu değiştirir. Yeni BIOS SSDT9'u `OptRf2/Opt2Tabl/0x1000` ile içeriği değiştirerek getirirse, eski yamalı tablo (0x1001) onun yerine yüklenir; OemRev ≥ 0x1001 gelirse yama sessizce atlanır ve AE_NOT_FOUND geri döner. Depoda çalışma zamanı denetimi yok (canlı BIOS `FB0A`, 05/28/2026; `grep` ile başka kontrol bulunamadı).
- Neden önemli: GPU güç yolunu (`\_SB.PCI0.GPP9.PEGP.GPS`) taşıyan bir tabloyu eski sürümle değiştirmek, BIOS güncellemesinden sonra zor teşhis edilen dGPU/güç sorunlarına yol açabilir.
- Öneri: Açılışta `/sys/class/dmi/id/bios_version` değeri `FB0A` değilse uyarı basan (ve isteğe bağlı olarak override'ı bir sonraki yapıda devre dışı bırakmayı öneren) küçük bir oneshot; ya da beklenen BIOS sürümünü `acpi.nix`'te sabit olarak tutup aynı birimde karşılaştırmak. Yorumdaki "build DURSUN" ifadesini "depo dökümü değişirse durur" diye düzeltin.

**[Orta] OpenRGB yaması derleniyor ama PATH'teki `openrgb` yamasız (yeni bulgu, canlı ölçüldü)**
- Dosya: `system/drivers/input/openrgb.nix:13-26`, `system/desktop/ryoku.nix:161` (`optionalApps` içinde `"openrgb"`)
- Kanıt: `environment.systemPackages` iki openrgb yolu içeriyor: `37k92hgg…-openrgb-1.0` (türetmesinde yalnız upstream `postPatch` var) ve `3wspvncw…-openrgb-1.0` (AERO yaması var). `/run/current-system/sw/bin/openrgb` → `37k92hgg…` çözülüyor. Yamalı ikilide `AERO X16 Keyboard` dizisi bulunuyor, PATH'tekinde yok. Yamalı paketin udev kuralı (`/etc/udev/rules.d/60-openrgb.rules:1880`, 0414:8104) ve `mouse-rgb` servisi (`${openrgb-aero}` doğrudan) yamalı sürümü kullanıyor.
- Neden önemli: Kullanıcının menüden ya da kabuktan açtığı OpenRGB dahili klavyeyi görmez; yamanın tek amacı boşa gidiyor, üstelik her değişiklikte tam yerel OpenRGB derlemesi yapılıyor. (Klavyenin asıl sürücüsü kbd-rgb olduğundan aydınlatma çalışmaya devam ediyor; etki OpenRGB arayüzüyle sınırlı.)
- Öneri: Ryoku `optionalApps` listesinden `"openrgb"` çıkarın ya da `openrgb-aero`'yu `lib.hiPrio` ile ekleyin; `openrgb.nix`'in yamalı paketini bir overlay olarak `pkgs.openrgb`'ye bağlamak iki yolu da tekilleştirir.

**[Orta] fn-bridge gereksiz yere sertleştirmesiz root olarak sürekli çalışıyor (gerekçe düzeltildi)**
- Dosya: `system/arch/aerox16/fn-keys.nix:18-42`, `fn-bridge.pl:84-85,93,115-126,152,156`
- Sorun: Servis `fn-bridge --act --user zixar` ile root çalışıyor ve hiçbir systemd sertleştirmesi yok (`systemd-analyze security aero-fn-bridge`: 9.6 UNSAFE). Canlı ölçüm: `/dev/hidraw4` ve `/dev/uinput` ikisi de `user:zixar:rw-` ACL'ine sahip (uinput ACL'i `60-steam-input.rules` uaccess etiketinden geliyor). Önceki sürümün "zixar uinput'a erişemiyor, root veya yeni uaccess kuralı gerekir" iddiası yanlıştı. `act_fan`'ın başlattığı `aero-fan-cycle.service` aero-eg61h modülünün polkit kuralıyla zixar'a zaten şifresiz açık. Root'u gerçekten gerektiren tek eylem touchpad bind/unbind (`fn-bridge.pl:115-126`).
- Neden önemli: Saldırı yüzeyi fiziksel/kötü niyetli bir USB HID cihazıyla sınırlı ve HID verisi koda akmıyor; pratik risk düşük. Ama en az ayrıcalık ilkesine aykırı ve kolay düzeltilebilir.
- Öneri: Köprüyü `graphical-session.target`'a bağlı kullanıcı servisi yapın (uaccess ACL'i zaten oturum açıkken var); touchpad için `aero-touchpad-toggle.service` gibi polkit'li küçük bir root birimi ekleyin. Geçiş yapılmayacaksa en azından `ProtectSystem=strict`, `ProtectHome=read-only` (+ `ReadWritePaths` durum dizini), `NoNewPrivileges`, `PrivateNetwork`, `RestrictAddressFamilies=AF_UNIX` ekleyin.

**[Orta] fn-bridge hidraw okuma hatasında çıkmıyor, boş döngüye giriyor (yeni bulgu, gizli)**
- Dosya: `fn-bridge.pl:185-187` (`my $got = sysread($hid, $buf, 64) or next;`)
- Sorun: `sysread` hata (`undef`) veya EOF (`0`) döndürünce `next` ile hemen tekrar okunuyor. Dahili klavye USB'den yeniden numaralanırsa (xHCI sıfırlaması, resume sonrası kopma) eski hidraw tanıtıcısı her okumada anında `EIO` döndürür; süreç çıkmadığı için `Restart=on-failure` devreye girmez, yeni hidraw için udev'in `SYSTEMD_WANTS`'ı da zaten aktif birimi yeniden başlatmaz. Sonuç: bir çekirdek %100 dönerken Fn tuşları ölü kalır, yeniden başlatmaya kadar.
- Canlı durum: Bu açılışta 4 suspend/resume oldu, `USB disconnect` yok, servis bir günde 13,5 ms CPU harcadı; yani tetiklenmedi. Gizli bir hata.
- Öneri: `defined $got && $got > 0` değilse `die` (systemd yeniden başlatır ve düğümü yeniden arar).

**[Düşük] `aero-eg61h` çalışma kopyası kirli; iki GUI iki farklı kod sürümünden çalışıyor (önceki "Yüksek" bulgu çürütüldü ve bununla birleştirildi)**
- Dosya: `flake.nix:56-60`, `flake.lock` (`aero-eg61h`, rev a047d3f), `wmi.nix:22-23`, `usr/aero-eg61h.nix:5-10`, `/home/zixar/aero-eg61h/app/run.sh`
- Düzeltme: Kilit rev a047d3f'i sabitliyor ve `nix hash path` kilitli kaynak için `sha256-vwZQzaRm…` veriyor, `flake.lock`'taki narHash ile aynı: derlenen ağaç commit'in kendisi, kirli çalışma kopyası değil. Kilitli `lib.rs`'te `pub mod mux;` yok; o satır commit edilmemiş diff'in parçası. Kernel modülü ve `nix/` dizini değiştirilmemiş. Yani "bir sonraki temiz derleme kırılır" ve "EC'ye yazan sürücü kirli ağaçtan geliyor" iddiaları yanlıştı.
- Kalan gerçek sorun: Menüde iki giriş var. "AERO Control" (`dev.zixar.AeroControl.desktop`) Nix'in a047d3f'ten derlediği `aero-control-gtk`'yı çalıştırıyor; "AERO Kontrol" (`usr/aero-eg61h.nix`) ise `run.sh` üzerinden 10 Eki'de cargo ile commit edilmemiş kaynaktan derlenmiş `target/release/aero-control`'ü, 8 Eyl'den kalan elle kurulmuş `gui-env` kütüphaneleriyle `LD_LIBRARY_PATH` üzerinden çalıştırıyor. Graphics/MUX paneli gibi yeni özellikler yalnız ikincisinde var.
- Tuzak: `git commit -a` izlenmeyen `mux.rs`'i almaz; `lib.rs` commit edilip `nix flake update aero-eg61h` yapılırsa o zaman derleme kırılır.
- Öneri: `mux.rs` ve SVG'yi `git add` edin, değişiklikleri commit edip kilidi güncelleyin; `usr/aero-eg61h.nix` başlatıcısını kaldırıp tek GUI'yi Nix paketinden çalıştırın.

**[Düşük] Sabit `/home/zixar` yolları ve kullanıcı adı (önem düşürüldü: Orta → Düşük)**
- Dosya: `fn-keys.nix:23,37`, `kbd-rgb/system.nix:56`, `usr/aero-eg61h.nix:9`, `mux.nix:54`, `fn-bridge.pl:33`
- Düzeltme: Depo açıkça tek host ve tek kullanıcı için (`CLAUDE.md`); taşınabilirlik riski gerçek ama düşük. Önceki sürümün önerdiği `hardware.aero-eg61h.user` seçeneği zaten var (kilitli `nix/aero-eg61h.nix:123-127`, varsayılan `"zixar"`) ve aero-eg61h modülünün kendi polkit kuralı ile bildirim birimi onu kullanıyor.
- Öneri: `fn-keys.nix`, `mux.nix` ve `kbd-rgb/system.nix` `config.hardware.aero-eg61h.user` ve `config.users.users.<ad>.home` üzerinden türesin; yeni seçenek icat etmeye gerek yok.

**[Düşük] `aero-mux-detect` hata durumunda açılışı 15 sn bekletebilir (önem düşürüldü: Orta → Düşük)**
- Dosya: `mux.py:93-99`, `mux.nix:28-38`
- Ölçüm: Bu açılışta birim 87 ms sürdü. Döngü yalnız `amdgpu` ya da `nvidia` DRM kartı hiç görünmezse veya eDP bağlı görünmezse 15 sn'ye uzar. Gerçekçi tetikleyici: özel 7.3 çekirdeği + yamalı nvidia-open uyumsuzluğunda `nvidia` sürücüsünün yüklenmemesi; o durumda her açılış SDDM'den önce 15 sn bekler.
- Not: `mux.py:107` yalnız `owner == "amdgpu"` veya `raw is None` iken hybrid seçiyor; `owner` `None` ve CMOS okunabiliyorsa mod CMOS bitinden geliyor.
- Öneri: Panel `amdgpu` üzerinde bağlıysa `nvidia`'yı beklemeden çıkın (hibrit modda birincil kart zaten amdgpu); kalan bekleme için daha kısa üst sınır.

**[Düşük] openrgb yaması upstream dosya yoluna bağlı (önem düşürüldü: Orta → Düşük)**
- Dosya: `openrgb.nix:13-22`
- Düzeltme: Yamalı ikilide detector dizisi bulunduğu için yol bugün geçerli. Dizin yok olursa `cat >>` hata verir ve derleme durur (sessiz değil); yalnız dizin kalıp dosya taşınırsa yeni boş dosya oluşur ve yama sessizce etkisiz kalır.
- Öneri: `cat >>` öncesine `test -f …Detect.cpp` ekleyin.

**[Düşük] Belge izlenebilirliği: 0x4B**
- Dosya: `acpi.nix:2` ("WMBD 0x4B işlevsiz"), `wmi.nix:2`, `Documentation/gaming.md:713-720`
- Sorun: Çelişki değil; `acpi.nix:2` cümlesi 0x4B'nin işlevsizliğini PC00 hatasına bağlıyormuş gibi okunuyor, oysa kapanış sonucu EC'nin değeri geri yazdığını söylüyor. Tarih ve kaynak atfı eksik.
- Öneri: Yoruma kapanış tarihini ve `gaming.md` atfını ekleyin.

**[Düşük] fn-bridge kabuk dizgisiyle root komut çalıştırıyor**
- Dosya: `fn-bridge.pl:84-86`, `:109`, `:128`
- Doğrulama: `$USER` `fn-keys.nix:23`'te Nix'ten sabit, `$pct` sabit tablodan geliyor; dışarıdan denetlenen girdi yok.
- Öneri: `system` çağrılarını liste biçimine çevirin; kullanıcı servisine geçilirse `runuser` dalı tümden kalkar.

**[Düşük] Root çağrısı kbd-rgb durum dizinini root sahipliğinde oluşturabilir**
- Dosya: `keyboard-rgb/src/main.rs:232-246` (`create_dir_all`, hatalar yutuluyor), `fn-keys.nix:37`, `kbd-rgb/system.nix:56` (resume hook da root)
- Doğrulama: Canlıda dizin ve dosya `zixar:users`. Var olan dizinde root'un yazdığı dosya `rename` ile kullanıcıya da değiştirilebilir kalıyor; sorun yalnız dizin hiç yokken (yeni kurulum) ilk yazar root olursa çıkar.
- Öneri: `systemd.tmpfiles` ile dizini kullanıcıya ait oluşturun; `save_state` hatasını stderr'e yazın.

**[Düşük] `mux.py` sayısal olmayan `acpi_call` çıktısında `TypeError`**
- Dosya: `mux.py:41-44`, `:110`, `:140`
- Sorun: `0x` ile başlamayan, hata olmayan çıktıda dizgi dönüyor; `raw & 1` `TypeError` verir ve `main()` yalnız `RuntimeError`/`OSError` yakalıyor. Normal koşulda tetiklenmiyor (canlı `cmos=128`).
- Öneri: `cmos_raw()` tamsayı değilse `RuntimeError` fırlatsın.

**[Düşük] `keyboard-rgb` belge yolu yanlış**
- Dosya: `keyboard-rgb/src/main.rs:8` (`docs/aerox16-keyboard-rgb.md`); gerçek dosya `Documentation/aerox16/keyboard-rgb.md`.

**[Düşük] `acpi_call` ve `aero_eg61h` çekirdeği tainted yapıyor**
- Kanıt: `/proc/sys/kernel/tainted` = 4096 (yalnız OOT modül biti). Modüller aero-eg61h modülünden geliyor (kilitli `nix/aero-eg61h.nix:154-155`, `wmi.nix:6` import). Bilgilendirme amaçlı.

## Öneri (iyileştirme)

- **Kernel cpio dosya adı uyarısı (önem düşürüldü: Düşük → Öneri):** `File kernel/firmware/acpi/ssdt9-pc00fix.aml exceeding MAX_CPIO_FILE_NAME [18]` uyarısı kozmetik: ad 17 karakter, sınır NUL dahil 18; aynı saniyede tablo tam adıyla bulunuyor ve override uygulanıyor. Uyarıyı susturmak için daha kısa bir ad (ör. `ssdt9fix.aml`) yeter. `acpi.nix:24`'teki "dosya adı kernel için önemsiz" yorumu bu anlamda doğru.
- **`LIBVA_DRIVER_NAME`/`VDPAU_DRIVER` (önem düşürüldü: Düşük → Öneri):** `renderD128` amdgpu olduğu için libva radeonsi'yi zaten kendisi seçerdi; değişkenler gereksiz ama zararsız. VDPAU'yu iGPU'ya sabitlemek hibrit dizüstü için makul. Bir satırlık gerekçe yorumu yeter.
- **`asus_wmi` boşuna yüklü:** `lsmod`'da `asus_wmi` var ve journal `ASUS Management GUID not found` diyor. Depoda yükleyen bir satır bulunamadı; kaynağı belirlenip kara listeye alınabilir.
- **SSDT9 dökümünün yeniden alınma yönergesi** `acpi.nix:3` yorumuna eklenebilir (yukarıdaki Orta bulguyla birlikte).
- **Tekrarlanan cpio paketleme kodu:** `acpi.nix:23-30` ve `mux.nix:14-19` aynı `bsdtar --format=newc` deseni; tek bir `lib/` yardımcısına indirgenebilir.
- **Eski GNOME bayrağı ve COSMIC'e bağlı `--act` kodu:** `fn-bridge.pl:37` (beşinci alan okunmuyor) ve `fn-bridge.pl:12-16` (COSMIC artık kullanılmıyor; Hyprland/Ryoku oturumlarında bu tuşlara bağlama yapılırsa `--act` kaldırılabilir).
- **`wmi.nix` çalışma kopyasında `0600`:** Nix ve git için etkisiz; tutarlılık için `644`.
- **HID tarama kodu tekrarı:** `fn-bridge.pl:139-150`, `scripts/fn-probe.pl:25-37`, `isik-probe.pl`; probe'lar geliştirme aracı.

## Yorumlarla/belgelerle çelişen veya desteklenmeyen iddialar

| İddia (kaynak) | Değerlendirme |
|---|---|
| "Guard: dump değiştiyse (BIOS güncellemesi sonrası) build DURSUN" (`acpi.nix:12`) | **Desteklenmiyor:** guard depo dosyasını denetliyor; BIOS güncellemesi o dosyayı değiştirmez, build durmaz. |
| "Köprü root koşar ama…" / "(root ister)" (`fn-keys.nix:36`, `fn-bridge.pl:18`, `:152`) | **Kısmen:** hidraw ve uinput zixar ACL'ine açık; root yalnız touchpad bind/unbind için gerekli. |
| "input git+file: değişiklik commit + `nix flake update` ister" (`wmi.nix:22`) | Doğru; kilitli kaynak commit ağacıyla birebir aynı (narHash ölçüldü). |
| "WMBD 0x4B işlevsiz" (`acpi.nix:2`) | Sonuç doğru (`gaming.md:713-720`), nedensellik ifadesi belirsiz; tarih atfı eksik. |
| "ACBT 80W → nvidia-powerd tavanı 50→75W+" (`wmi.nix:17-18`, `gpu.nix:45`) | Kısmen: `nvidia-smi` varsayılan 50 W, maksimum 85 W; 75W+ tavanı bu oturumda yük altında ölçülmedi. |
| "Dosya adı kernel için önemsiz" (`acpi.nix:24`) | Doğru: uyarı kozmetik, tablo tam adıyla bulunup yükleniyor. |
| "OemRev +1 olmadan DUPLICATE yüklenir" (`patch-ssdt9.py:3-4`) | Tutarlı; canlı tablo `00001001` ile override edilmiş. |
| "COSMIC bu üç tuşa eylem bağlamıyor … o gün SİL" (`fn-bridge.pl:12-16`) | Eskimiş: oturumlar artık Hyprland/UWSM ve Ryoku; koşul bu masaüstlerinde yeniden ölçülmeli. |
| "`/dev/hidraw9`" (`fn-bridge.pl:100`) | Numara kararlı değil; yorumdaki sabit numara yanıltıcı (köprü kendi kaynağını taramayla buluyor, kbd-rgb de öyle). |
| "Fn+Esc … ikinci basış ölçülmedi" (`fn-bridge.pl:42-46`) | Açıkça "doğrulanmadı" diye işaretli, dürüst. |
| "fn-bridge sınır kontrolü yok" (önceki eleştiri) | **Çürütüldü:** `fn-bridge.pl:189` `@b >= 4 && $b[0] == 4`. |

## Sadeleştirme / silinebilecekler

- **`usr/aero-eg61h.nix` başlatıcısı:** aynı uygulamanın Nix paketi (`gui.enable`) varken store dışı ikinci giriş gereksiz; `mux.rs` commit edilince silinebilir.
- **`wmi.nix` içindeki `services.udev.extraHwdb`** (`wmi.nix:27-30`): klavye kuralı; `fn-keys.nix`'e taşınabilir.
- **`mux.py` `acpi()` dönüş tipi:** tek tipe indirgeyin.
- **`fn-bridge.pl` beşinci alan** (`:37`) ve COSMIC'e bağlı yorumlar.
- **`usb-dac.nix` ile `openrgb.nix` hidraw uaccess deseni:** ortak yardımcıya indirgenebilir.
- **`scripts/fn-probe.pl`, `isik-probe.pl`:** geliştirme araçları; `Documentation/aerox16/` altına taşınabilir.

## Öncelikli yapılacaklar (en fazla 5 madde)

1. **SSDT9 override'ına BIOS sürüm denetimi ekleyin.** Açılışta `bios_version != FB0A` ise uyarı; `acpi.nix:12` yorumunu düzeltin.
2. **OpenRGB çakışmasını giderin.** Ryoku `optionalApps`'ten `"openrgb"` çıkarın veya yamalı paketi `hiPrio`/overlay ile tekilleştirin (`ryoku.nix:161`, `openrgb.nix`).
3. **fn-bridge'i kullanıcı servisine taşıyın ya da sertleştirin; `sysread` hatasında `die` edin.** (`fn-keys.nix:18-42`, `fn-bridge.pl:187`)
4. **`aero-eg61h`'yi tek GUI'ye indirin.** `mux.rs`'i izlemeye alın, commit + `nix flake update aero-eg61h`, ardından `usr/aero-eg61h.nix` başlatıcısını kaldırın.
5. **Kullanıcı adını `config.hardware.aero-eg61h.user`'dan türetin; küçük belge düzeltmeleri** (`main.rs:8`, `acpi.nix:2`, `fn-bridge.pl:12-16`).

## Yapılandırılmış özet

- Dosya: /home/zixar/nixos-zixar/degerlendirme/04-donanim.md
- Puan: 6.5 / 10
- Doğrulanmış canlı durum: SSDT9 override (OemRev 0x1001) uygulandı; PRIME busId'leri eşleşiyor; aero-mux hybrid, 87 ms; aero-fn-bridge NRestarts=0, sertleştirme 9.6 UNSAFE; `/dev/hidraw4` ve `/dev/uinput` zixar ACL'li; PATH'teki openrgb yamasız; aero-eg61h kilidi commit ağacıyla aynı.
- Bulgular: Orta 4 (2'si yeni), Düşük 10, Öneri 8. Çürütülen: izlenmeyen `mux.rs` yüzünden derleme kırılması (Yüksek), "uinput için root gerekir", "kullanıcı tarafı set sonucu doğrulanmıyor", "kirli ağaçtan EC sürücüsü".

## Doğrulama notu

Bu not, önceki (zayıf modelin yazdığı) doğrulama notunun yerine geçer; o notun iddiaları da yeniden sınandı.

**Doğrulanan (kod ve canlı okumayla):**
- fn-bridge root ve sertleştirmesiz (`fn-keys.nix:21-39`, `systemd-analyze security` 9.6).
- `aero-eg61h` çalışma kopyası kirli (6 değişik, 3 izlenmeyen kayıt); kilit a047d3f.
- Sabit `/home/zixar` yolları ve `zixar` adı (`fn-keys.nix:23,37`, `kbd-rgb/system.nix:56`, `usr/aero-eg61h.nix:9`, `mux.nix:54`, `fn-bridge.pl:33`).
- `mux.py:93-99` 15 sn döngüsü (ama canlıda 87 ms).
- cpio ad uyarısı ve aynı saniyede override; taint değeri 4096.
- `mux.py` `TypeError` yolu, `main.rs:8` yanlış belge yolu, `wmi.nix` 0600, kbd-rgb hata yutma.
- `fn-bridge.pl:189` sınır kontrolü var (önceki çürütme doğru).

**Çürütülen veya düzeltilen:**
- **"İzlenmeyen `mux.rs` GUI derlemesini kıracak" [Yüksek] çürütüldü.** Kilit rev'i sabitliyor; `nix hash path /nix/store/rr25npdz…-source` = `sha256-vwZQzaRm…` = `flake.lock` narHash; kilitli `lib.rs`'te `pub mod mux;` yok (o satır commit edilmemiş diff'te). Düşük'e indirilip "kirli girdi / iki GUI" bulgusuyla birleştirildi.
- **"narHash kirli ağacın anlık hâlini tutuyor" ve "EC'ye yazan kernel modülü kirli ağaçtan geliyor" yanlış.** `kernel/` ve `nix/` değişmemiş; derlenen ağaç commit'in kendisi.
- **"zixar uinput'a erişemiyor, root veya uaccess kuralı gerekir" yanlış.** `getfacl /dev/uinput` → `user:zixar:rw-` (`60-steam-input.rules` uaccess). Fan eylemi de polkit ile açık; root yalnız touchpad için gerekli.
- **"Kullanıcı tarafı `aero-mux set` sonucunu doğrulamıyor" çürütüldü ve silindi.** `aero-mux-set@` oneshot; `systemctl start` birimin bitişini bekler, root yolundaki CMOS doğrulaması başarısızsa sıfırdan farklı döner ve `mux.py:158-159` bunu yakalar.
- **"Yeni bir `hardware.aero-eg61h.user` seçeneği ekleyin" önerisi düzeltildi:** seçenek zaten var.
- **Güçlü yön "BIOS güncellenince build'in durması" yanlış:** guard depo dosyasını denetliyor, BIOS'u değil (yeni Orta bulguya dönüştü).
- Önem düzeltmeleri: sabit yollar Orta → Düşük (tek kullanıcılı depo); `aero-mux-detect` Orta → Düşük (canlı 87 ms); openrgb yol bağımlılığı Orta → Düşük (dizin yoksa derleme durur, sessiz değil); cpio uyarısı Düşük → Öneri (kozmetik, ad tam 17 karakter); LIBVA/VDPAU Düşük → Öneri (`renderD128` amdgpu, `vainfo` çalışıyor); `wmi.nix` 0600 Düşük → Öneri.

**Eklenen (kaçırılan):**
- SSDT9 guard'ı BIOS güncellemesini yakalamıyor; eski yamalı tablo yeni BIOS tablosunu sessizce değiştirebilir (Orta).
- PATH'teki `openrgb` yamasız; Ryoku `optionalApps` ikinci `pkgs.openrgb` ekliyor ve buildEnv çakışmasında o kazanıyor (Orta, `nix eval` ve ikili taramasıyla ölçüldü).
- `fn-bridge.pl:187` `sysread … or next` hidraw kaybolunca %100 CPU boş döngü, servis yeniden başlamıyor (Orta, gizli; bu açılışta tetiklenmedi).
- İki ayrı AERO GUI girişi: biri Nix paketinden (commit), biri `run.sh` ile store dışı cargo ikilisinden (commit edilmemiş kod, 8 Eyl `gui-env`).
- `asus_wmi` gereksiz yüklü (Öneri).

**Puan:** 6,5 / 10 korundu. Tek Yüksek bulgunun çürütülmesi puanı yükseltirdi; ama iki yeni ölçülmüş Orta bulgu (BIOS güncellemesine karşı korumasız override, gölgelenen OpenRGB yaması) ve gizli boş döngü hatası bunu dengeliyor.
