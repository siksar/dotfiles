# Home-Manager uygulamaları ve kabuk

Değerlendirme tarihi: 2026-10-20. Yalnızca salt-okunur inceleme yapıldı: depoda hiçbir izlenen dosya değiştirilmedi, commit/add yapılmadı, derleme başlatılmadı (yalnızca `nix eval`). Yorumlar iddia olarak ele alındı; her biri kodla ya da canlı sistem okumasıyla sınandı. Bu sürüm şüpheci doğrulama turundan sonra düzeltilmiştir; ayrıntı için en alttaki "Doğrulama notu"na bakın.

## Kapsam (incelenen dosyalar)

- `home/apps/`: antigravity.nix, backup.nix, brave.nix, downloads.nix, emu.nix, games.nix, helium.nix, jcode.nix, lollypop.nix, media.nix, minecraft.nix, opencode.nix, opencode-nim-catalog.js, streamrip.nix, syncthing.nix, vesktop.nix, zen.nix
- `home/shell/`: fish.nix, starship.nix, kitty.nix, ghostty.nix, ghostty/cursor-trail.glsl, tmux.nix, nix-index.nix
- `usr/`: claude-desktop.nix, github-copilot.nix, netflix.nix, steam.nix
- Bağlam (yalnızca okundu): `home.nix`, `configuration.nix`, `flake.nix`, `lib/kor/default.nix`, `lib/gamerun.nix` (başlık), `system/net/syncthing.nix`, `system/desktop/theme.nix`, `system/drivers/gpu.nix:56-57`, `usr/dlss5.nix`, `home/desktop/hyprland/default.nix:98-113`, `home/desktop/hyprland/theme-sync.nix:63`, `home/desktop/hyprland/kor.nix:97-110`, `home/desktop/hyprland/scripts.nix:290-296`, `.gitignore`.
- Canlı okumalar: `journalctl --user -u restic-backups-gdrive`, `systemctl --user list-timers`, `~/.config/rclone`, `~/.config/restic`, `~/.config/helium/policies`, `/etc/chromium/policies/managed`, helium ikilisindeki gömülü politika yolu (`strings`), zen paketindeki `distribution/policies.json`, `/etc/profiles/per-user/zixar/{bin,share/applications}`, `/run/current-system/sw/bin`, `~/.config/mimeapps.list`, `~/.config/fish/config.fish`, `ghostty +show-config --default --docs`, `fish -i -c exit` süresi, NIM önbelleği (`~/.cache/opencode/nvidia-nim-models.json`) ile regex denemesi, `lspci -D -nn`, ev dizini boyutları (`du`).

## Genel yargı

Branş genel olarak düzenli: modüller küçük, her uygulama Kor Merkezi kapısının (`kor.apps.*`) arkasında, Stylix hedefleri gerekçeleriyle kapatılmış, sürümler ve hash'ler sabitlenmiş, sırlar `secrets/` içinde ve `.gitignore`'da. Kabuk başlangıcı canlı ölçümde hızlı (`fish -i -c exit` ~40 ms). NIM model kancası zaman aşımı, önbellek ve geri dönüş zinciriyle sağlam yazılmış.

Asıl sorunlar: (1) restic yedeği `rclone.conf` yokluğu yüzünden 13 Ekim'den beri her gün atlanıyor; sistemde çalışan yedek yok (bilinen, ertelenmiş iş). (2) helium'un üç politikası Helium'un hiç okumadığı bir yola yazılıyor; ölü yapılandırma. (3) fish'te `grep → rg` ve `find → fd` takma adları, alışılmış sözdizimini sessizce yanlış sonuca çeviriyor. Geri kalanlar bakım ve tutarlılık konuları: kullanılmayan ghostty'nin bakımı, `gamerun`'a gizli PATH bağımlılığı, kopyalanmış mutable-config kalıbı, ölü `t = topgrade` kısayolu, bildirimsel olmayan `mimeapps.list`.

