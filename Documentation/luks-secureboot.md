# LUKS2 disk şifrelemesi ve Secure Boot geçiş planı

Durum: PLAN. Bu belgeyi yazarken hiçbir disk işlemi yapılmadı; aşağıdaki komutlar
kullanıcı tarafından, canlı USB'den ve yedek doğrulandıktan sonra çalıştırılır.
Tarih: 2026-10-21. Bağlayıcı olan tek şey "önce yedek, sonra tek adım, her adımda
geri dönüş" sırasıdır; sayılar o günkü ölçümdür, geçişten önce yeniden ölçülmeli.

## 1. Neden

- Kök ve swap şifresiz (`degerlendirme/06-ag-guvenlik.md`, Yüksek): `gdrive.pass`,
  `opencode.env`, pano geçmişi, SSH/restic sırları diskte düz duruyor. Dizüstü
  çalınırsa ya da SSD servise giderse hepsi okunur.
- Secure Boot tek başına anlamsız (şifresiz diskte saldırgan diski doğrudan
  değiştirir); LUKS'tan sonra "kötü hizmetçi" (evil maid) saldırısına karşı
  anlam kazanır. Bu yüzden sıra: yedek, LUKS, (isteğe bağlı) TPM2, Secure Boot.
- `boot.shell_on_fail` bu planın ön koşuluydu ve kaldırıldı (bölüm 9).

## 2. Mevcut durum (salt okunur sorgular, 2026-10-21)

```
nvme0n1      953,9G  GPT
├─nvme0n1p1     1G   EFI System  vfat  UUID 03E5-633F                              /boot
├─nvme0n1p2 919,3G   Linux fs    ext4  UUID 2edd0280-7b12-4407-b674-0348a002577a   /  (x-initrd.mount,noatime,lazytime,commit=60)
└─nvme0n1p3  33,5G   Linux swap        UUID 95fb5f04-9d9c-4e0c-9e5a-c3be0b7ca458   swap (öncelik -1, kullanım 0 B)
zram0 15,2G swap (öncelik 5, asıl swap bu)
PARTUUID: p1 9a06e164-…  p2 32c6d3f6-…  p3 268386c9-a5c4-46c6-aa83-7e7bd84fafb3
```

- Kök: 639 GB dolu, 220 GB boş, `/home` ~564 GB. LVM yok, ayrı `/home` yok.
- `/boot` = ESP ve içinde çekirdek+initrd var (Limine `/boot`tan yükler). ESP
  şifrelenmez; bu yüzden initrd'nin bütünlüğü Limine sağlama toplamlarına
  (bölüm 7) bağlıdır.
- Önyükleyici Limine (`system/init/limine.nix`), `canTouchEfiVariables = true`,
  systemd-boot dosyaları ESP'de yedek olarak duruyor.
- initrd: scripted stage 1 (`boot.initrd.systemd.enable` AÇIK DEĞİL).
  `boot.initrd.kernelModules = [ "amdgpu" ]` (`power.nix`), ACPI override'ları
  `boot.initrd.prepend` ile (`acpi.nix`, `mux.nix`).
- Hibernate kapalı (`nohibernate`; amdgpu TTM freeze bozuyor, `power.nix`).
  Dolayısıyla swap için "uyku görüntüsü" gereksinimi YOK.
- Firmware: `/dev/tpm0` ve `/dev/tpmrm0` var (AMD fTPM, TPM 2.0). EFI
  `SecureBoot=0`, `SetupMode=0` (User Mode, fabrika anahtarları yüklü).
- Çekirdek: kendi 7.3 + CachyOS + LLVM çekirdeği. `/proc/config.gz`'de
  `CONFIG_LOCK_DOWN_IN_EFI_SECURE_BOOT` ve `MODULE_SIG` satırı YOK; yani Secure
  Boot açılınca çekirdek otomatik lockdown'a girmez. (Girseydi imzasız
  nvidia/ryzen-smu/openrgb modülleri ve initrd ACPI override'ı bloklanırdı.)
  Çekirdek yapılandırması bu plan için DEĞİŞTİRİLMEZ (uzun yerel derleme).

