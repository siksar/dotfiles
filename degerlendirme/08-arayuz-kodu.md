# Özel arayüz kodu (QML, Python, JS)

Değerlendirme tarihi: 20 Ekim 2026. Yalnız okuma: depoda hiçbir izlenen dosya değiştirilmedi, commit/add/stash yapılmadı, derleme ya da switch çalıştırılmadı. Kor Merkezi `korctl` yalnızca `KOR_DRY=1` ve geçici `KOR_STATE`/`KOR_CONFIG` dizinleriyle çağrıldı (`doctor`, `state`). Sırlar (`secrets/`) incelenmedi.

Bu dosya ilk taslaktan sonra iki kez doğrulandı; son doğrulama, önceki doğrulama notunun da birkaç yanlışını düzeltti. Bulgu numaraları (F-1 … F-30) izlenebilirlik için korunmuştur; önem derecesi değişikliklerinin ve düzeltilen referansların ayrıntısı sondaki "Doğrulama notu" bölümündedir.

## Kapsam (incelenen dosyalar)

Tam okunanlar ya da ilgili bölümleri ayrıntılı okunanlar:

- `home/apps/kor-center/korctl.py` (1355 satır; ağırlıklı olarak 1-50, 120-360, 600-740, 830-1355 satır aralıkları)
- `home/apps/kor-center.nix` (183 satır, tamamı)
- `home/apps/kor-center/icon.nix` (yalnız başlık)
- `home/apps/kor-center/qml/Backend.qml` (ilgili işlev ve zamanlayıcılar: 40-270), `shell.qml` (1-110)
- `home/apps/kor-center/qml/OverviewPage.qml`, `BuildPage.qml`, `FieldRow.qml`, `KeybindsPage.qml`, `RulesPage.qml`, `Sidebar.qml`, `Toasts.qml`, `Tip.qml` (zamanlayıcı ve yardımcı işlev taraması)
- `lib/kor/default.nix` (82 satır, tamamı), `lib/kor/schema.json` (tip ve alan istatistikleri), `lib/kor/settings.json`
- `home/desktop/hyprland/kairos/*.qml`, `lib.js` (dosya düzeyi ve içe aktarma taraması; `Sys.qml` ve `Launcher.qml` ilgili bölümleri), `kairos.nix` (ilgili 38-95 satırları)
- `home/desktop/hyprland/lyrics/Main.qml` (ilgili bölümler: 50-140, 190-275, 290), diğer lyrics QML dosyaları yalnız taranmış
- `home/desktop/hyprland/ryoku-bridge/clip.qml` (yalnız taranmış), `clipd.py` (tamamı, 374 satır)
- `home/desktop/hyprland/claude-voice/voice.py` (1-120, 190-360), `session.js` (190-210, 280-318), `panel.js` (tamamı, 53 satır)
- `home/desktop/hyprland/scripts.nix` (263-297, claude-voice derivasyonu), `ryoku-bridge.nix` (clipd birimi)
- Karşılaştırma için: Ryoku'nun Go pano daemon'u (`ryoku/shell/ipc/clipboard.go`, flake girdisi store yolu)
- Kapsam dışı bağlam: `system/kernel/sched.nix` ve `system/arch/aerox16/mux.nix` (polkit kuralları), `system/nix.nix`, `system/init/limine.nix`, `system/kernel/power.nix` (lib/kor tüketicileri, yalnız bağlam)

Doğrulama komutları:

- `python3 -c "ast.parse(...)"`: `korctl.py` ve `clipd.py` ayrıştırıldı. `voice.py` ayrıştırılamadı (aşağıdaki F-7; şablon `@session_js@` içeriyor).
- `ruff` sistemde yok; `py_compile` `__pycache__` yazacağı için kullanılmadı.
- `KOR_DRY=1 KOR_STATE=... KOR_CONFIG=... python3 -I korctl.py doctor`: `{"ok": true, "fields": 201, "prefixConflicts": [], "badDefaults": [], "problems": [], ...}` (son doğrulamada yeniden çalıştırıldı, aynı sonuç).
- `korctl state` süresi (3 ölçüm): 0,058 / 0,059 / 0,063 sn. `korctl sys` bütün olarak çalıştırılmadı; bileşenleri ayrı ölçüldü: `git --no-optional-locks status --porcelain` < 0,01 sn (3 ölçüm), `powerprofilesctl get` 0,09 sn, Python başlangıcı 0,02 sn.
- `clipd.py` `serve` işlevi, gerçek kaynaktan `ast` ile çıkarılıp sahte okuyucu/yazıcıyla çalıştırıldı: ilk istek bozuk JSON → `UnboundLocalError`, hiçbir yanıt yazılmadı; geçerli istekten sonra gelen bozuk istek → yanıtta önceki isteğin `"id": 7` değeri.
- Host kontrolleri (salt okuma): `/sys/bus/pci/devices/0000:64:00.0` mevcut (vendor `0x10de`, sınıf `0x030000` = RTX 5060); `0000:00:18.3/hwmon` adı `k10temp`; `/sys/class/power_supply/ACAD` mevcut; `127.0.0.1:9333` Chromium tarafından dinleniyor ve `claude-voice` servisi etkin (`ss -ltnp`); kök dosya sistemi şifresiz ext4 (`lsblk`); canlı pano deposunda 60 kayıt, `lastPrune` yok; `~/.config/ryoku/shell.json` içinde `"pruneWeekly": false`; `kor-night-on/off` geçici zamanlayıcıları artık yok, yalnız kalıcı `kor-night-start/end` var.
- `sh -c "false; echo; echo '... '\$?'...'"` → `0` (F-29).

