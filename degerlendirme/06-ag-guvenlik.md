# Ağ, gizlilik ve güvenlik

## Kapsam (incelenen dosyalar)

- `system/net/`: `core.nix`, `sqm.nix`, `censorship.nix`, `vpn.nix`, `geoclue.nix`, `localsend.nix`, `syncthing.nix`
- `system/security/`: `users.nix`, `askpass.nix`, `keyring.nix`, `onepassword.nix`
- `home/apps/opencode.nix` (ve `opencode-nim-catalog.js` ağ davranışı), `home.nix` (`.bash_profile`)
- `home/apps/backup.nix` (restic + rclone), `home/apps/syncthing.nix`
- Bağlam: `system/kernel/power.nix`, `system/kernel/linux.nix`, `system/kernel/sched.nix`, `system/arch/aerox16/mux.nix`, `usr/steam.nix`, `configuration.nix`, `hardware-configuration.nix`, `system/init/limine.nix`, `home/desktop/hyprland/claude-voice/voice.py`, `.gitignore`, `secrets/` (yalnızca varlık ve izin; değer kopyalanmadı)
- Canlı kontroller (salt okunur): `/proc/cmdline`, `/proc/sys` güvenlik sysctl'leri, `/sys/devices/system/cpu/vulnerabilities/*`, `ss -tulpn`, `systemd-analyze security`, `lsblk`, `swapon`, `resolvectl status`, EFI `SecureBoot` değişkeni, `systemctl --user show`/`show-environment` (yalnızca değişken var/yok sayımı), `/proc/<pid>/environ` (yalnızca var/yok sayımı), `ip -d link` (MAC'in yalnızca OUI kısmı), Syncthing ve CDP uçlarına salt-okunur GET (yalnızca HTTP kodu), dnscrypt-proxy journal düzeyi, `nix eval` (firewall, sudo, resolved, limine seçenekleri). `nft list ruleset` ve `/var/lib/iwd` root gerektirdiği için okunamadı.

## Genel yargı

Ağ ve sır yönetiminde bilinçli parçalar var: DNS için DoH zinciri (`censorship.nix`), nftables kuyruğunda `bypass` ve mark ile döngü koruması, API anahtarının Nix store'a hiç yazılmaması (`opencode.nix`), yedeğin istemci tarafında şifrelenmesi (`backup.nix`) ve polkit kurallarının unit adına göre dar tutulması (`sched.nix`, `mux.nix`).

Asıl boşluklar: (1) fiziksel gizlilik: kök ve disk swap'ı şifresiz; (2) yerel sınır ihlalleri: NVIDIA API anahtarı tüm grafik oturumun ortamına sızıyor, Syncthing GUI'si parolasız ve CSRF çerezini herkese veriyor, Chromium CDP portu kimliksiz. Son ikisi 127.0.0.1 üzerinde olduğu için yalnız bu kullanıcıya değil, aynı ağ ad alanını paylaşan her UID'ye açık. Ayrıca yedek hiç çalışmamış durumda (rclone kurulu değil), yani şu an dış yedek yok.

Genel puan: **5/10**. Önceki doğrulama notunun 6/10'a çıkarması iki yanlış çürütmeye dayanıyordu (Syncthing REST ve API anahtarı); ikisi de canlı ölçümle doğru çıktı.

## Güçlü yönler