## 3. Seçenekler: yerinde dönüşüm mi, yeniden kurulum mu

| | A) Yerinde `cryptsetup reencrypt` | B) Yedekten yeniden kurulum |
|---|---|---|
| Veri riski | Orta: elektrik kesilirse çözümleme günlüğüyle sürdürülür ama yedek şart | En düşük (eski disk yedek olarak kalır) |
| Ek donanım | Yedek için harici disk (≥ 700 GB) | Aynı + temiz bölümleme |
| Süre | NVMe'de kabaca 1-3 saat (919 GB), AC güçte | Kopyalama 1-2 saat + kurulum + ayarlar |
| Yan etki | Bölüm ve fs UUID'si aynı kalır; `fileSystems."/"` değişmez | Yeni UUID'ler; `hardware-configuration.nix` yeniden üretilir |
| Geri dönüş | Başlamadan önce yedek; başladıktan sonra tek yön | Eski diske dön |

Öneri: A, ama yalnızca DOĞRULANMIŞ bir tam yedekten sonra. Gerekçe: sistem
bildirimle tek bir deklaratif akışta (flake + git) yeniden kurulabilir, `/home`
dışında "çalışan durum" azdır; ek disk zaten yedek için gerekli, B'nin ek
getirisi küçük. NOT: değerlendirme raporu restic yedeğinin hiç çalışmadığını
söylüyor (`gdrive-backup`, kendi OAuth client_id bekliyor). Bu yüzden yedek
için restic'e GÜVENME; harici diske `rsync -aHAX --numeric-ids` ya da
`btrfs/ext4 dd` imajı al ve ayrıca bir dosyayı geri yükleyip dene.

Yedeğe girmesi gerekenler: `/home` (tamamı), `/var/lib` (iwd, bluetooth, sbctl
sonradan), `/etc/ssh`, `secrets/` kaynağı (age/sops anahtarı), `~/.config`.
`/nix/store` yedeklenmez (yeniden üretilir).

## 4. Yerinde LUKS2 dönüşümü (seçenek A) adım adım

Hepsi canlı USB'den (NixOS minimal ISO), kök BAĞLI DEĞİLKEN. Prize bağlı, pil
dolu. Komutlarda cihaz adını `lsblk` ile tekrar doğrula.

```bash
# 0. Yedek doğrulandı mı? Hayırsa DUR.
lsblk -f
e2fsck -f /dev/nvme0n1p2

# 1. Dosya sistemini LUKS başlığı için 32 MiB küçült (bölüm boyutu aynı kalır).
#    Önce mevcut boyutu blok olarak oku, sonra 64 MiB'lik pay bırak.
dumpe2fs -h /dev/nvme0n1p2 | grep -E 'Block (count|size)'
resize2fs /dev/nvme0n1p2 <blok_sayısı - 64MiB/blok_boyutu>

# 2. Yerinde şifrele (LUKS2, argon2id; başlık için 32 MiB ayrılır).
cryptsetup reencrypt --encrypt --type luks2 \
  --cipher aes-xts-plain64 --key-size 512 --hash sha256 \
  --pbkdf argon2id --reduce-device-size 32M \
  /dev/nvme0n1p2
# Kesilirse: aynı komutu "--resume-only" ile yeniden çalıştır.

# 3. Aç, dosya sistemini boş alana geri büyüt, denetle.
cryptsetup open /dev/nvme0n1p2 cryptroot
resize2fs /dev/mapper/cryptroot
e2fsck -f /dev/mapper/cryptroot

# 4. LUKS başlığı yedeği (güvenli yere, şifreli ortama):
cryptsetup luksHeaderBackup /dev/nvme0n1p2 --header-backup-file luks-header.img
cryptsetup luksUUID /dev/nvme0n1p2   # config'e yazılacak YENİ UUID
```