Test dosyası: UI kodu için (korctl, clipd, voice, QML) hiçbir test dosyası yok (`git ls-files` içinde `test_*`, `*_test.*`, `*.test.*`, `*.spec.*`, `tests/` yok). `scripts/verify-context.sh` `korctl doctor` çağırmıyor.

## Genel yargı

Kor Merkezi ve arka ucu (`korctl.py` + `lib/kor`) bu branşın en olgun parçası. Tek kaynak (`schema.json` + `settings.json`) hem Nix hem Python tarafında doğrulanıyor; Lua'ya giden değerler `to_lua`/`lua_str` ile kaçışlanıyor; JSON ve canlı katman dosyaları geçici dosya + rename ile yazılıyor; `settings.json` `flock` ile serileştiriliyor; yetkili işler (`pkexec`, `nh clean`) değerleri kabuk metnine gömmeden argv olarak geçiriyor. `KOR_DRY`, `KOR_STATE` gibi ortam değişkenleriyle test kancaları da düşünülmüş; ancak bunların üzerine yazılmış bir test seti yok ve iki dildeki doğrulama şimdiden ayrışmış (F-8).

Asıl zayıflıklar: (1) gizlilik — pano geçmişi şifresiz diskte süresiz duruyor ve Ryoku'nun haftalık budama ayarını yok sayıyor (F-2); claude.ai oturumunu tutan Chromium'un CDP portu loopback'te kimliksiz açık (F-3); (2) kopyalanmış ve artık kullanılmayan kod (Kairos `Island.qml` zinciri, 996 satır; üç ayrı `fold`, ikisinde `İ` hatası); (3) UI içine dağılmış donanım ve kullanıcı sabitleri (tek host olduğu için risk düşük); (4) küçük doğruluk hataları: clipd bozuk JSON çöküşü (F-1), `cmd_terminal`'in her zaman 0 gösterdiği çıkış kodu (F-29), arama `fold`'unun `İ` ile başlayan etiketleri bulamaması (F-30). Kritik ya da yüksek bir açık bulunmadı; root yetkili eylemler parola (`pkexec`) arkasında ve polkit'te geniş bir muafiyet yok.

Puan: **7,0 / 10** (ilk taslak 6,5). Kor arka ucunun güvenli tasarımı ve doğrulama disiplini yüksek puan alıyor; pano saklama politikası, CDP portu, test eksikliği ve çift doğrulamanın ayrışması puanı düşürüyor.

## Güçlü yönler

- **Tek kaynak ve iki tarafta doğrulama**: `lib/kor/schema.json` alan tiplerini, aralıkları ve varsayılanları tutuyor; `korctl.py` `validate` (128-231) ve `lib/kor/default.nix` `okType` (21-40) benzer kuralları uyguluyor (ayrışmalar için F-8). Tipi tutmayan değer derlemeyi durdurmuyor, `lib.warn` ile varsayılana düşüyor (`default.nix:50`).
- **Lua enjeksiyonu kapalı**: `lua_config_for` yolu şemadan alıyor, değer `to_lua` ile yazılıyor; `lua_str` (korctl.py:314-316) ters eğik çizgi, tırnak, yeni satır ve kontrol karakterlerini (`\ddd` ondalık kaçışıyla) kaçışlıyor; `live.lua` yalnız `return <tablo>` olarak yazılıyor.
- **Dize girdileri kabuğa girmiyor**: `kitty_conf` öncesinde `string`/`monitorMode` tipi yeni satırı reddediyor (korctl.py:154-156); duvar kağıdı adı regex ve uzantı ile sınırlı ve `lib/wallpapers` içinde dosya olmak zorunda (korctl.py:147-153).
- **Atomik yazım ve kilit**: `atomic_write` (korctl.py:62-67), `settings_lock` (505-513), `ops start` kilidi (1059).
- **Yetkili işler parola arkasında ve argv ile**: `pkexec` yardımcısı (korctl.py:1196-1198) betiği sabit tutup değerleri `$1`, `$2` olarak geçiriyor; `gc` `nh clean all` argümanlarını da argv olarak alıyor. polkit'te genel bir muafiyet yok; `sched.nix:193-200` ve `mux.nix:48-56` yalnız belirli birimleri kapsıyor.
- **Uzun işler GUI'den bağımsız**: `ops start` işi `systemd-run --user` birimine veriyor (korctl.py:1062-1078); GUI kapansa da sürüyor ve günlük dosyasından izlenebiliyor. `@@PROG`/`@@STEP`/`@@DONE` protokolü açık ve ayrıştırılabilir.
- **Lyrics**: `lrclib.net` sorgusu `encodeURIComponent` ile kuruluyor (Main.qml:253-258); 50 ms ve 250 ms saat zamanlayıcıları yalnız panel açıkken çalışıyor (`clockLive = playing && needClock`, `needClock: root.openOn !== ""`).
- **clipd gizlilik ve izin ayarları**: parola yöneticisi ipucu (`x-kde-passwordManagerHint`) için kayıt dışı bırakma var (clipd.py:49, 319); veri dizinleri 0700, dosyalar 0600 (63-77); soket 0600 (366; `XDG_RUNTIME_DIR` zaten 0700); `die_with_parent` ile `wl-paste` sahibiyle birlikte ölüyor; `clipboard.clear` yıldızsız kayıtların dosyalarını diskten de siliyor (`clear` → `drop_files`, 219-228).
- **Ortam değişkenleri ile test edilebilirlik**: `KOR_REPO`, `KOR_STATE`, `KOR_CONFIG`, `KOR_KITTY_LIVE`, `KOR_DRY` (korctl.py:23-40). `doctor` komutu şema ve varsayılan tutarlılığını kontrol ediyor (611-623); çalıştı ve temiz döndü.
- **Quickshell Process kullanımının çoğu argv tabanlı**: `Launcher.qml:170` (`execDetached` argv dizisi) ve `Backend.qml:87` (`Env.korctl.concat(args)`) kullanıcı girdisini shell metnine gömmüyor.
- **Sayfa yükleme tembel**: Kor Merkezi sayfaları `Loader` ile yükleniyor (`shell.qml:90-110`); Overview'in 5 sn zamanlayıcısı yalnız o sayfa yüklüyken var.