- **Sır store/git disiplini:** `secrets/` `.gitignore:9`'da, flake onu görmüyor; anahtar `opencode.json` içinde yalnızca `{env:NVIDIA_API_KEY}` olarak geçiyor (`opencode.nix:15`). `/etc/nixos` → `~/nixos-zixar` sembolik bağı; `secrets/` dizini `700`, `opencode.env` `600`. Nix store'a sızma yok. (Ama ortam sızıntısı için bkz. bulgular.)
- **Yedek tasarımı:** `restic` istemci tarafında şifreliyor, parola dosyası Nix store dışında (`backup.nix:30`), `drive-use-trash=false` ve `pruneOpts` (`backup.nix:86-90`) doğru.
- **DNS:** `resolved` global DNS'i `127.0.0.2`'ye yönlendiriyor, `Domains = ~.` (`censorship.nix:114-117`); canlı `resolvectl status` global `DNS Domain: ~.` ve `Current DNS Server: 127.0.0.2` gösteriyor. `block_ipv6` açık. dnscrypt-proxy `systemd-analyze security` = `3.5 OK`.
- **Polkit:** `game-perf.service` ve `aero-mux-set@{dgpu,hybrid}` için kurallar yalnızca belirli unit ve verb'ler için `YES` veriyor.
- **sudo:** `wheelNeedsPassword = true` (eval); `askpass.nix` tty'siz bağlamlarda `sudo -A` ile grafik istem sağlıyor.
- **Çekirdek sysctl (canlı):** `kptr_restrict=1`, `dmesg_restrict=1`, `unprivileged_bpf_disabled=2`, `yama.ptrace_scope=1`, `protected_symlinks/hardlinks=1`, `tcp_syncookies=1`, `sysrq=16` (yalnızca sync).
- **Dinleyici yüzeyi:** SSH kapalı. Dış arayüzde dinleyen TCP yalnızca Syncthing `22000` ve resolved `5355` (5355 firewall'da kapalı). Steam ve LocalSend ölçüm anında çalışmıyordu; portları firewall'da açık ama dinleyicisi yok.
- **Zapret kuralı:** `queue flags bypass` ile nfqws düşerse trafik kesilmiyor (`censorship.nix:47, 51`); canlı `NRestarts=0`.
- **Önyükleyici:** Limine düzenleyicisi kapalı (`boot.loader.limine.enableEditor = false`, eval); `/boot` `fmask/dmask=0077`.
- **Hibernate kapalı:** `nohibernate` (`power.nix:40`).

## Bulgular (önem sırasına göre)

Etiketler: **[Doğrulandı]** kod ve canlı ölçümle teyit edildi; **[Kısmen]** bir kısmı doğru, önem veya iddia düzeltildi; **[Çürütüldü]** iddia yanlış; **[Eklendi]** önceki sürümlerde yoktu.

**[Yüksek] Kök ve swap bölümleri şifrelenmemiş (LUKS yok)** — [Doğrulandı]
- Kanıt: `hardware-configuration.nix:11-19` (initrd'de şifreleme katmanı yok, `/` doğrudan ext4 UUID), `:27-29` `swapDevices` düz bölüm. Canlı `lsblk`: `nvme0n1p2 ext4 /`, `nvme0n1p3 swap 33,5G`; `swapon`: zram öncelik 5, disk swap öncelik −1 (ölçüm anında ikisi de 0 B kullanımda).
- Diskte düz duran sırlar: `~/.config/restic/gdrive.pass` (`600`), `/etc/nixos/secrets/opencode.env` (`600`), tarayıcı/parola yöneticisi profilleri. rclone henüz kurulmadığı için Drive OAuth jetonu şu an diskte değil; ama kurulum tamamlanınca `rclone.conf` da düz dosya olacak.
- Swap: zram önce dolduğu için disk swap'a sayfalama yalnızca ağır bellek baskısında olur; o anda sayfalanan anahtar ve oturum verisi şifresiz bölümde kalır.
- Neden Yüksek: Dizüstü bilgisayarda birincil tehdit kayıp veya hırsızlık; `600` izinler fiziksel erişime karşı bir şey yapmaz. Yedek parolası ve (ileride) rclone jetonu birlikte ele geçerse Drive'daki tüm geçmiş açılır.
- Öneri: LUKS2 ile kök ve swap (`boot.initrd.luks.devices`; yeniden kurulum veya `cryptsetup reencrypt` ile planlı geçiş, önce yedek). Swap için ara çözüm `swapDevices.*.randomEncryption.enable = true` (hibernate zaten kapalı olduğu için kayıp yok) ya da yalnız zram'a geçmek. `passwordCommand` ile restic parolasını parola yöneticisine taşımak gözetimsiz zamanlayıcıyı kilit açık olmaya bağlar; LUKS varken gereksiz.

**[Orta] NVIDIA API anahtarı tüm grafik oturumun ortamına sızıyor** — [Doğrulandı]; önceki doğrulamanın "yalnızca bash login, Düşük" düzeltmesi **[Çürütüldü]**.
- Kanıt: `home/apps/opencode.nix:27-33` anahtarı `programs.bash.profileExtra` içinde `set -a` ile ihraç ediyor; yorum (`:26`) ve `home.nix:57-59` oturum ortamının `hm-setup-env` tarafından `bash -el` ile kurulduğunu söylüyor. Canlı (yalnızca var/yok sayımı, değer okunmadı): `systemctl --user show-environment` içinde `NVIDIA_API_KEY` **var**; Zen tarayıcı süreci ve bu ajanın kabuğu da onu taşıyor. Oturumdan önce başlayan Syncthing'de yok.
- Sorun: Giriş kabuğunun fish olması bir şeyi değiştirmiyor; anahtar systemd kullanıcı yöneticisine girdiği için her kullanıcı servisine, her uygulamaya, oyunlara, npm/pip betiklerine ve bunların çökme raporlarına miras kalıyor.
- Öneri: `profileExtra` bloğunu kaldırıp anahtarı yalnızca `opencode` için bir sarmalayıcıda yüklemek (`set -a; . secrets/opencode.env; exec opencode "$@"`). Ardından `systemctl --user show-environment` ile kalmadığını doğrulamak ve anahtarı yenilemek (sızdığı varsayılmalı).

**[Orta] Syncthing GUI parolasız; CSRF çerezi kimliksiz veriliyor, REST tamamen kullanılabilir** — [Doğrulandı]; önceki doğrulamanın "REST 403, anahtarsız erişim yok" çürütmesi **[Çürütüldü]**.
- Kanıt: `~/.local/state/syncthing/config.xml` (yalnız etiketler): `<gui enabled="true" tls="false">`, `127.0.0.1:8384`, `<user>`/`<password>` yok; `natEnabled`, `globalAnnounceEnabled`, `relaysEnabled`, `localAnnounceEnabled` hepsi `true`. `home/apps/syncthing.nix:12-15` bunların hiçbirini ayarlamıyor.
- Canlı ölçüm: Çıplak `GET /rest/system/ping` → `403`, ama bu CSRF korumasıdır, kimlik doğrulama değil. `GET /` → `200` ve `CSRF-Token-*` çerezi; aynı değer başlıkta gönderilince `GET /rest/system/ping` ve `/rest/system/version` → `200`. Yani 127.0.0.1'e bağlanabilen her süreç REST API'yi tam yetkiyle kullanabilir.
- Neden Orta: Aynı kullanıcıdaki kod zaten dosyaları okuyabilir; ama 127.0.0.1 UID sınırı değildir. Ana ağ ad alanını paylaşan her UID (servis kullanıcıları, ağ erişimli Nix FOD derlemeleri, dosya sistemi kum havuzlu ama ağı paylaşan uygulamalar) Syncthing üzerinden `~` altındaki herhangi bir klasörü kendi cihazına paylaştırabilir; global announce ve relay açık olduğu için bu NAT arkasından da çalışır.
- Öneri: `services.syncthing.settings.gui = { user = …; password = …; }` (parola hash'i sır olarak store dışında) ya da GUI'yi Unix soketine bağlamak; `options.globalAnnounceEnabled = false`, `relaysEnabled = false`, `natEnabled = false` (yalnız LAN telefona yetiyorsa).

**[Orta] Chromium CDP portu 127.0.0.1:9333 kimliksiz** — [Doğrulandı]
- Kanıt: `home/desktop/hyprland/claude-voice/voice.py:315-316` (`--remote-debugging-port={PORT}`, `PORT = 9333` `:53`, `URL = https://claude.ai/new` `:57`). Canlı `ss`: `127.0.0.1:9333` chromium; `GET /json/version` → `200`.
- Sorun: CDP'de kimlik doğrulama yok. Chromium 111+ web kökenli WebSocket bağlantılarını `--remote-allow-origins` olmadan reddettiği için kötü niyetli bir web sitesi doğrudan bağlanamaz; ama yerel herhangi bir UID (yukarıdaki Syncthing gerekçesiyle aynı) claude.ai oturumunu okuyup sayfada işlem yapabilir, çerezleri çekebilir.
- Öneri: `--remote-debugging-pipe` (Popen `pass_fds` ile fd 3/4; `voice.py`'nin CDP istemcisinin WebSocket'ten boruya çevrilmesi gerekir). Yorumdaki "Port yalnız bu profile ait" (`voice.py:29`) erişim denetimi anlamına gelmiyor.

**[Orta] `mitigations=off` ve derleme zamanı sertleştirmeleri kapalı** — [Doğrulandı]
- Kanıt: `system/kernel/power.nix:21-22`; canlı `/proc/cmdline` içinde `mitigations=off`. `system/kernel/linux.nix:75-76` (`CPU_MITIGATIONS`, `MITIGATION_SLS` = no), `:81-90` (`INIT_ON_ALLOC_DEFAULT_ON`, `INIT_STACK_ALL_ZERO`, `HARDENED_USERCOPY`, `SLAB_FREELIST_HARDENED`, `LIST_HARDENED`, `RANDOMIZE_KSTACK_OFFSET_DEFAULT`, `KMALLOC_PARTITION_RANDOM` = no).
- Canlı `/sys/devices/system/cpu/vulnerabilities`: `spectre_v2: Vulnerable; IBPB: disabled; STIBP: disabled`, `spec_rstack_overflow: Vulnerable`, `spec_store_bypass: Vulnerable`, `spectre_v1: Vulnerable`, `vmscape: Vulnerable`. Önceki sürümdeki "Zen 5'in donanım azaltmaları etkisini kısmen sınırlıyor" ifadesi bu ölçümle desteklenmiyor; yalnız Meltdown/MDS/L1TF sınıfı zaten AMD'yi etkilemiyor.
- Neden Orta (Yüksek değil): Sömürü yerel kod (JS dahil) gerektiriyor; tarayıcılar site izolasyonu ve zamanlayıcı kabalaştırmasıyla JS yolunu büyük ölçüde kapatıyor. Karar kullanıcıya ait ve belgeli. Ama STIBP/IBPB kapalıyken süreçler arası (ör. oyun/Electron → tarayıcı) yan kanal ve bellek bozulması korumalarının (usercopy, freelist) kapalı olması yükselme zincirini kolaylaştırıyor.
- Eksik: "~%3-7 kazanç" (`power.nix:21`) için ölçüm kaydı yok. Repo kuralı gereği geri alma ancak yeni ölçümle; ölçüm de yok.
- Öneri: Güncel bir ölçüm (ör. aynı oyun/derleme yükü, `mitigations=auto` ile karşılaştırma; cmdline değişikliği derleme gerektirmez). Derleme zamanı seçenekleri ayrı ve uzun derleme ister.

**[Orta] Zapret servisinde systemd sertleştirmesi yok (7.5 EXPOSED)** — [Doğrulandı]; tehdit tarifi düzeltildi.
- Kanıt: `system/net/censorship.nix:56-74`; canlı `systemd-analyze security zapret.service` = `7.5 EXPOSED`, `User=` boş (uid 0), bounding set `CAP_NET_ADMIN CAP_NET_RAW CAP_SYS_NICE`.
- Düzeltme: nfqws "tüm paketleri" değil, yalnızca giden TCP 80/443 ve UDP 443 akışlarının ilk 6 paketini kuyruktan alıyor (`censorship.nix:47, 51`). Bununla birlikte TLS ClientHello/SNI ve QUIC Initial ayrıştırıyor; SNI'yi kötü niyetli bir sayfa seçebilir. Yetenekler sınırlı olsa da süreç uid 0: `CAP_DAC_OVERRIDE` olmadan da root sahipli yazılabilir dosyalara (`/etc/shadow`, `/var/lib`) yazabilir.
- Öneri: `ProtectSystem=strict`, `ProtectHome=true`, `PrivateTmp=true`, `NoNewPrivileges=true`, `RestrictAddressFamilies=AF_INET AF_INET6 AF_NETLINK`, `SystemCallFilter=@system-service`, `ProtectKernelTunables` vb. tek tek ekleyip nfqws'in çalıştığını (`journalctl -u zapret`, kara listedeki alanla erişim) ve skoru ölçmek. "`--user` çöker" yorumu (`:65`) bu branşta sınanmadı.

**[Orta] Yedek hiç çalışmamış; zamanlayıcı sessizce atlıyor, izleme yok** — [Doğrulandı]; güvenlik değil operasyonel (bütünlük/erişilebilirlik) riski.
- Kanıt: `home/apps/backup.nix:102-103` (`ConditionPathExists = [ pass rcloneConf ]`, `ConditionACPower = true`). Canlı: `restic-backups-gdrive` `ConditionResult=no` (son deneme 20 Eki 07:36), `OnFailure=` boş; `gdrive.pass` var, `~/.config/rclone/` dizini yok. Sonuç: bu makinenin şu an dış yedeği yok.
- Not: `Condition*` atlaması systemd'de başarısızlık sayılmaz; `OnFailure=` eklemek tek başına uyarı üretmez. `ConditionACPower` pilde bilinçli erteleme, hata değil.
- Öneri: rclone kurulumunu tamamlamak; son başarılı anlık görüntü yaşını kontrol eden ayrı bir sağlık zamanlayıcısı (ör. `restic snapshots --latest 1` > 3 gün → bildirim) ve `rcloneConf` yoksa `ConditionPathExists` yerine bildirim veren bir `ExecCondition`.

**[Düşük] Firewall portları tüm arayüzlerde açık** — [Kısmen]; Orta'dan Düşük'e indirildi, öneri düzeltildi.
- Kanıt (eval): `allowedTCPPorts = [22000, 27036, 27037, 27040, 53317]`, `allowedUDPPorts = [10400, 10401, 21027, 22000, 27036, 53317]`, `allowedUDPPortRanges = [27031-27035]`, `interfaces = {}`. Kaynaklar: `usr/steam.nix:13-14` (`remotePlay` → 27036/27037/27031-27035/10400/10401; `localNetworkGameTransfers` → 27040), `system/net/syncthing.nix:5-11`, `system/net/localsend.nix:6`.
- Neden Düşük: Ölçüm anında Steam ve LocalSend çalışmıyordu; açık port dinleyicisizse yüzey yok. Sürekli dinleyen tek servis Syncthing 22000 (TLS + cihaz kimliği).
- Düzeltme: `checkReversePath = "loose"` ve `logRefusedConnections = false` bu depoda değil, nixpkgs `firewall.nix` varsayılanlarından geliyor (`definitionsWithLocations`); "saldırıları görünmez kılıyor" ifadesi abartılıydı (rp_filter görünürlükle ilgili değil).
- Öneri düzeltmesi: `networking.firewall.interfaces.<ad>` bu makinede işe yaramaz, çünkü ev ağı ile kamu Wi-Fi aynı `wlan0` arayüzünü kullanıyor. Ağ ayrımı gerekiyorsa `sqm.nix`'teki gibi `gatewayMac` ile ev modemini tanıyan bir NM dispatcher'ı nft setine port ekleyip çıkarabilir, ya da firewalld + NM bağlantı bölgeleri kullanılabilir.

**[Düşük] Wi-Fi gerçek (donanım) MAC adresini kullanıyor** — [Doğrulandı]; önceki "doğrulanmadı" durumu ölçüldü.
- Kanıt: `system/net/core.nix:20-29` NM'de MAC ayarı yok; `/etc/iwd/main.conf` içinde `AddressRandomization` yok (iwd varsayılanı `disabled`). Canlı `ip -d link show wlan0`: `permaddr` satırı yok (adres kalıcı adresle aynı) ve OUI evrensel yönetimli; yani her ağa aynı gerçek MAC ile bağlanılıyor.
- Öneri: `networking.wireless.iwd.settings.General.AddressRandomization = "network"` (SSID başına sabit rastgele MAC; ev modemindeki DHCP kaydı bir kez değişir). NM'nin `wifi.macAddress` seçeneğinin iwd arka ucunda etkili olup olmadığı bu branşta sınanmadı; iwd ayarı daha doğrudan.

**[Düşük] Secure Boot kapalı** — [Kısmen]; Orta'dan Düşük'e indirildi.
- Kanıt: EFI `SecureBoot` değişkeni değeri `0`. Önyükleyici Limine (`system/init/limine.nix:8, 11-12`); `lanzaboote` systemd-boot içindir, bu sisteme uymaz.
- Düzeltme: nixpkgs'te doğrudan seçenek var: `boot.loader.limine.secureBoot.enable` (sbctl ile imzalama; `autoGenerateKeys`/`autoEnrollKeys` alt seçenekleri, eval ile görüldü).
- Neden Düşük: Disk şifresizken fiziksel saldırgan önyükleme zincirine dokunmadan diski doğrudan okuyup değiştirebilir; Secure Boot ancak LUKS'tan sonra (kötü hizmetçi saldırısına karşı) anlam kazanır. LUKS geçişiyle birlikte ele alınmalı.

**[Düşük] `boot.shell_on_fail` initrd'de kimliksiz root kabuğu verir** — [Eklendi]
- Kanıt: `system/kernel/power.nix:46`; canlı `/proc/cmdline` içinde var.
- Not: Bugün disk zaten şifresiz olduğu için ek risk yok; LUKS eklendikten sonra kilit açma sonrası bir bağlama hatası, fiziksel erişimdeki birine şifresi çözülmüş diskte root kabuğu verir. LUKS geçişinde kaldırılmalı.

**[Düşük] Geoclue etkin** — [Kısmen]
- Kanıt: `system/net/geoclue.nix:4-8` (`enable = true`, demo agent kapalı); canlı servis D-Bus ile etkinleşen, ölçüm anında `inactive`. Depoda açık bir tüketici yok, ama Zen/Firefox Linux'ta geoclue sağlayıcısını kullanabilir; "tüketici yok" iddiası tam doğrulanamadı.
- Öneri: Konuma ihtiyaç yoksa `enable = false` ve `configuration.nix:45` import'unu kaldırmak.

**[Düşük] 1Password tarayıcı allowlist'i süreç adına dayanıyor** — [Doğrulandı]
- Kanıt: `system/security/onepassword.nix:13-21` (`zen`, `zen-beta`, `.zen-beta-wrapped`; canlı Zen süreç adı `.zen-beta-wrapp` ile tutarlı). Ad taklidi için aynı kullanıcı olarak kod çalıştırmak gerekir. Bakım notu.

**[Öneri] DoH bootstrap düz DNS ve `log_level = 0`** — [Kısmen]; Düşük'ten Öneri'ye indirildi.
- Kanıt: `censorship.nix:97` `bootstrap_resolvers`; stamp'ler (`:89-92`) sunucu IP'sini (`1.1.1.1`, `1.0.0.1`) içeriyor, bootstrap ile isim çözme pratikte gerekmiyor. `censorship.nix:110` `log_level = 0`: canlı journal'da yalnızca `[NOTICE]` satırları var, sorgu adı yok; gizlilik etkisi gözlenmedi.
- Öneri: Bootstrap'i bırakmak zararsız; log düzeyini varsayılana (2) çekmek yalnız temizlik.

**[Öneri] LLMNR açık (resolved)** — [Doğrulandı]
- Kanıt: `resolvectl status` `+LLMNR +mDNS` (global ve `wlan0`); `ss` `0.0.0.0:5355` dinliyor, firewall açmıyor. Gelen sorgu riski yok; kamu Wi-Fi'da tek etiketli adlar için giden LLMNR sorgularına sahte yanıt riski var.
- Öneri: `core.nix:38-41` içine `LLMNR = "false"`.

**[Öneri] `.home` alanı ve DNS yolu** — [Kısmen]
- Gözlem: `wlan0` bağlantısında DHCP'den `1.1.1.1 1.0.0.1`, `DNS Domain: home`, `+DefaultRoute`. resolved yönlendirme kuralına göre global `~.` tüm adları `127.0.0.2`'ye götürür; ancak `*.home` daha uzun eşleştiği için doğrudan `wlan0` sunucularına düz DNS ile gider. Bu, tasarımla uyumlu küçük bir istisna; paket yakalama ile ölçülmedi (root gerekir).

**[Öneri] sudo `SETENV` tüm wheel grubuna** — [Doğrulandı]; Düşük'ten Öneri'ye indirildi.
- Kanıt: eval `security.sudo.extraRules`: `root` ve `%wheel` için `ALL` + `SETENV` (NixOS varsayılanı); `wheelNeedsPassword = true`. Parolayla zaten tam root alınabildiği için ek risk yok.

**[Öneri] `audit=0` ve auditd yok** — [Doğrulandı]
- Kanıt: `system/kernel/linux.nix:133-134`, canlı `/proc/cmdline`. Kişisel makinede kabul edilebilir.

**[Çürütüldü] sqm dispatcher gateway değeri** — önceki sürümde Düşük.
- `system/net/sqm.nix:32-34`: `GW` tırnaklı kullanılıyor. `IP4_GATEWAY`'i NetworkManager ayrıştırılmış IPv4 adresinden üretir; `-` ile başlayan bir değer gelemez, seçenek enjeksiyonu pratikte mümkün değil. `ping … -- "$GW"` yalnız savunma amaçlı temizlik.

## Yorumlarla/belgelerle çelişen veya desteklenmeyen iddialar

- `system/kernel/power.nix:21` "~%3-7 kazanç": ölçüm kaydı yok.
- `home/apps/opencode.nix:1` "store'a sır yazma": store için doğru; ama anahtar oturum ortamına yazılıyor (bkz. bulgu).
- `home/desktop/hyprland/claude-voice/voice.py:29` "Port yalnız 127.0.0.1'e bağlı ve yalnız bu profile ait": bağlama doğru, ama bu bir erişim denetimi değil; her yerel UID bağlanabiliyor (`/json/version` → 200).
- `system/net/censorship.nix:1, 63` ve servis adı `dnscrypt-proxy`: protokol DNSCrypt değil DoH (stamp protokol baytı `0x02`); journal'daki "rotating DNSCrypt client state" iletisi de bu yüzden anlamsız.
- `system/net/censorship.nix:65` "`--user` ekleme… çöker": sınanmadı; canlı zapret sağlıklı (`NRestarts=0`).
- `system/net/censorship.nix:9-10` "TR DPI'ı SEÇİCİ", `core.nix:63-66` (roaming, 40 kopma/boot), `core.nix:79` (~49 s), `sqm.nix:5-7` ölçümleri: bu branşta doğrulanmadı.
- `system/net/censorship.nix:116-117` "`~.` olmazsa DHCP DNS kazanır": resolved yönlendirme kuralıyla ve canlı `resolvectl` ile tutarlı.
- `home/apps/backup.nix:1-5` "eksikken zamanlayıcı sessizce atlar": doğrulandı (`ConditionResult=no`).
- `system/net/syncthing.nix:1` "portlar elle": doğrulandı.

## Sadeleştirme / silinebilecekler

- `system/net/geoclue.nix`: konum gerekmiyorsa kaldırılabilir (`configuration.nix:45`).
- `home/apps/opencode.nix:27-33` `profileExtra` bloğu: opencode sarmalayıcısına taşınınca silinmeli (hem sızıntıyı hem `bash -el` kırılganlığını kaldırır).
- `system/net/core.nix` iwd `wlan0.device` bağımlılığı: açılış sırası ölçülmeden kaldırılmamalı.
- `system/net/censorship.nix:43`: `meta mark` kuralı `queue flags bypass` ile birlikte gerekli; kaldırılırsa döngü riski.

## Öncelikli yapılacaklar

1. **API anahtarını oturum ortamından çıkarmak (Orta, ucuz):** opencode sarmalayıcısı, `show-environment` ile doğrulama, anahtarı yenileme.
2. **Syncthing GUI parolası ve dış iletişim (Orta, ucuz):** `gui.user/password`, global announce/relay/NAT kapalı.
3. **Chromium CDP'yi boruya çevirmek (Orta):** `--remote-debugging-pipe`.
4. **Disk şifrelemesi (Yüksek, planlı):** LUKS2 kök + swap (ara adım: `randomEncryption` swap); aynı geçişte `boot.shell_on_fail`'ı kaldırmak ve `boot.loader.limine.secureBoot.enable`'ı değerlendirmek.
5. **Yedeği gerçekten çalıştırmak (Orta):** rclone kurulumu ve son anlık görüntü yaşı kontrolü.
6. **Zapret sertleştirme (Orta):** direktifleri tek tek ekleyip ölçmek.
7. **`mitigations=off` kararını ölçmek (Orta):** `mitigations=auto` ile güncel karşılaştırma.
8. **Wi-Fi MAC rastgeleleştirme (Düşük):** iwd `AddressRandomization = "network"`.

## Yapılandırılmış özet

```json
{
  "file": "/home/zixar/nixos-zixar/degerlendirme/06-ag-guvenlik.md",
  "score": 5,
  "verdict": "Sır store/git disiplini, DoH zinciri, dar polkit kuralları ve istemci tarafında şifreli yedek tasarımı iyi. Ana boşluklar: kök ve swap LUKS ile şifrelenmemiş; NVIDIA API anahtarı systemd kullanıcı ortamı üzerinden tüm uygulamalara sızıyor; Syncthing GUI parolasız ve CSRF çerezi kimliksiz verildiği için REST her yerel süreçten kullanılabiliyor; Chromium CDP portu kimliksiz; yedek hiç çalışmamış. mitigations=off ve zapret sertleştirme eksikliği ikincil.",
  "findings": [
    {"severity": "Yüksek", "title": "Kök ve swap LUKS ile şifrelenmemiş; sırlar diskte düz dosya", "ref": "hardware-configuration.nix:11-19, 27-29; lsblk", "status": "doğrulandı"},
    {"severity": "Orta", "title": "NVIDIA API anahtarı systemd kullanıcı ortamına ve tüm uygulamalara sızıyor", "ref": "home/apps/opencode.nix:27-33; home.nix:57-59; systemctl --user show-environment", "status": "doğrulandı; önceki 'yalnız bash login' düzeltmesi çürütüldü"},
    {"severity": "Orta", "title": "Syncthing GUI parolasız, CSRF çerezi kimliksiz; REST yerelden tam kullanılabilir", "ref": "~/.local/state/syncthing/config.xml; home/apps/syncthing.nix:12-15", "status": "doğrulandı; önceki '403' çürütmesi çürütüldü"},
    {"severity": "Orta", "title": "Chromium 127.0.0.1:9333 kimliksiz CDP portu", "ref": "home/desktop/hyprland/claude-voice/voice.py:53, 315-316", "status": "doğrulandı"},
    {"severity": "Orta", "title": "mitigations=off ve derleme zamanı sertleştirmeleri kapalı", "ref": "system/kernel/power.nix:21-22; system/kernel/linux.nix:75-90; /sys/.../vulnerabilities", "status": "doğrulandı; donanım azaltması iddiası düzeltildi"},
    {"severity": "Orta", "title": "Zapret servisinde systemd sertleştirmesi yok (7.5 EXPOSED)", "ref": "system/net/censorship.nix:56-74", "status": "doğrulandı; 'tüm paketler' düzeltildi"},
    {"severity": "Orta", "title": "Yedek hiç çalışmamış; zamanlayıcı sessizce atlıyor, izleme yok", "ref": "home/apps/backup.nix:102-103", "status": "doğrulandı; operasyonel"},
    {"severity": "Düşük", "title": "Firewall portları tüm arayüzlerde açık; arayüz bazlı öneri bu makinede geçersiz", "ref": "usr/steam.nix:13-14; system/net/syncthing.nix:5-11; system/net/localsend.nix:6", "status": "kısmen; Orta'dan indirildi"},
    {"severity": "Düşük", "title": "Wi-Fi gerçek donanım MAC'ini kullanıyor", "ref": "system/net/core.nix:20-29; /etc/iwd/main.conf", "status": "doğrulandı"},
    {"severity": "Düşük", "title": "Secure Boot kapalı; Limine için boot.loader.limine.secureBoot mevcut", "ref": "system/init/limine.nix:8-12; EFI SecureBoot=0", "status": "kısmen; Orta'dan indirildi"},
    {"severity": "Düşük", "title": "boot.shell_on_fail initrd'de kimliksiz root kabuğu", "ref": "system/kernel/power.nix:46", "status": "eklendi"},
    {"severity": "Düşük", "title": "Geoclue etkin", "ref": "system/net/geoclue.nix:4-8", "status": "kısmen"},
    {"severity": "Düşük", "title": "1Password allowlist süreç adına dayanıyor", "ref": "system/security/onepassword.nix:13-21", "status": "doğrulandı"},
    {"severity": "Öneri", "title": "DoH bootstrap ve log_level 0", "ref": "system/net/censorship.nix:97, 110", "status": "kısmen; sorgu günlüğü gözlenmedi"},
    {"severity": "Öneri", "title": "LLMNR resolved üzerinde açık", "ref": "system/net/core.nix:36-41", "status": "doğrulandı"},
    {"severity": "Öneri", "title": ".home alanı düz DNS ile link sunucusuna gidiyor", "ref": "resolvectl status", "status": "kısmen"},
    {"severity": "Öneri", "title": "sudo SETENV wheel'e (NixOS varsayılanı)", "ref": "eval security.sudo.extraRules", "status": "doğrulandı"},
    {"severity": "Öneri", "title": "audit=0 ve auditd yok", "ref": "system/kernel/linux.nix:133-134", "status": "doğrulandı"}
  ],
  "strengths": [
    "secrets/ git'ten ve Nix store'dan ayrık; API anahtarı Nix'te yalnızca env referansı",
    "DoH zinciri: resolved -> dnscrypt-proxy -> Cloudflare, ~. ile DNS yönlendirmesi ve block_ipv6",
    "nftables zapret kuyruğunda bypass ve mark ile döngü koruması",
    "polkit kuralları unit ve verb bazında dar",
    "restic istemci tarafında şifreli, parola dosyası store dışında, retention tanımlı",
    "canlı sysctl sertleştirmesi doğru (kptr_restrict, dmesg_restrict, unprivileged_bpf, ptrace_scope)",
    "SSH kapalı, Limine düzenleyicisi kapalı, setuid yüzeyi küçük"
  ]
}
```

## Doğrulama notu

Bu bölüm önceki (zayıf model) doğrulama notunun yerine geçer; o notun iki çürütmesi canlı ölçümle yanlış çıktı.

**Doğrulanan (kod + canlı):**
- LUKS yok: `hardware-configuration.nix:11-29`, `lsblk`, `swapon` (zram öncelik 5, disk swap −1). Yüksek kalıyor.
- `mitigations=off` canlı cmdline'da; `linux.nix:75-90` derleme seçenekleri satır satır doğru. `/sys/.../vulnerabilities` spectre_v2/SRSO/SSB/vmscape için `Vulnerable` gösteriyor.
- Secure Boot değişkeni `0`; önyükleyici Limine.
- Chromium CDP `127.0.0.1:9333` dinliyor, `/json/version` kimliksiz `200`.
- Zapret `7.5 EXPOSED`, uid 0, `NRestarts=0`.
- Yedek: `ConditionResult=no`, `OnFailure=` boş, `~/.config/rclone/` yok.
- Firewall eval çıktısı ve port kaynakları (`usr/steam.nix:13-14` → 10400/10401 dahil).
- LLMNR, `audit=0`, sudo `SETENV` (eval ile; önceki not "doğrulanmadı" diyordu), 1Password allowlist.

**Çürütülen veya düzeltilen (önceki not ve rapor):**
- "Syncthing REST anahtarsız 403, yerel erişim yok" yanlıştı: 403 yalnızca CSRF denetimi. `GET /` kimliksiz CSRF çerezi veriyor; çerez değeri başlıkta gönderilince REST `200` döndü. Orijinal eleştirmenin "parolasız GUI" bulgusu doğru; Düşük'ten Orta'ya geri alındı.
- "API anahtarı yalnızca bash login'de, kabuk fish olduğu için kapsam sınırlı" yanlıştı: `NVIDIA_API_KEY` systemd kullanıcı ortamında ve Zen süreç ortamında var (değer okunmadan sayıldı). Orta'ya geri alındı.
- "Zen 5 donanım azaltmaları etkiyi kısmen sınırlıyor": canlı zafiyet listesiyle desteklenmiyor, kaldırıldı.
- "`checkReversePath = loose` ve `logRefusedConnections = false` saldırıları görünmez kılıyor": ikisi de nixpkgs varsayılanı, ifade abartılı. Arayüz bazlı firewall önerisi bu makinede işe yaramıyor (ev ve kamu Wi-Fi aynı `wlan0`). Steam/LocalSend ölçüm anında çalışmıyordu. Firewall bulgusu Orta'dan Düşük'e indi.
- Secure Boot: disk şifresizken pratik katkısı yok; Orta'dan Düşük'e indi. `lanzaboote` yerine somut seçenek `boot.loader.limine.secureBoot.enable` eklendi.
- Zapret: "tüm paketleri okuyabilir" yerine "giden akışların ilk 6 paketi"; buna karşın uid 0 olduğu için önem Orta kaldı.
- `log_level = 0`: journal'da yalnız NOTICE, sorgu adı yok; DoH bulgusu Öneri'ye indi.
- sqm gateway enjeksiyonu: `IP4_GATEWAY` NM'nin ayrıştırdığı adres; pratikte çürütüldü.
- Wi-Fi MAC: "doğrulanmadı" iken ölçüldü; gerçek donanım MAC'i kullanılıyor. Öneri NM seçeneğinden iwd `AddressRandomization`'a çevrildi.
- Satır referansları düzeltildi: `backup.nix:102-103` (eleştirmen 101-104 demişti), `usr/steam.nix:13-14`, `linux.nix:75-90`.

**Eklenen:** API anahtarının oturum ortamına sızması (canlı kanıtla), Syncthing CSRF çerezi yolu, 127.0.0.1 hizmetlerinin UID sınırı olmaması (servis kullanıcıları, ağ erişimli Nix FOD derlemeleri), `boot.shell_on_fail` (LUKS sonrası önem kazanır), `.home` alanının düz DNS'e gitmesi, `boot.loader.limine.secureBoot` seçeneği.

**Puan:** 6/10 → **5/10**. Önceki notun yükseltmesi yanlış çürütmelere dayanıyordu. Bir Yüksek (LUKS) ve altı Orta bulgu var; bunlardan üçü (API anahtarı, Syncthing, CDP) ucuz ve hızlı düzeltilebilir.

**Doğrulanmayanlar:** `nft list ruleset` ve `/var/lib/iwd` (root gerekir), DNS yolunun paket yakalamayla ölçümü, NM `wifi.macAddress`'ın iwd arka ucundaki etkisi, zapret `--user` iddiası, `core.nix`/`sqm.nix` ölçüm yorumları, geoclue'nun Zen tarafından kullanılıp kullanılmadığı.