Notlar:
- Dosya sistemi UUID'si (`2edd0280-…`) değişmez; kilit açıldıktan sonra
  `/dev/disk/by-uuid/2edd…` yine kökü gösterir. Yani `fileSystems."/"` ve
  `hardware-configuration.nix` DEĞİŞMEZ. Değişen: bölümün (LUKS) yeni UUID'si.
- `--reduce-device-size` ile fs küçültmeyi unutursan komut ya hata verir ya da
  son blokları keser. Mutlaka 1. adım.
- Kilit açma performansı: argon2id belleği 1 GiB civarı; 30 GB RAM'de sorun yok.
- TRIM: `allowDiscards = true` NVMe aşınma/performans için iyi; ödünleşim:
  boş blok desenini sızdırır. Dizüstü tehdit modelinde kabul edilebilir.

### 4.1 Geçişten ÖNCE hazırlanacak NixOS değişikliği (canlı sistemde)

Disk dönüştürülmeden önce yeni initrd ve LUKS girdisi sistem üzerinde
derlenip `nh os build` ile doğrulanır, ama `switch`/`boot` DÖNÜŞÜMDEN SONRA,
canlı USB'den `nixos-enter` içinde `nixos-rebuild boot` ile yapılır. Sıra
önemli: LUKS'lu disk, LUKS'suz initrd ile açılmaz; eski nesiller de açılamaz.

Önerilen modül (yeni dosya `system/init/luks.nix`; `git add` unutma):

```nix
{ lib, ... }:
{
  # systemd initrd: TPM2 kilit açma ve crypttab seçenekleri için şart;
  # scripted stage 1'de TPM2/FIDO2 desteklenmiyor (nixpkgs luksroot.nix assertion'ları).
  boot.initrd.systemd.enable = true;

  boot.initrd.luks.devices."cryptroot" = {
    device = "/dev/disk/by-uuid/<LUKS-UUID>";   # luksUUID çıktısı
    allowDiscards = true;
    bypassWorkqueues = true;                    # NVMe'de gecikmeyi düşürür
    crypttabExtraOpts = [ "tpm2-device=auto" ]; # bölüm 6'dan sonra
  };

  # AMD fTPM: initrd'de TPM sürücüleri.
  boot.initrd.availableKernelModules = [ "tpm_crb" "tpm_tis" ];
  security.tpm2.enable = true;
}
```

Systemd initrd'e geçişte kontrol listesi (davranış değişikliği, ayrı ölç):
1. `boot.initrd.prepend` ACPI override'ları (`acpi.nix`, `mux.nix`) systemd
   initrd'de de çalışır (cpio başa eklenir); açılışta `dmesg | grep -i acpi`
   ile override'ın yüklendiğini DOĞRULA (WMBD 0x4B işlevi, AERO MUX).