## Bulgular (önem sırasına göre)

Önem derecesi son doğrulamadan sonraki değeridir; ilk taslaktaki değer parantez içinde verilmiştir.

**[Orta] F-2 Pano geçmişi şifresiz diskte süresiz; Ryoku'nun budama ayarı yok sayılıyor** — `home/desktop/hyprland/ryoku-bridge/clipd.py:31-32` (`MAX_ENTRIES = 100`, `MAX_BYTES = 10 << 20`), `:101-105` (`persist` → `index.json`, 0600), `:138-175` (`ingest`/`build` → `data/<hash>.bin`), `:49` ve `:319` (yalnız `x-kde-passwordManagerHint` filtresi). Kök dosya sistemi şifresiz ext4 (`lsblk`), yani 100 kayda kadar düz metin pano içeriği (ipucu koymayan parola yöneticileri, terminalden kopyalanan anahtarlar) disk çalınırsa okunur. `lastPrune` alanı ölü değil: Ryoku'nun Go daemon'u (`ryoku/shell/ipc/clipboard.go:77, 135-139, 923-962`) `clipboard.pruneWeekly` ayarı açıkken yıldızsız geçmişi haftada bir siler ve zamanı bu alana yazar; clipd aynı depoyu paylaştığı için alanı yalnız taşıyor. Eksik olan: clipd bu budamayı hiç uygulamıyor, docstring'deki "Kurallar Go'dakiyle aynı" (clipd.py:15-17) bu açıdan eksik. Canlıda `pruneWeekly: false`, depoda 60 kayıt. Öneri: clipd'de `pruneIfDue` eşdeğerini `~/.config/ryoku/shell.json`'daki ayarla uygulamak (alanı kaldırmak değil), ayarı açmayı düşünmek; ekran kilidinde yıldızsız geçmişi temizleme seçeneği.

**[Orta] (eski: Orta, önceki doğrulamada Düşük) F-3 claude-voice CDP portu (9333) kimliksiz ve sürekli açık** — `home/desktop/hyprland/claude-voice/voice.py:53` (`PORT = 9333`), `:315-316` (`--remote-debugging-port`, `--remote-debugging-address=127.0.0.1`), `:107` (`/json`), `:346` (`/json/version`), `:198` (`Browser.grantPermissions` `audioCapture`). Canlıda port dinleniyor ve servis etkin. Loopback TCP portu yalnız aynı kullanıcıya değil makinedeki her UID'ye açıktır; CDP üzerinden çerezler okunup claude.ai hesabı ele geçirilebilir, sohbetler okunabilir. Önceki notun "aynı kullanıcı tehdit modeli" gerekçesi bu yüzden eksik: örneğin `nixbld*` kullanıcılarıyla koşan sabit çıktılı (FOD) derlemeler CppNix'te ana makinenin ağ ad alanını paylaşır (bu yol canlı denenmedi). Tarayıcı içi saldırılara karşı Chromium'un Host/Origin denetimi koruma sağlıyor; risk yerel süreçlerle sınırlı. Öneri: `--remote-debugging-pipe` (CDP'yi dosya tanımlayıcısı üzerinden, ağsız) ya da en azından rastgele port; `voice.py` tek süreç olduğu için pipe geçişi yapılabilir.

**[Orta] F-8 Nix ve Python'da tip doğrulaması çift ve şimdiden ayrışmış** — `lib/kor/default.nix:21-40` (`okType`) ve `korctl.py:128-231` (`validate`) aynı şemayı iki dilde ayrı uyguluyor; `doctor` yalnız Python tarafında şema varsayılanlarını sınıyor, Nix tarafını ya da `settings.json`'u iki tarafta karşılaştırmıyor. Mevcut ayrışmalar: `string`/`monitorMode` için Python yeni satırı reddediyor, Nix kabul ediyor (`default.nix:27, 33` ↔ `korctl.py:154-156`); `wallpaper` için Python uzantı (`jpe?g|png|webp|svg`) ve dosya şartı arıyor, Nix herhangi bir var olan adı (dizin dahil) kabul ediyor (`default.nix:31-32` ↔ `korctl.py:147-153`); `binds` için Python `action`'ı dört değere normalize ediyor, Nix her öznitelik kümesini kabul ediyor (`default.nix:38` ↔ `korctl.py:184-201`). Elle düzenlenmiş `settings.json` böylece GUI'nin reddedeceği değerlerle derlenebilir. İlk taslağın ve önceki notun "bilinmeyen tip sessizce varsayılana düşer" iddiası yanlış: `… or false` (satır 40) `okType`'ı yanlış yapar ve satır 50'deki `lib.warn` uyarıyı tip adıyla basar. Öneri: kuralları `schema.json`'da tek yerde (regex, izinli değerler) tanımlamak ya da `doctor`'a iki tarafı karşılaştıran bir kontrol eklemek.