Puan: **7/10**. Kritik ya da Yüksek bulgu yok. Çalışmayan yedek bilinen bir erteleme; düzeltmesi bir kerelik elle adım. İlk raporun beş bulgusu (Zen politikası, jcode düzeni, brave'in çift `.desktop`'u, NIM regex'i, Netflix komutu) kanıtla çürütüldü.

## Güçlü yönler

- **Kabuk hızı canlı ölçümle doğrulandı.** `fish -i -c exit` tekrarlı ölçümde ~40 ms.
- **Sır yönetimi doğru.** `apiKey = "{env:NVIDIA_API_KEY}"` (`home/apps/opencode.nix:15`); dosya `secrets/opencode.env`, `.gitignore:9` tarafından yok sayılıyor (`git check-ignore` doğruladı), izinler 600, dizin 700. Flake yalnız git'in izlediği dosyayı gördüğü için anahtar store'a girmiyor. Değişken fish oturumunda da tanımlı (değeri okunmadı).
- **Kor Merkezi tek kaynak.** `kitty.nix:11-25` değerleri `lib/kor`'dan alıyor; `fontPkg` `or null` ile güvenli düşüyor; `extra` satırları yalnız temelden farklı değerlerde yazılıyor. Tüm uygulama modülleri `home.nix:19-34`'te `kor.apps.*` kapısının arkasında.
- **Sürüm sabitleme ve güncelleme yönergesi.** `usr/claude-desktop.nix:1-3,10-14` (sha256 + güncelleme komutu, `sourceProvenance` ve `unfree` doğru), `home/apps/antigravity.nix:12-19`, `home/apps/jcode.nix:9-14`.
- **Yerinde dosya sorunlarına dürüst çözümler.** `home/apps/downloads.nix:11-17` Varia'nın göreli `Exec=varia` D-Bus servisini tam yolla gölgeliyor; `minecraft.nix:28-38` ve `vesktop.nix:15-28` çalışma zamanında yazılan dosyaları doğru biçimde mutable-copy yapıyor.
- **Yedek tasarımının iskeleti iyi.** `Nice=19`, `IOSchedulingClass=idle`, `ConditionACPower=true` (`backup.nix:100-109`); `rclone` sarmalayıcısı `RCLONE_CONFIG`'i sabitleyerek Ryoku'nun katmanlı `XDG_CONFIG_HOME`'uyla çakışmayı önlüyor (`:13-21`); `restic` için `rclone.program` tam yolla veriliyor (`:33`).
- **NIM kancası dayanıklı.** 4 sn zaman aşımı, tmp+rename önbellek, her hatada önbellek ya da models.dev'e düşüş, `MIN_SANE` ile bozuk yanıtı reddetme (`opencode-nim-catalog.js:23-29, 45-66, 119-141`).
- **tmux yardımcıları Nix deyimine uygun.** `tmux.nix:39-81` `writeShellApplication` + `runtimeInputs`.
- **helium sarmalayıcısı Wayland'i gerçekten ele alıyor.** `helium.nix:1`'deki iddia doğru: sarmalayıcı `${NIXOS_OZONE_WL:+${WAYLAND_DISPLAY:+--ozone-platform-hint=auto}}` bayrağını ekliyor (canlı `bin/helium` okundu).

## Bulgular (önem sırasına göre)

**[Orta] Yedek her gün atlanıyor; çalışan yedek yok** — `home/apps/backup.nix:100-103` (`ConditionPathExists = [ pass rcloneConf ]`), başlık `:1-5`. `~/.config/rclone/` dizini yok; `~/.config/restic/` altında yalnız `gdrive.pass`. Zamanlayıcı etkin (`restic-backups-gdrive.timer`, bir sonraki tetik 21 Ekim) ve journal'da 13, 14, 15, 16, 17, 18, 19 ve 20 Ekim için "skipped, unmet condition check ConditionPathExists=…/rclone.conf" var. **Neden Orta, Yüksek değil:** eksik adım dosya başlığında ("eksikken zamanlayıcı sessizce atlar") ve ertelenmiş iş olarak belgeli; kod kendi tasarımına uygun davranıyor. **Neden yine de en acil:** disk arızasında ya da yanlış silmede geri dönüş yolu yok ve hiçbir yerde uyarı çıkmıyor. **Öneri:** rclone remote'unu kurun ya da kurulana kadar `kor.apps.backup`'ı kapatın; atlamayı görünür kılmak için koşul yerine `ExecCondition` ile `notify-send` veren bir ön kontrol düşünülebilir. Kurulumdan sonra `restic-gdrive snapshots` ve periyodik `restic check`.

**[Orta] helium politikaları Helium'un okumadığı yola yazılıyor (ölü yapılandırma)** — `home/apps/helium.nix:10-15`. HM modülü politikaları `~/.config/helium/policies/managed/nixos.json`'a yazıyor (canlı: dosya var, üç politika içinde). Helium ikilisinde gömülü tek politika yolu `/etc/chromium/policies` (`strings …/opt/helium/helium`); upstream'in NixOS modülü de politikaları tam bu yola yazıyor. Chromium Linux'ta kullanıcı seviyesinde politika dizini okumuyor. Sonuç: `MetricsReportingEnabled`, `DefaultBrowserSettingEnabled`, `BackgroundModeEnabled` fiilen uygulanmıyor. Satır 10'daki yorum bunu biliyor ama kod HM'de bırakmış. Aynı yolda `system/desktop/theme.nix:16-19` `programs.chromium.extraOpts.BrowserThemeColor` yazıyor (`/etc/chromium/policies/managed/extra.json` canlı mevcut); Helium o dosyayı okuyor. **Etki sınırı:** üç politika düşük riskli (telemetri, arka plan modu, varsayılan tarayıcı sorusu), bu yüzden Yüksek değil. **Öneri:** üç anahtarı `programs.chromium.extraOpts`'a taşıyın (zaten var olan sistem modülü; yeni modül gerekmez) ya da helium'un `nixosModules`'unu içe aktarın; HM tarafındaki `policies` bloğunu silin. `chrome://policy` ile bir kez doğrulayın.

**[Orta] fish'te `grep → rg` ve `find → fd` takma adları alışılmış sözdizimini sessizce bozuyor** — `home/shell/fish.nix:31-36`. Takma adlar etkileşimli kabukta etkin (`~/.config/fish/config.fish:40-42`, `status is-interactive` bloğu). `rg`'de `-r` "replace" demek: canlı denemede `grep -r flake home/shell/fish.nix` hata vermeden (çıkış kodu 0) tüm dizinde `home/shell/fish.nix` desenini aradı ve eşleşmeleri `flake` ile değiştirerek bastı; yani yanlış sonuç, uyarı yok. `find home/shell -name "*.nix"` ise `fd`'den "unexpected argument '-n'" hatası verdi. Belgelerden, forumlardan ya da bir yapay zekâ ajanından kopyalanan `grep -r`/`find -name` komutları bu kabukta ya kırılıyor ya da sessizce yanlış çıktı veriyor. **Öneri:** `grep`/`find`'ı gölgelemek yerine `rg`/`fd`'yi kendi adlarıyla kullanın ya da `abbr` olarak tanımlayın (genişleme görünür olur); en azından `grep` takma adını kaldırın.

**[Düşük] mc-run ve emu-run `gamerun`'ı PATH'ten çağırıyor** — `home/apps/minecraft.nix:7-10`, `home/apps/emu.nix:11-12`. `gamerun` HM PATH'ine yalnız `home/apps/games.nix:8-11`'den geliyor; `usr/steam.nix:16`'daki `extraPackages` yalnız Steam'in kum havuzuna giriyor. Kor Merkezi'nde `games` kapatılıp `minecraft`/`emu` açık bırakılırsa ikisi de "gamerun: command not found" ile düşer. Bağımlılık `games.nix:1`'de belgelenmiş ve hata yüksek sesli (sessiz değil), bu yüzden Düşük. **Öneri:** `exec ${import ../../lib/gamerun.nix { inherit pkgs; }}/bin/gamerun` ile store yoluna bağlayın.

**[Düşük] ghostty kullanılmadığı hâlde koşulsuz yapılandırılıyor** — `home.nix:13` (kapı yok), `home/shell/ghostty.nix`, `home/desktop/hyprland/default.nix:98-113` (`ghostty-glass` servisi), `home/desktop/hyprland/theme-sync.nix:63`. kitty varsayılan (`kitty.nix:1`); canlıda çalışan ghostty süreci yok. Ghostty belgesine göre (yerelde `+show-config --docs` ile okundu) `custom-shader-animation = true` zaten varsayılan; özel shader tanımlıyken yalnız **odaktaki** yüzeyde sürekli animasyon döngüsü çalıştırır ("generally less than 10%" CPU). Yani satırın kendisi davranış değiştirmiyor; ghostty kullanılırsa imleç izi shader'ı odaktayken sürekli kare üretir. **Öneri:** ghostty'yi bir `kor.apps.ghostty` kapısına alın ya da kaldırın; kullanılacaksa pil için `custom-shader-animation = false` denenip ölçülsün.

**[Düşük] Tarayıcı yığını geniş** — `home/apps/zen.nix:6` (zen-beta, Gecko), `home/apps/helium.nix:7` ve `home/apps/brave.nix:4` (Blink), `usr/netflix.nix:5` (`netflix-via-google-chrome`, Widevine gerekçeli), `home/desktop/hyprland/scripts.nix:295` (claude-voice'un iç bağımlılığı `pkgs.chromium`, kullanıcı tarayıcısı değil). Üç genel tarayıcının her biri Kor Merkezi'nden kapatılabilir (`home.nix:20-22`), dolayısıyla bu bir kod hatası değil kullanıcı tercihi; yine de iki Blink tarayıcısı ayrı güncelleme ve politika yüzeyi (bkz. helium bulgusu). **Öneri:** helium ile brave-origin'den biri gerçekten kullanılmıyorsa Kor Merkezi'nden kapatın.

**[Düşük] Kopyalanmış mutable-config aktivasyonu** — `home/apps/minecraft.nix:28-38`, `home/apps/vesktop.nix:15-28`: aynı `rm -f *.hm-backup` + `readlink -f` + `cp --remove-destination` + `chmod u+w` kalıbı iki yerde. `zen.nix:17-18` yalnızca yapılmamış bir not. **Öneri:** `lib/` altında `{ lib }:` imzalı bir `mkMutableCopy` yardımcısı.

**[Düşük] Yedek dışlama listesi büyük, yeniden üretilebilir dizinleri kaçırıyor** — `home/apps/backup.nix:40-84`. Canlı boyutlar: `~/Projects/facefusion/.venv` 3,1 GB (CUDA tekerlekleri), `.assets` 1,4 GB (indirilen modeller), `~/.local/share/dlssnr/prefix*` ~1,3 GB (Wine önekleri; `compatdata/*/pfx/drive_c/windows` deseni yalnız Steam altını kapsıyor), `~/.local/share/claude-voice` 733 MB. Rclone kurulduğunda ilk yükleme gereksiz ~6 GB taşır. **Öneri:** ada dayalı `.venv` ve `prefix*/drive_c/windows` desenleri ekleyin.

**[Düşük] fish'te `t = topgrade` kısayolu ölü** — `home/shell/fish.nix:28`. `topgrade` PATH'te yok (`command -v` boş); kısayol `config.fish:34`'te tanımlı. **Öneri:** paketi ekleyin ya da kısayolu silin.

**[Düşük] fish'te `open = nautilus .` kısayolu fish'in yerleşik `open` işlevini gölgeliyor** — `home/shell/fish.nix:24`. fish'in kendi `open` işlevi var (`type -t open` → function; `xdg-open` sarmalayıcısı). abbr komut konumunda argümandan bağımsız genişlediği için `open belge.pdf` yazınca `nautilus . belge.pdf` çalışır. **Öneri:** `o` ya da `files` gibi başka bir ad.

**[Düşük] tmux `bind s` varsayılan oturum seçicisini (`choose-tree -Zs`) gölgeliyor** — `home/shell/tmux.nix:21`. `prefix w` hâlâ ağaç görünümünü açıyor, `sessionX` (`C-k`) dizin tabanlı geçiş sağlıyor; kayıp küçük.

**[Düşük] Varsayılan uygulamalar bildirimsel değil** — `xdg.mimeApps.enable = false` (`nix eval`); `~/.config/mimeapps.list` imperatif: http/https/html `zen-beta.desktop`, `about`/`unknown` `brave-origin.desktop`, `[Added Associations]`'ta kurulu olmayan `firefox.desktop`. **Öneri:** `xdg.mimeApps.defaultApplications` ile bildirimsel tanım.

**[Düşük] GitHub Copilot AppImage'ı `~/Downloads`'tan çalıştırılıyor** — `usr/github-copilot.nix:9,18-19`. Sabit adlı dosyaya `chmod u+x` verip `appimage-run` ile çalıştırıyor. Gerekçe (kendini yerinde güncelleme) geçerli; tehdit aynı kullanıcı süreci olduğu için Düşük. Ancak `~/Downloads` tarayıcıların dosya bıraktığı yer; **öneri:** dosyayı `~/.local/share/github-copilot/` gibi ayrı bir dizine taşıyın.

**[Düşük] Steam modülü: açık portlar ve tekrarlanan donanım sabitleri** — `usr/steam.nix:13-14` (`remotePlay.openFirewall`, `localNetworkGameTransfers.openFirewall`) yorumla gerekçeli ama kalıcı açık. `:23-24` `1002:1114`, `2560x1600`, `165` doğru değerler (`lspci` doğruladı), fakat iGPU kimliği `lib/gamerun.nix:16`'da da, dGPU adresi `games.nix:74`'te (`0000:64:00.0`) ve `system/drivers/gpu.nix:56`'da (`PCI:100:0:0`) ayrı ayrı yazılı. Tek host olduğu için düşük risk. **Öneri:** PCI kimliklerini `lib/` altında tek bir donanım kaynağına toplayın.

**[Düşük] chaotic substituter yalnız `steam` kapısının arkasında** — `usr/steam.nix:48-52`. `proton-cachyos`'u `usr/dlss5.nix:14` de kullanıyor ve o ayrı bir kapı (`configuration.nix:62`). `steam` kapatılıp `dlss5` açık kalırsa önbellek tanımı düşer ve Proton yerelde derlenmeye kalkar. Önbellek anahtarının doğruluğu bu turda sınanmadı. **Öneri:** substituter'ı `system/nix.nix`'e taşıyın.

**[Düşük] Sabit kullanıcı yolları** — `home/shell/ghostty.nix:22`, `home/apps/games.nix:72`, `usr/github-copilot.nix:9`. `config.home.homeDirectory` ile türetilebilir (`backup.nix:9` bunu zaten yapıyor).

**[Öneri] tmux `historyLimit = 1000000`** — `home/shell/tmux.nix:10`. tmux geçmiş satırlarını tembel ayırır; bellek yalnız gerçekten dolan panelde harcanır. Gerekçe yorumu eklenmeli ya da 100 000 civarına indirilmeli.

**[Öneri] games.nix'teki ölçüm tarihçesi** — `home/apps/games.nix:23-52` (~30 satır). CLAUDE.md yorumlardaki ölçümleri açıkça gerekçe sayıyor ("Yeni ölçüm olmadan geri alma"), bu yüzden bu bir kusur değil. Okunurluk için en güncel karar ve ölçüm üstte kalıp eski tablolar kısaltılabilir. Rapordaki "FG kapalı ile 4x MFG çelişiyor" iddiası çürütüldü: `:48-51` geçişi açıkça anlatıyor, kod (`GR_MFG=4`, `fg = "0"`) son kararla tutarlı.

**[Öneri] syncthing yorumunu netleştirin** — `home/apps/syncthing.nix:2`, `:9-10`. HM modülü (`modules/services/syncthing.nix:192-202, 429-446`) bildirilen nesneleri her başlangıçta aynı kimlikle POST ediyor; `override* = false` yalnızca bildirilmemiş (GUI'den eklenen) klasör/cihazların silinmesini kapatıyor. Yani yorum, `muzik` klasörüne GUI'de yapılan değişikliklerin ezildiği anlamında doğru; ama "GUI'deki paylaşım silinir" ifadesi GUI'den eklenen yeni klasörlerin de silindiği gibi okunabiliyor.

**[Öneri] claude-desktop sürüm güncellemesi el ile** — `usr/claude-desktop.nix:1-3,10-14`. Güncelleme komutu yorumda var; `passthru.updateScript` eklenebilir.

**[Öneri] Küçük modüller** — `lollypop.nix`, `streamrip.nix`, `media.nix` tek paketlik dosyalar; birleştirilebilir ama ayrı Kor kapıları (`home.nix:23,31-32`) bu ayrımı haklı çıkarıyor. Deezer'ın resmî olmayan istemcisi ve streamrip'in ARL kullanımı kullanım koşulları açısından kullanıcının sorumluluğunda.

## Yorumlarla/belgelerle çelişen veya desteklenmeyen iddialar

| Konum | İddia | Sonuç |
|---|---|---|
| `home/apps/helium.nix:10` | Zorunlu politikalar NixOS modülüne gider | Kod HM'de tutuyor; Helium yalnız `/etc/chromium/policies`'i okuyor. **Çelişki; politikalar uygulanmıyor.** |
| `home/apps/helium.nix:1` | "sarmalayıcı NIXOS_OZONE_WL'i okur" | **Doğru**: sarmalayıcıda `${NIXOS_OZONE_WL:+${WAYLAND_DISPLAY:+--ozone-platform-hint=auto}}`. |
| `home/apps/backup.nix:2` | "eksikken zamanlayıcı sessizce atlar" | **Doğru**, journal 13-20 Ekim. |
| `home/apps/syncthing.nix:2` | "GUI'deki paylaşım silinir" | Bildirilen nesneler için doğru, GUI'den eklenen yeni klasörler için yanlış; ifade belirsiz. |
| `home/shell/kitty.nix:1` | "varsayılan terminal ghostty→kitty" | Doğru; ama ghostty yapılandırması ve servisi sürüyor. |
| `home/shell/ghostty.nix:21` | `custom-shader-animation = true` | Ghostty varsayılanı; shader tanımlıyken odakta sürekli döngü (belge yerelde okundu). |
| `home/apps/opencode-nim-catalog.js:3-7, 28` | "17 Eyl 2026: NIM 82 model" | Önbellek (`fetched` 19 Eyl) 82 kimlik içeriyor, models.dev 105, 56'sı models.dev'de yok: **sayılar tutarlı**. Davranış her açılışta canlı listeye dayandığından eski sayı yalnız yorumu etkiliyor. |
| `home/apps/games.nix:48-51` | FG kapalı en akıcı / MFG 4x'e geçildi | Çelişki değil, geçişin tarihçesi; kod son kararla uyumlu. FPS tabloları (CSV repo dışında) **doğrulanamadı**. |
| `home/apps/games.nix:1` | "mc-run ve emu-run gamerun'a dayanır" | Doğru; kapılar bu yüzden bağımsız değil. |
| `home/apps/antigravity.nix:2` | "Gemini CLI 18 Haz 2026'dan beri AI Pro'ya kapalı" | Harici iddia; **doğrulanmadı**. |
| `usr/netflix.nix:1` | "Zen'de 1080p+ DRM çalışmıyor" | **Doğrulanmadı** (tarayıcı içi test gerekir). |
| `home/shell/fish.nix:65-67` | Entegrasyonları açıkça yazmak drvPath'i değiştirmiyordu | Yeniden ölçülmedi. |

## Sadeleştirme / silinebilecekler

- **ghostty** (`home/shell/ghostty.nix`, `ghostty/cursor-trail.glsl`, `hyprland/default.nix:98-113`, `theme-sync.nix:63`): kullanılmıyorsa kapı arkasına alın ya da kaldırın.
- **helium `policies` bloğu** (`helium.nix:11-15`): `programs.chromium.extraOpts`'a taşınınca silinir.
- **`t = topgrade`** (`fish.nix:28`): ölü.
- **`grep`/`find` takma adları** (`fish.nix:33-34`): kaldırın ya da `abbr`'a çevirin.
- **Kopyalanmış mutable-config aktivasyonları** (`minecraft.nix:28-38`, `vesktop.nix:15-28`): tek yardımcıya.

## Öncelikli yapılacaklar (en fazla 5)

1. **Yedeği çalıştırın veya kapatın:** `rclone config` ile `gdrive` remote'unu kurun (`backup.nix:3`), ilk `restic-gdrive snapshots` ve `restic check`; kurulana kadar `kor.apps.backup`'ı kapatın. Kurmadan önce `.venv` ve Wine öneklerini dışlayın.
2. **helium politikalarını `/etc/chromium/policies`'e taşıyın:** `system/desktop/theme.nix:16-19`'daki `programs.chromium.extraOpts`'a ekleyip HM bloğunu silin.
3. **fish `grep`/`find` takma adlarını kaldırın** (`fish.nix:33-34`); `open` ve `t` kısayollarını düzeltin.
4. **`gamerun`'ı mc-run/emu-run'da store yoluna bağlayın** (`minecraft.nix:9`, `emu.nix:11-12`) ve chaotic substituter'ı `system/nix.nix`'e taşıyın.
5. **ghostty'yi kapı arkasına alın** ve `xdg.mimeApps`'i bildirimsel yapın.

## Yapılandırılmış özet

- **Ölçülen/okunan:** `fish -i -c exit` ~40 ms; restic journal 13-20 Ekim; helium ikilisindeki politika yolu; zen `distribution/policies.json`; jcode ikilisi profilde; brave `.desktop` içerikleri; fish takma ad davranışı; NIM önbelleği ile regex denemesi; ev dizini boyutları.
- **Doğrulanamadı:** Netflix/DRM iddiası, Antigravity/Gemini harici iddiası, games.nix FPS tabloları, chaotic önbellek anahtarı.
- **Sır:** `secrets/opencode.env` ve `gdrive.pass` içerikleri okunmadı; yalnız varlık, izin ve `.gitignore` kapsamı.
- **Puan:** 7/10.

## Doğrulama notu

Doğrulama tarihi: 2026-10-20. Şüpheci ikinci tur; önceki "Doğrulama notu" (zayıf model) da sınandı ve bu bölümle değiştirildi. Yalnız salt-okunur işlemler yapıldı: bu rapor dışında dosya değiştirilmedi, git yazma, rebuild, switch, sudo ya da derleme yok. Sır değerleri okunmadı.

### Doğrulanan
- **Yedek atlanıyor (Orta):** `rclone.conf` ve `~/.config/rclone/` yok; journal 13 Ekim'den 20 Ekim'e kadar her gün "skipped, unmet condition". Önceki not yalnız 17-20 Ekim'i görmüştü; atlama en az 13 Ekim'den beri sürüyor. Zamanlayıcı etkin.
- **helium politikaları (Orta), önceki nottan güçlü kanıtla:** önceki not "okunup okunmadığı doğrulanmadı" diyordu. Helium ikilisinde gömülü tek yol `/etc/chromium/policies`; upstream NixOS modülü de oraya yazıyor; `~/.config/helium/policies` hiç okunmuyor. "Uygulanmayabilir" değil, **uygulanmıyor**.
- mc-run/emu-run `gamerun` bağımlılığı; `topgrade` yok; `open` ve `bind s` gölgelemeleri; `mimeapps.list`'teki `firefox.desktop` artıkları; mutable-config kalıbının iki kopyası; Copilot `chmod u+x`; Steam sabitlerinin doğru ama tekrarlı olduğu (`lspci`: dGPU `0000:64:00.0`, iGPU `1002:1114`); kabuk başlangıcı ~40 ms.

### Çürütülen veya düzeltilen
- **"Zen politikaları doğrulanmadı" [Orta] silindi:** zen paketinde `lib/zen-bin-1.23.1b/distribution/policies.json` iki politikayı içeriyor; Firefox'un standart, güvenilir yolu. Bulgu başlığındaki "Chromium" da yanlıştı.
- **"jcode tarball düzeni doğrulanamadı" silindi:** paket derlenmiş ve profilde (`/nix/store/r4d245…-jcode-0.98.1/bin/jcode`, 166 MB); `installPhase` yolu doğru.
- **"brave-origin iki `.desktop` girdisi" silindi:** `com.brave.Origin.desktop`'ta `NoDisplay=true` var; başlatıcıda iki kez görünmüyor.
- **NIM `NON_CHAT` regex'i [Orta → Öneri seviyesinin de altında, silindi]:** 19 Eyl önbelleğindeki 82 kimlikten models.dev'de olmayan 56'sına regex uygulandı; elenen 23 kimliğin hepsi embedding, güvenlik, parse, çeviri, ödül ya da görsel-dil modeli. Kodlama ajanı için kaybedilen sohbet modeli yok. "Tam kimlik/başlangıç eşleşmesi" önerisi alt dize desenlerini (`embed`, `guard`) bozacağı için yanlıştı. Yorumdaki sayılar önbellekle birebir tutuyor; davranış canlı listeye dayanıyor.
- **"Netflix komutu PATH'te yok" (önceki notun eklemesi) çürütüldü:** `/run/current-system/sw/bin/netflix-via-google-chrome` ve `.desktop` girdisi mevcut.
- **Tarayıcı yığını Orta → Düşük:** her tarayıcı Kor Merkezi'nden kapatılabilir; Chrome DRM gerekçeli, Chromium claude-voice'un iç bağımlılığı. Kod kusuru değil, tercih.
- **ghostty Orta → Düşük:** ghostty çalışmıyor; tarayıcı bulgusuyla örtüşüyordu. Önceki notun "odak dışında kare iddiası çürütüldü, belge yerelde doğrulanamadı" ifadesi düzeltildi: belge `ghostty +show-config --default --docs` ile yerelde okundu; `true` odaktaki yüzeyde sürekli döngü demek, yani shader tanımlıyken odakta gerçek bir CPU maliyeti var.
- **gamerun bağımlılığı Orta → Düşük:** `games.nix:1`'de belgeli, hata yüksek sesli, varsayılan kapılarda (hepsi açık, `nix eval`) tetiklenmiyor.
- **games.nix ölçüm tarihçesi Orta → Öneri:** CLAUDE.md ölçüm yorumlarını açıkça gerekçe sayıyor; `Documentation/`'a taşıma önerisi proje kuralıyla çelişiyordu. "FG kapalı / 4x MFG çelişkisi" çürütüldü.
- **syncthing yorumu Düşük → Öneri:** HM modülü bildirilen nesneleri POST ile eziyor; yorum o anlamda doğru, yalnız ifade belirsiz.
- **tmux `historyLimit` Düşük → Öneri:** tmux geçmişi tembel ayırır.
- **"Netflix DRM doğrulanmadı" bulgusu kaldırıldı:** kusur değil, doğrulanmamış iddia; tabloda duruyor.
- Önceki notun "yedek pil modunda da çalışmaz" eklemesi ayrı bulgu olmaktan çıkarıldı: `ConditionACPower` koddaki bilinçli tercih ve güçlü yönler arasında sayılıyor.

### Eklenen (raporun kaçırdığı)
- **[Orta] fish `grep → rg`, `find → fd` takma adları:** canlı denemede `grep -r` sessizce yanlış çıktı verdi (çıkış kodu 0), `find -name` hata verdi.
- **[Düşük] Yedek dışlama listesinin kaçırdıkları:** facefusion `.venv` 3,1 GB, `.assets` 1,4 GB, dlssnr Wine önekleri ~1,3 GB, claude-voice 733 MB.
- **[Düşük] chaotic substituter `steam` kapısına bağlı**, oysa `usr/dlss5.nix` de `proton-cachyos` kullanıyor; `steam` kapalı, `dlss5` açıkken yerel derleme riski.
- **helium için daha basit çözüm:** `system/desktop/theme.nix`'te zaten `programs.chromium.extraOpts` var ve Helium o dosyayı okuyor; yeni modül içe aktarmaya gerek yok.

### Puan
**7/10 (değişmedi).** Önceki notun 6 → 7 düzeltmesi korunuyor ama gerekçesi değişti: Yüksek bulgu yok, beş bulgu kanıtla çürütüldü, buna karşılık bir yeni Orta (fish takma adları) eklendi ve helium bulgusu "belki"den "kesin"e döndü. Branşın en önemli açığı hâlâ çalışmayan yedek.