2. `boot.initrd.verbose = false` ve `rd.systemd.show_status=false` parametreleri
   kalır; parola istemi yine de görünür olmalı (amdgpu initrd'de olduğundan
   istem 2560x1600'de çıkar). Gerekirse `boot.initrd.systemd.emergencyAccess`
   KAPALI kalsın (bölüm 9).
3. `boot.initrd.postDeviceCommands`/`preLVM` kancası bu repoda kullanılmıyor
   (grep ile doğrulandı).
4. Açılış süresi: `systemd-analyze` ile önce/sonra ölç; parola yazma süresi
   hariç farkı kaydet (ölçmeden yorum yazma).

Açılış kırılırsa: Limine menüsünde bir önceki nesil, olmazsa canlı USB +
`cryptsetup open` + `nixos-enter` (bölüm 8).

## 5. Swap

Hibernate kapalı olduğu için swap'a uyku görüntüsü yazılmıyor ve disk swap'ı
fiilen kullanılmıyor (zram öncelik 5, disk -1, kullanım 0 B). İki yol:

1. ÖNERİLEN: rastgele anahtarlı şifreli swap. Her açılışta yeni anahtar,
   hibernate imkansız (zaten kapalı), parola gerekmez.
   ```nix
   # hardware-configuration.nix üretilmiş dosya: modülde mkForce ile eze.
   swapDevices = lib.mkForce [{
     device = "/dev/disk/by-partuuid/268386c9-a5c4-46c6-aa83-7e7bd84fafb3";
     randomEncryption.enable = true;   # cipher aes-xts-plain64
   }];
   ```
   Etiket/UUID her açılışta silinir, bu yüzden PARTUUID kullanılır (nixpkgs
   `randomEncryption` açıklaması). Eski `mkswap` imzası ilk açılışta yok olur;
   sorun değil. Dönüşüm sonrası bölüm içeriği zaten şifreli swap'a çevrilir.
2. Hiç disk swap'ı yok: zram yeterli (15 GB, 30 GB RAM). Bölüm yeniden
   kullanılabilir ya da kök bölümüne katılabilir; ama bölüm değişikliği
   riski ekler, gerek yok.

Hibernate geri açılacaksa (şu an HAYIR): swap'ı LUKS2 içine al (kök ile aynı
anahtar dosyası ya da ayrı parola), `boot.resumeDevice = "/dev/mapper/cryptswap"`,
`nohibernate` kaldırılır ve amdgpu TTM freeze sorunu önce çözülmüş olmalı
(`power.nix` yorumu). 33,5 GB / 30 GB RAM ile tam görüntü sığar ama bu ayrı iş.

Ara adım (LUKS'tan bağımsız, hemen yapılabilir): yalnızca yukarıdaki
`randomEncryption`. Açık swap bölümünde sır kalıntısı kalmaz.

## 6. TPM2 ile otomatik kilit açma (isteğe bağlı)

Önce parola ile açılışı doğrula; TPM yalnız KOLAYLIK içindir, parola/yedek
anahtar slotu SİLİNMEZ.

```bash
# Kurtarma anahtarı (kağıda yaz, çevrimdışı sakla)
sudo systemd-cryptenroll --recovery-key /dev/nvme0n1p2

# TPM2: yalnız PCR 7 (Secure Boot durumu) + PIN (öneri)
sudo systemd-cryptenroll --tpm2-device=auto --tpm2-pcrs=7 --tpm2-with-pin=yes /dev/nvme0n1p2
```

Kritik uyarılar:
- PCR 7 yalnız Secure Boot AÇIKKEN anlamlı bir şey bağlar. Secure Boot kapalıyken
  herhangi biri aynı değeri üretebilir; bu yüzden TPM kaydı Secure Boot'tan
  SONRA yapılmalı (bölüm 7) ve anahtarlar değişirse yeniden kaydedilmeli.
- PCR 0/2/4: firmware güncellemesi ve her Limine/çekirdek güncellemesi bunları
  değiştirir; kilit açma bozulur. Kullanma. (Limine, çekirdek/initrd'yi TPM'e
  ölçmüyor varsayılır; doğrulanmadı. Güvence Limine sağlama toplamlarından gelir,
  TPM'den değil.)
- PIN'siz TPM, çalınan cihazın açılmasını engellemez (cihaz kendi başına açar);
  PIN'siz yalnızca "disk çıkarılırsa okunamaz" koruması verir. Tehdit modeline
  göre `--tpm2-with-pin=yes` önerilir.
- Firmware (BIOS) güncellemesinden önce TPM slotunu `--wipe-slot=tpm2` ile sil,
  sonra yeniden kaydet; parola/kurtarma anahtarı kurtarıcıdır.

## 7. Limine + Secure Boot

nixpkgs'te DOĞRULANAN seçenekler (`nixos/modules/system/boot/loader/limine`,
`limine.nix` ve `limine-install.py`):

| Seçenek | Anlam |
|---|---|
| `boot.loader.limine.secureBoot.enable` | Limine EFI ikilisini `sbctl sign` ile imzalar |
| `…secureBoot.autoGenerateKeys` | Anahtar yoksa `sbctl create-keys` (kurulum sırasında) |
| `…secureBoot.autoEnrollKeys.enable` | Üretilen anahtarları kaydeder (`sbctl enroll-keys`) |
| `…secureBoot.autoEnrollKeys.extraArgs` | Varsayılan `[ "--microsoft" "--firmware-builtin" ]` |
| `…secureBoot.sbctl` | sbctl paketi |
| `…enrollConfig` | Limine yapılandırmasının hash'ini ikiliye gömer; Secure Boot için ZORUNLU (assertion) |
| `…validateChecksums` | Çekirdek/initrd sağlama toplamı doğrular (varsayılan true; assertion) |
| `…panicOnChecksumMismatch` | Uyuşmazlıkta durur; Secure Boot için ZORUNLU (assertion), `enrollConfig` varsayılanını belirler |
| `…enableEditor` | Menüden düzenleme; varsayılan false KALMALI |

Not: lanzaboote systemd-boot içindir; Limine'e uymaz. Limine'in güvenlik
modeli: imzalı EFI ikilisi + içine gömülü config hash'i + config'teki
çekirdek/initrd BLAKE2 sağlama toplamları. Yani ESP'deki initrd şifresiz olsa da
değiştirilirse Limine açılışı durdurur. ESP'ye yazan herkes (root) yine de
`nixos-rebuild` ile yeni config ve hash üretebilir; kapsam yalnızca çevrimdışı
saldırgandır.

Kurulum sırası:

1. Firmware'i Setup Mode'a al: BIOS'ta Secure Boot menüsünden "fabrika
   anahtarlarını sil / Custom mode" (AERO X16 BIOS'unda yeri değişir, ekran
   görüntüsüyle doğrula). Sonra `bootctl status` ya da
   `od -An -tu1 /sys/firmware/efi/efivars/SetupMode-8be4df61-…` son bayt `1`
   olmalı (şu an `0`).