**[Orta] F-11 Test yok; saf fonksiyonlar ve `doctor` kapıda değil** — depoda UI tarafı için test dosyası yok. `korctl` ve `clipd` içinde `validate`, `to_lua`, `lua_str`, `norm_mods`, `fnv64a`, `History.call` gibi saf ya da kolay yalıtılan işlevler var. `korctl.py` ve `clipd.py` `writeShellApplication` + `python3 dosya.py` ile çalıştırıldığı için derlemede lint de görmüyor (yalnız `voice.py` `writePython3Bin` ile flake8'den geçiyor). `scripts/verify-context.sh` `korctl doctor` çağırmıyor. Öneri: en ucuz adım `KOR_DRY=1 korctl doctor`'u `verify-context.sh`'a eklemek; ardından `validate`/`to_lua`/`lua_str` ve clipd `serve` için birkaç `pytest` vakası (F-1 ve F-8 türü hataları yakalar).

**[Düşük] (eski: Orta) F-1 clipd soketinde bozuk JSON ilk istekte bağlantı işleyicisini sonlandırıyor** — `home/desktop/hyprland/ryoku-bridge/clipd.py:279` (`args = json.loads(raw)`) ve `:286` (`if isinstance(args, dict) …`). JSON hatası `except Exception` ile yakalanıyor (`:284`) ama `args` atanmadığı için `:286`'da `UnboundLocalError` oluşuyor; dış `except (ConnectionError, ValueError)` (`:292`) bunu yakalamıyor. Gerçek `serve` koduyla yeniden üretildi: ilk istek bozuksa yanıt yazılmadan bağlantı kapanıyor (istemci EOF alır, asılı kalmaz); aynı bağlantıda geçerli bir istekten sonra gelen bozuk istekte önceki isteğin `id`'si yanıta yazılıyor. Tek istemci yerel `clip.qml` ve geçerli JSON gönderiyor; pratik etki çok küçük. Öneri: `args = {}` ön ataması.

**[Düşük] (eski: Orta) F-9 Kairos QML'de ölü bileşen zinciri (996 satır)** — `kairos.nix:54` (`cp ${./kairos}/*.qml ${./kairos}/*.js`) tüm dosyaları kopyalıyor. Referans zinciri: `island.qml` (giriş; `kairos.nix:55` ile `hypr-island.qml`) `H.Sys`, `H.KorSettings`, `H.Bar`, `H.Launcher` kullanıyor (`island.qml:23, 25, 79, 89`); `Bar.qml:48` `KorBar`'ı örnekliyor. `Island.qml` (453) hiçbir yerde örneklenmiyor; yalnız kendi içinde `Workspaces` (`:188`) ve `ControlPanel` (`:330`) kullanıyor. `ControlPanel.qml` (166), `Workspaces.qml` (114), `StatChip.qml` (50), `SliderRow.qml` (127) ve `Tile.qml` (86) yalnız bu zincirde kullanılıyor; `KorBar.qml`'deki `Tile` örnekleri (746, 752, 1126, 1156) dosyanın kendi satır içi `component Tile` tanımına (`:284`) gidiyor. Toplam 453+166+114+50+127+86 = 996 satır. `Bar.qml:4` kararı belgeliyor ama dosyalar silinmemiş. Önem düşürüldü: QML türleri yalnız kullanıldıklarında yüklendiği için çalışma zamanı etkisi yok; yük yalnız bakım ve okuma. Öneri: altı dosyayı silmek, `kairos.nix:54`'ü daraltmak, ardından `hypr-island` derlemesiyle doğrulamak.

**[Düşük] (eski: Orta) F-4 Root olarak çalıştırılan store yolu `/nix/store` önekiyle doğrulanmıyor** — `korctl.py:1129-1180` (`nix_build` → `path[-1]`), `:1244-1250` (`pkexec('"$1/bin/switch-to-configuration" test', path)`; yol argv ile geçiyor). Yol aynı süreçteki `nix build --print-out-paths` çıktısından geliyor ve kullanıcı zaten parolayla yetki veriyor; kontrolün güvenlik kazancı yok denecek kadar az, yalnız boş/garip çıktıya karşı sağlamlık sağlar. Öneri: `startswith("/nix/store/")` kontrolü.

**[Düşük] (eski: Orta) F-5 Overview yüklüyken her 5 sn `korctl sys`** — `OverviewPage.qml:14` (5 sn, `triggeredOnStart`), `Backend.qml:123` (`refreshSys`), `korctl.py:688-731` (`git status --porcelain`, `git branch`, `git log`, `powerprofilesctl get`, `systemctl --user is-active`, `flake.lock`, `gens_list`). Bileşen ölçümü: `git status` < 0,01 sn, `powerprofilesctl` 0,09 sn, Python başlangıcı 0,02 sn; tahmini toplam ~0,15-0,2 sn/5 sn. Sayfa `Loader` ile yüklendiği için başka sayfadayken çalışmıyor. Ancak zamanlayıcı pencere görünürlüğüne bağlı değil: süreç tek örnek olarak kalıp pencere gizlenirse (`shell.qml:23` `win.visible = true` ile yeniden gösterme tasarımı) yoklama sürebilir; bu durum canlı denenmedi. Öneri: `running: win.visible`'a bağlamak ve `git` bilgisini 30-60 sn'de bir, `--no-optional-locks` ile almak.

**[Düşük] (eski: Orta) F-6 `git commit -a` UI'de açıkça seçilebilen bir mod** — `korctl.py:1004` (`git commit -a`), varsayılan dal `:1006-1007` yalnız `settings.json`'u pathspec ile commit ediyor. GUI `OverviewPage.qml:346` "Yalnız Kor ayarları" (varsayılan) ve "Tüm değişiklikler" sunuyor; `:361` yalnız "all" modunda `--all` gönderiyor. Ek ayrıntı: `-a` izlenmeyen yeni dosyaları almadığı için etiket ("Tüm değişiklikler") yanıltıcı; flake yalnız izlenen dosyayı gördüğü için kullanıcı yeni dosyayı commit ettiğini sanabilir. Öneri: commit öncesi dosya listesini gösteren onay; etiketi "İzlenen tüm değişiklikler" yapmak.

**[Düşük] (eski: Orta) F-10 Donanım ve kullanıcı sabitleri UI'ye dağılmış** — `Sys.qml:254` (`0000:64:00.0` = RTX 5060), `Sys.qml:260` (`0000:00:18.3` = k10temp), `korctl.py:45` (`MOUSE = "Glorious Model I"`), `korctl.py:426`, `kor-center.nix:98,115`, `korctl.py:720` (`ACAD`), `korctl.py:35`, `kor-center.nix:14`, `lib/kor/default.nix:75` (`/home/zixar`), `korctl.py:1214` (`home-manager.users.zixar`). Depo tek host olduğu için pratik etki sınırlı; host yolları mevcut. Öneri: değerleri host yapılandırmasından tek yerde enjekte etmek; öncelik düşük.

**[Düşük] (eski: Orta) F-12 `session.js` ve `panel.js` gözlemcileri** — `session.js:298-301` (`document`, `subtree`, `childList`, `characterData`, `attributes` + `attributeFilter: ['data-placeholder', 'data-is-streaming', 'class']`), `:291-295` (120 ms debounce), `:201` (`signature` → `innerHTML.length`). Debounce olduğundan serileştirme saniyede en fazla ~8 kez. `panel.js:39` `check` debounce'sız ama ucuz (`querySelector` + gerektiğinde `ResizeObserver`). Öneri: `signature` için `innerHTML` yerine `textContent` uzunluğu + sınıf; `check` için `requestAnimationFrame` birleştirmesi.

**[Düşük] (eski: Orta) F-13 Hareket azaltma tercihi bu sayfada geçersiz kılınıyor** — `panel.js:47-51`. Yorum (`:42-46`) bilinçli olduğunu söylüyor; uzantı yalnız `claude-voice`'un kendi Chromium profilinde yüklü (`scripts.nix:268-286` ve `voice.py:317` `--load-extension`), başka tarayıcıya dokunmuyor. Etkilenen tek kişi ayarı veren kullanıcının kendisi. Öneri: panelin kendi geçişlerini muaf tutmak, sayfa genelini değiştirmemek.

**[Düşük] F-14 `hypr_eval` başarı kontrolü kırılgan** — `korctl.py:354-356` (`return r.returncode == 0 and "ok" in (r.stdout or "ok")`). Boş stdout başarı sayılıyor; dolu stdout'ta yalnız "ok" alt dizgisi aranıyor, bu yüzden "token", "lookup", "hook", "broken" gibi kelimeler içeren bir hata iletisi de başarı sayılır. Öneri: beklenen yanıtı tam karşılaştırmak (ör. `stdout.strip() in ("", "ok")`).

**[Düşük] F-15 `cmd_terminal` sudo yedeği** — `korctl.py:848-866`. Yedek yol kitty içinde `sudo` ile parola sorar (tasarım gereği, pkexec çıkmazsa). `printf` satırında `{path}` ve `{a.what}` tek tırnak içinde (`:863`); `path` `realpath` ile store yolu, `a.what` argparse `choices=["test","switch","boot","rollback"]` ile sınırlı (`korctl.py:1334`). Risk yok denecek kadar az. Öneri: `printf '%s'` ile yolu biçim dizgisinin dışına almak. Aynı satırdaki çıkış kodu hatası için F-29.

**[Düşük] F-16 Chromium `Preferences` atomik olmayan yazımla değiştiriliyor** — `voice.py:246-264` (`clean_profile`, `open(prefs, "w")`). Chromium kapalıyken çalışıyor; yazım sırasında çökme profili bozabilir. Öneri: geçici dosya + `os.replace`.

**[Düşük] F-17 `kor-night` geçici zamanlayıcı temizliği artık gereksiz** — `kor-center.nix:177-182` (`home.activation.korNightTransient`). Canlıda `kor-night-on/off` birimleri yok, yalnız kalıcı `kor-night-start/end` var. Öneri: aktivasyon adımını kaldırmak.

**[Düşük] F-18 Boşta uyanma noktaları (ölçülmedi)** — `lyrics/Main.qml:60` (1 sn `repick`, yalnız JS), `kairos/KorSettings.qml:74-79` (2 sn `liveFile.reload()`), `kairos/Sys.qml:65-71` (30 sn `netProc`, yalnız panel kapalıyken), `kairos/Sys.qml:73-78` (60 sn `nightProc`). Hepsi düşük frekanslı; güç ölçümü yapılmadı. Öneri: `repick` için yalnız `Mpris.players` sinyali; `KorSettings` yoklamasını izleme başarısızsa açmak.

**[Düşük] F-19 `Sys.qml` blockLoading ve tek seferlik `sh -c` glob** — `Sys.qml:252-254, 257` (`FileView { blockLoading: true }`) ve `:258-262` (tek seferlik `sh -c "echo …hwmon*…"`). Küçük sysfs/proc dosyaları; maliyet ihmal edilebilir.

**[Düşük] F-20 Lyrics: parça ve sanatçı bilgisi üçüncü tarafa gidiyor** — `lyrics/Main.qml:258` (`/api/get`) ve `:271` (`/api/search`). Sorgu her parça değişiminde (panel kapalıyken de, 700 ms debounce ile) gidiyor; kapatma anahtarı yok. Öneri: yalnız panel açılınca çekmek ya da bir kapatma ayarı.

**[Düşük] F-21 `nix_build` stdout okuması stderr döngüsünden sonra** — `korctl.py:1134-1180`. `--print-out-paths` çıktısı tek satır; pratikte takılma olmaz, teorik risk.

**[Düşük] F-22 `wl-paste --watch` 2 sn sabit aralıkla sınırsız yeniden başlatılıyor** — `clipd.py:332-344`. Wayland yoksa 2 sn'lik çatal döngüsü; birim zaten oturuma bağlı. Öneri: üstel geri çekilme.

**[Düşük] F-23 `doctor` koşulu okunaklı değil** — `korctl.py:618`. `not ok or (not same(...) and type not in (...))` olarak çözülüyor; mantık doğru, parantez eklenmeli.

**[Düşük] F-24 Üç ayrı `fold` işlevi** — `kairos/lib.js:11-14` (önce TR tablosu, sonra `toLowerCase` + NFKD), `kor-center/qml/Sidebar.qml:47-49`, `kor-center/qml/KeybindsPage.qml:24`. Davranışları farklı; bunun somut sonucu F-30. Öneri: tek ortak modül (lib.js'teki doğru sıralı sürüm).

**[Düşük] F-25 Büyük dosyalar** — `kairos/KorBar.qml` (1165 satır; satır içi `component Tile` :284), `kairos/Launcher.qml` (656), `kairos/Island.qml` (453, ölü, F-9), `lyrics/KorCard.qml` (437), `kor-center/qml/BuildPage.qml` (396). Öneri: `KorBar`'daki yardımcı bileşenleri ayrı dosyalara taşımak.

**[Düşük] F-26 `korctl` çağrısında zaman aşımı yok** — `kor-center/qml/Backend.qml:60-91`. Süreç bitince geri çağrı her durumda çağrılıyor (boş çıktıda `"boş yanıt"`); kaybolma yalnız korctl asılı kalırsa olur. stderr toplanmadığından Python izleri GUI'ye ulaşmıyor. Öneri: `Timer` ile zaman aşımı, stderr'in son satırlarını hata nesnesine eklemek.

**[Düşük] F-29 (yeni) `cmd_terminal` her zaman "çıkış kodu 0" yazıyor** — `korctl.py:863-864`: betik `{cmd}; echo; echo 'Bitti (çıkış kodu '$?'). …'` biçiminde; `$?` aradaki `echo`'nun kodunu okur, başarısız bir `switch-to-configuration` da "çıkış kodu 0" gösterir (`sh -c "false; echo; echo …\$?"` → 0). Öneri: `{cmd}; rc=$?; echo; echo "Bitti (çıkış kodu $rc)…"`.

**[Düşük] F-30 (yeni) Kor Merkezi araması `İ` ile başlayan etiketleri küçük harfli sorguyla bulamıyor** — `Sidebar.qml:47-49` ve `KeybindsPage.qml:24` önce `toLowerCase()` uyguluyor; JS'de `"İ".toLowerCase()` = `"i̇"` (i + U+0307 birleşen nokta) olduğundan sonraki `.replace(/İ/g, "i")` hiç eşleşmiyor ve etiket `"i̇mleç"` → `"i̇mlec"` olarak kalıyor; `"imlec"` sorgusu eşleşmiyor. Şemada 13 etiket `İ` ile başlıyor (`İmleç` ×5, `İnşa`, `İnternet`, `İndirme`, `İvme`, `İç`, `İçerik`, `İki`, `İnce`). Anahtarlar İngilizce olduğundan yedek eşleşme de çoğu zaman yok. `lib.js` aynı sorunu TR tablosunu önce uygulayarak çözüyor. Öneri: `lib.js`'teki `fold`'u ortak kullanmak.

**[Öneri] (eski: Düşük) F-7 `voice.py` kaynak olarak ayrıştırılamıyor** — `voice.py:49` (`SESSION_JS = @session_js@`), `scripts.nix:293-295` (`builtins.replaceStrings`). Editör ve `ast.parse` dosyayı okuyamıyor; ancak üç Python dosyası içinde derlemede flake8'den geçen tek dosya bu (`writePython3Bin`, `flakeIgnore = ["E501"]`). Öneri: yer tutucuyu dize içine almak (`SESSION_JS = json.loads("@session_js@")` benzeri) ya da JS'yi çalışma anında dosyadan okumak.

**[Öneri] F-27 `pkgsearch` için önbellek** — `korctl.py:930-934` (`nix search nixpkgs … --json`, `timeout=240`).

**[Öneri] F-28 `kor-center.nix` sabit depo yolu geri dönüşü** — `kor-center.nix:14`. Tek host için sorun değil; `korctl.py:35` ile birlikte tek tanıma indirilebilir.

## Yorumlarla/belgelerle çelişen veya desteklenmeyen iddialar

- **`clipd.py` docstring "Kurallar Go'dakiyle aynı"** (`:15-17`) — kayıt sınırı, tekilleştirme ve yıldız koruması aynı; Go'daki haftalık `pruneWeekly` budaması clipd'de yok (F-2).
- **`kill_strays` yorumu** — fonksiyon `claude-voice/voice.py:267-304` içinde. Yorum (`:274-276`): cmdline argümanları boşlukla ayrılmış olabilir; kod (`:283-288`) hem `\0` hem boşluk ayırıcıyı ele alıyor, tutarlı. Chromium'un başlığı yeniden yazması iddiası dış gözlem; doğrulanmadı.
- **`voice.py` "Boştaki işlemci yine %0 (sayfa durgun)"** (`voice.py:329`) — ölçülmedi.
- **`voice.py` "Hyprland render_unfocused düzeltmedi; bu üçü düzeltti"** (`voice.py:328`) — tarihsel deney notu; tekrarlanmadı.
- **`panel.js` motion yorumu** (`panel.js:42-46`) — claude.ai davranışı tarif ediliyor; dış davranış doğrulanmadı.
- **`Bar.qml:4` "Island.qml yerine KorBar.qml"** — karar doğru; `Island.qml` ve bağlı dosyalar hâlâ depoda ve kopyalanıyor (F-9).
- **`Sys.qml` gece yorumu "takvim sınırı (21:00/07:00)"** (`Sys.qml:72`) — canlı zamanlayıcı 01:30'da başlıyor (`kor-night-start.timer`); sınır ayardan geliyor, yorumdaki saatler bayat.
- **`lib/kor/default.nix:6` "imports'ta: pkgs'e dokunmaz"** — yalnız `lib` verildiğinde `builtJson` (satır 69) `pkgs` gerektiriyor; tembel değerlendirme sayesinde dokunulmadıkça sorun yok, yorum bunu açıkça söylemiyor.
- **`korctl.py` docstring "KOR_DRY=1 (yan etkili komutları çalıştırma, yalnız raporla)"** — `run()` ve `spawn()` içinde DRY kontrolü var; `op_run` ve `git commit` da DRY'yi ele alıyor. Destekleniyor.
- **`default.nix:11` "Tipi tutmayan değer derlemeyi DURDURMAZ"** — destekleniyor (`lib.warn`, satır 50); bilinmeyen tip de bu yoldan uyarı veriyor.
- **`clipd.py` `SECRET` yorumu "cliphist de böyle yapar"** (`clipd.py:48`) — dış karşılaştırma; doğrulanmadı.
- **`kor-center.nix:17` "hicolor 'kor-center'"** ve `icon.nix` "CC-BY 4.0" atfı — lisans dosyası aranmadı.

## Sadeleştirme / silinebilecekler

1. `home/desktop/hyprland/kairos/Island.qml` (453 satır) — hiçbir yerde örneklenmiyor (F-9).
2. `kairos/Workspaces.qml`, `kairos/ControlPanel.qml`, `kairos/StatChip.qml`, `kairos/SliderRow.qml`, `kairos/Tile.qml` — yalnız ölü zincirde kullanılıyor (F-9).
3. `kor-center.nix:177-182` `korNightTransient` aktivasyonu (F-17).
4. `Sidebar.qml` ve `KeybindsPage.qml` içindeki yerel `fold` kopyaları — `lib.js`'teki sürümle değiştirilebilir (F-24, F-30).
5. Nix ve Python'daki çift doğrulama (F-8): kurallar şemaya taşınırsa iki taraf incelir.

Not: `clipd.py`'deki `lastPrune` alanı silinmemeli; Ryoku'nun Go daemon'uyla paylaşılan depo biçiminin parçası (F-2). "island.qml ile Island.qml" çakışması yok: ikisi de kopyalanıyor ama `island.qml` hemen `shell/hypr-island.qml`'e taşınıyor (`kairos.nix:54-55`).

## Öncelikli yapılacaklar

1. **Pano geçmişine budama** (F-2): clipd'de Ryoku'nun `pruneWeekly` mantığını uygulamak ve ayarı açmayı değerlendirmek; disk şifresiz olduğu için en somut gizlilik adımı.
2. **CDP portunu ağdan çıkarmak** (F-3): `--remote-debugging-pipe` ya da rastgele port.
3. **Küçük doğruluk düzeltmeleri** (F-1, F-29, F-30, F-14): her biri bir-iki satır.
4. **`korctl doctor`'u `verify-context.sh`'a eklemek ve Nix/Python ayrışmalarını kapatmak** (F-11, F-8).
5. **Ölü Kairos QML zincirini silmek** (F-9) ve Overview yoklamasını pencere görünürlüğüne bağlamak (F-5).

## Yapılandırılmış özet

- Dosya: `/home/zixar/nixos-zixar/degerlendirme/08-arayuz-kodu.md`
- Puan: 7,0 / 10 (ilk taslak 6,5)
- Bulgu sayısı: 30 (Kritik 0, Yüksek 0, Orta 4 — F-2, F-3, F-8, F-11; Düşük 23 — F-1, F-4, F-5, F-6, F-9, F-10, F-12…F-26, F-29, F-30; Öneri 3 — F-7, F-27, F-28)
- Güçlü yönler: tek kaynak lib/kor, Lua kaçışı, argv tabanlı pkexec, systemd-run ile dayanıklı işler, clipd izinleri ve parola ipucu filtresi, doctor komutu
- Doğrulama: `korctl doctor` temiz (201 alan), `state` ~60 ms, `sys` bileşenleri ~0,15-0,2 sn; clipd hatası gerçek `serve` koduyla yeniden üretildi; CDP portu canlıda açık; disk şifresiz

## Doğrulama notu

Bu not, önceki (zayıf modelin yazdığı) doğrulama notunun yerine geçer. Her Orta ve üstü bulgu kodla, gerekenler salt-okunur canlı okumayla yeniden sınandı; önceki nottaki iddialar da ayrıca denetlendi.

**Doğrulanan:**
- F-1: satır 279/284/286/292 doğru; gerçek `serve` kodu `ast` ile çıkarılıp çalıştırıldı, `UnboundLocalError` ve önceki `id` sızıntısı yeniden üretildi. Önem Düşük (tek istemci yerel ve geçerli JSON gönderiyor).
- F-2: 100 kayıt / 10 MiB, yalnız ipucu filtresi, süresiz saklama doğru; disk şifresiz (`lsblk`), canlı depoda 60 kayıt. Orta kalır.
- F-3: port 9333 canlıda Chromium tarafından dinleniyor, servis etkin. Orta'ya geri alındı (aşağıda).
- F-8: çift doğrulama doğru; ayrıca üç somut ayrışma bulundu. Orta kalır.
- F-9: ölü zincir ve 996 satır doğru (her dosyanın `wc -l` değeri ve referans taraması).
- F-11: test yok, `verify-context.sh` doctor çağırmıyor, korctl/clipd lint görmüyor.
- F-5, F-6, F-10, F-12…F-23, F-26…F-28: satırlar ve davranış kodla uyumlu (küçük satır kaymaları düzeltildi).

**Çürütülen veya düzeltilen (ilk taslak ve önceki not):**
- Önceki not, F-3'ü "aynı kullanıcı tehdit modeli" gerekçesiyle Düşük'e indirmişti: loopback TCP portu her UID'ye açık (ör. host ağını paylaşan FOD derlemeleri, `nixbld*`); CDP ile claude.ai çerezleri okunabilir. Orta'ya geri alındı.
- Önceki not ve taslak, `lastPrune`'u "hiç atanmayan ölü alan, kaldırılmalı" diye yazmıştı: alan Ryoku Go daemon'unun haftalık budama saatidir (`clipboard.go:77, 923-962`); clipd onu paylaşılan depo için taşıyor. Kaldırılması Ryoku'nun budamasını bozar. Asıl eksik, clipd'nin budamayı uygulamaması.
- F-2 önerisindeki "`clipboard.clear` sonrası diskten silme" zaten var (`clear` → `drop_files`); öneriden çıkarıldı.
- F-8: "bilinmeyen tip sessizce varsayılana düşer, uyarı çıkmaz" yanlış; `or false` → `lib.warn` (satır 50) uyarı veriyor. "İki taraf şu an tutarlı" da yanlış: `doctor` yalnız Python varsayılanlarını sınıyor; Nix ile Python string/wallpaper/binds kurallarında ayrışıyor.
- F-15: önceki notun "`a.what` sınırı argparse `choices` değil" düzeltmesi yanlıştı; `korctl.py:1334`'te `choices=["test","switch","boot","rollback"]` var.
- F-25: önceki notun "`KorCard.qml (437)` bu depoda yok" iddiası yanlıştı; dosya `home/desktop/hyprland/lyrics/KorCard.qml`, 437 satır. Referans geri eklendi.
- F-9: Orta'dan Düşük'e indi; QML türleri tembel yüklendiğinden çalışma zamanı etkisi yok, yalnız bakım yükü.
- F-7: Düşük'ten Öneri'ye indi; üç Python dosyası içinde derlemede lint gören tek dosya `voice.py`.
- F-4: "savunma katmanı" gerekçesi zayıf; yol aynı süreçteki derlemeden geliyor ve kullanıcı parolayla yetki veriyor. Düşük kalır.
- F-13: uzantı yalnız `claude-voice`'un kendi profilinde yüklü; kapsam önceki metinden de dar.
- Önceki yapılandırılmış özet "Orta 3" diyordu ama gövdede F-8 de Orta'ydı; sayım düzeltildi.

**Eklenen:**
- F-29: `cmd_terminal` başarısız `switch`'te de "çıkış kodu 0" yazıyor (`$?` araya giren `echo`'yu okuyor; kabukta doğrulandı).
- F-30: `Sidebar.qml`/`KeybindsPage.qml` `fold`'u `toLowerCase()` sonrası `İ` → `i̇` yüzünden `İ` ile başlayan 13 şema etiketini küçük harfli sorguda bulamıyor.
- F-14'e: "ok" alt dizgisi "token", "lookup" gibi hata kelimelerinde de eşleşir.
- F-5'e: bileşen ölçümleri ve zamanlayıcının pencere görünürlüğüne bağlı olmaması (canlı denenmedi).
- F-6'ya: `-a` izlenmeyen yeni dosyaları almıyor, etiket yanıltıcı.
- F-2'ye: clipd'nin Ryoku `pruneWeekly` ayarını yok sayması; docstring ile çelişki.
- Yorum çelişkisi: `Sys.qml:72` "21:00/07:00" bayat (canlı 01:30).

**Puan:** 7,0 / 10 korundu. F-3'ün geri yükselmesi ve iki yeni küçük hata puanı aşağı çekiyor; F-9 ve F-7'nin düşmesi ve Kor arka ucunun doğrulanan güvenli tasarımı (argv, Lua kaçışı, atomik yazım, pkexec) dengeliyor.

**Test/ölçüm durumu:** Derleme, switch, `korctl sys`'in tamamı, Kairos derlemesi ve CDP portuna başka UID'den erişim denemesi yapılmadı. Boşta uyanma ve CPU iddiaları ölçülmedi olarak bırakıldı.