2. Anahtarları üret ve kaydet (kök artık LUKS içinde olduğundan
   `/var/lib/sbctl` şifreli diskte durur):
   ```bash
   sudo sbctl create-keys
   sudo sbctl enroll-keys --microsoft --firmware-builtin
   ```
   `--microsoft` ve `--firmware-builtin` atlanmaz: NVIDIA dGPU/OpROM ve
   firmware sürücüleri Microsoft/OEM imzalıdır; atlanırsa ekran gelmeyebilir.
   Bu cihazın "Reset to factory keys" geri dönüşü BIOS'ta olduğundan emin ol.
3. Config (bu adım ayrı bir `nh os build` ile doğrulanır):
   ```nix
   boot.loader.limine = {
     secureBoot.enable = true;
     panicOnChecksumMismatch = true;   # enrollConfig'i de true yapar
     # validateChecksums zaten true
   };
   ```
   Build ve `sudo sbctl verify` ile Limine'in imzalı olduğunu gör. İmzasız
   kalan: ESP'deki eski systemd-boot dosyaları (yedek giriş). Secure Boot'ta
   açılmayacakları için ya `sbctl sign -s` ile imzala ya da yedek olarak
   canlı USB'ye güven (önerilen: ESP'den temizle).
4. BIOS'ta Secure Boot'u AÇ. Açılışı dene. `bootctl status` /
   `mokutil --sb-state` (veya `/sys/firmware/efi/efivars/SecureBoot-…` son
   bayt `1`).
5. Çekirdek lockdown'a girmediğini doğrula (`/sys/kernel/security/lockdown`
   ya da `dmesg | grep -i lockdown`). Girerse: nvidia/ryzen-smu/openrgb
   modülleri ve initrd ACPI override'ı çalışmaz; o durumda Secure Boot'u
   kapat ya da modülleri imzala (çekirdek config değişikliği = uzun derleme,
   bu plan dışı).
6. Ardından bölüm 6'daki TPM2 kaydı (PCR 7).

## 8. Riskler ve geri dönüş

| Risk | Etki | Önlem / geri dönüş |
|---|---|---|
| Elektrik kesilmesi `reencrypt` sırasında | Yarım şifreli bölüm | `cryptsetup reencrypt --resume-only`; olmazsa yedekten geri yükle |
| Yedek yok/bozuk | Veri kaybı | Dönüşümden ÖNCE geri yükleme denemesi; restic'e güvenme (hiç çalışmamış) |
| fs küçültme unutulur | Son blokların kesilmesi | Adım 4.1 sırası; `e2fsck` her aşamada |
| Parola unutulur | Veri kalıcı kaybolur | Kurtarma anahtarı çevrimdışı; başlık yedeği ayrı |
| Başlık bozulur | Kilit açılmaz | `luksHeaderBackup` dosyası şifreli saklanır |
| Systemd initrd'e geçişte ACPI override düşer | WMBD/MUX işlevleri kaybolur | `dmesg` ile doğrula; gerekirse eski nesil |
| Secure Boot açılınca açılmama | Siyah ekran | BIOS'ta kapat / fabrika anahtarlarına dön; canlı USB |
| Lockdown çıkarsa | nvidia/ryzen-smu/ACPI override çalışmaz | Bölüm 7 adım 5; çekirdek config'i bu plan için değişmez |
| BIOS güncellemesi sonrası TPM kaydı bozulur | Parola istenir | Parola/kurtarma anahtarı; slotu yeniden kaydet |
| Limine/ESP bozulur | Önyükleme yok | Canlı USB: `cryptsetup open`, `mount`, `nixos-enter`, `nixos-rebuild boot` |

Geri dönüş sırası (en kolaydan): (1) Limine'de eski nesil, (2) BIOS'ta Secure
Boot kapalı, (3) TPM slotunu sil ve parola ile aç, (4) canlı USB + `nixos-enter`,
(5) LUKS'u çözüp dosyaları dışarı al: `cryptsetup reencrypt --decrypt`
(çevrimdışı, yine uzun sürer) ya da yedekten sıfırdan kur.

## 9. `boot.shell_on_fail` kaldırıldı

`system/kernel/power.nix` komut satırından `boot.shell_on_fail` çıkarıldı.
Gerekçe: kök dosya sistemi bağlanamazsa (ya da initrd başarısız olursa) initrd
parolasız bir ROOT kabuğuna düşer. Disk şifresizken fark yoktu (diske zaten
erişilir), ama LUKS'tan sonra kilit açma adımı sonrasındaki herhangi bir
bağlama hatası, fiziksel erişimi olan birine şifresi çözülmüş cihazda root
kabuğu verir. `degerlendirme/06-ag-guvenlik.md` bu bulguyu "LUKS geçişinde
kaldırılmalı" diye işaretlemişti; geçişten bağımsız olarak da gereksiz
saldırı yüzeyi olduğu için şimdi kaldırıldı.

Etkisi: bir sonraki yeniden başlatmada geçerli (çekirdek komut satırı); derleme
tetiklemez. Hata ayıklama gerekirse çekirdek komut satırına Limine'den
geçici ekle (`enableEditor` kapalı; o durumda canlı USB). Systemd initrd'e
geçilince de `boot.initrd.systemd.emergencyAccess` kapalı (varsayılan) kalmalı.

## 10. Önerilen uygulama sırası

1. Harici diske tam yedek + geri yükleme denemesi.
2. `swapDevices` için `randomEncryption` (bağımsız, düşük risk).
3. `system/init/luks.nix` hazırla, `nh os build`; systemd initrd'in tek başına
   (LUKS'suz) açıldığını ölç: `boot.initrd.systemd.enable = true` ile ayrı
   `switch` + yeniden başlatma, ACPI override ve `systemd-analyze` kontrolü.
4. Canlı USB: bölüm 4 adımları, `nixos-enter` içinde `nixos-rebuild boot`.
5. Açılış doğrulaması, kurtarma anahtarı, başlık yedeği.
6. Secure Boot (bölüm 7), sonra TPM2 (bölüm 6).
