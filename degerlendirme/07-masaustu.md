# Masaüstü oturumları (Hyprland/UWSM ve Ryoku)

## Kapsam (incelenen dosyalar)

- `system/desktop/`: `hyprland.nix`, `login.nix`, `ryoku.nix`, `ryoku-session.sh`, `theme.nix`, `external-display.nix`
- `home/desktop/hyprland/`: `default.nix`, `session.nix`, `bar.nix`, `kairos.nix`, `kor.nix`, `hyprglass.nix`, `island.nix`, `lyrics.nix`, `ryoku-bridge.nix`, `scripts.nix`, `theme-sync.nix`
- `home/desktop/hyprland/lua/` (`main.lua`, `binds.lua`, `kor.lua`, `rules.lua`)
- `home/desktop/hyprland/kairos/` (QML referans taraması ve satır sayıları), `lyrics/`, `ryoku-bridge/`
- `home/desktop/hyprland/launcher/launcher.py`, `theme-sync.py`, `waybar-island.patch`
- Bağlam: `lib/kor/default.nix:72-80`, `lib/kor/schema.json:365`, `configuration.nix:71-75`, `Documentation/aerox16/power.md:399-410`, Ryoku flake girdisindeki `services/Scheme.qml`
- Canlı durum (salt okunur): `systemctl --user list-units`/`cat`, `ps`, `/proc/<pid>/smaps_rollup`, `/etc/sddm.conf.d/00-nixos.conf` ve üretilen SDDM oturum dizini, `journalctl --user -u niri.service`
- Yapılmadı: `nix build`; Hyprland 0.56 Lua API kaynağı okunmadı.

## Genel yargı

Branş, tek bir host için çalışan ve iyi düşünülmüş bir oturum mimarisi içeriyor. UWSM hedefine (`wayland-session@hyprland.desktop.target`) bağlama (`default.nix:120`), `ConditionEnvironment` ile Ryoku'ya özgü servislerin yalnız doğru oturumda kalkması (`ryoku.nix:134-136`), `mkForce` kullanımının yorumlanmış olması ve yamaların sessizce bozulmaması (`kairos.nix:59-71` sed + `grep -q`, `ryoku-bridge.nix:31-32` ve `ryoku.nix:39-40` `--replace-fail`) olumlu. Canlıda `hypr-island`, `hypr-lyrics`, `hyprland-idle`, `hypr-ryogami`, `ryoku-clip` ve `ryoku-clipd` çalışıyor; `waybar.service` ve `hypr-launcher.service` `not-found`.

Asıl sorun iki yönlü: (1) **Ryoku'ya gizli bağımlılık.** UWSM oturumunun barı, başlatıcısı, pano seçicisi, duvar kağıdı seçicisi ve şarkı kartı Ryoku modülünün NixOS birimine yaslanıyor; Kor Merkezi'ndeki "Ryoku oturumu (SDDM'de seçilir)" anahtarı kapatılınca bunların hepsi sessizce gider. (2) **Seçilmeyen/referanssız kod.** Waybar kolu (~2.560 satır), ölü QML (~1.190 satır) ve fiilen kullanılmayan niri-glass kolu. Bu iki konu birbirine bağlı: waybar kolu şu an Ryoku'dan bağımsız tek bar; silinirse Ryoku bağımlılığı resmen sert bağımlılık olur, tutulursa otomatik yedek hâline getirilmeli. Karar birlikte verilmeli.

Puan: **6.5/10**. Tekil modüllerin kalitesi 7-8 seviyesinde; ilk raporun ve önceki doğrulama notunun bazı bulguları (VRR belgesi, external-display, hypridle çakışması, `hiddenSessions` hatası) çürütüldü, buna karşılık Ryoku bağımlılığının GUI'den tetiklenebilir olduğu ve etkisinin daha geniş olduğu doğrulandı.

## Güçlü yönler

- **UWSM hedef disiplini.** Tüm HM Wayland servisleri `wayland.systemd.target` üzerinden bağlanıyor (`default.nix:120`, `kairos.nix:12`, `lyrics.nix:13`, `ryoku-bridge.nix:18`). Ryoku oturumunda bu hedef kalkmadığı için HM servisleri oraya sızmıyor.
- **Ryoku servislerinin oturum kapısı.** `ryoku.nix:134-136` `onlyInRyoku` ile `ConditionEnvironment=RYOKU_SESSION=1`; canlıda Ryoku'nun `hypridle.service`'i de bu koşulu taşıyor (`systemctl --user cat hypridle.service`).
- **SIGKILL telafisi.** `ryoku.nix:138-144`, `ryoku.nix:209-218`: `ryoku-env-reset`, `ryoku-session.sh`'nin `cleanup`'ı koşmazsa UWSM ortamı yüklenmeden kalıntıyı siliyor.
- **Yama disiplini.** `kairos.nix:61,65,71` (sed sonrası `grep -q`), `ryoku-bridge.nix:31-32` ve `ryoku.nix:39-40` (`--replace-fail`): upstream metin değişirse derleme duruyor.
- **Tek sahiplik.** `ryoku-bridge.nix:50-52` panoyu Ryoku açıkken `ryoku-clipd`'ye veriyor; `hyprland.nix:22-23` sistem hypridle'ını kapatıp tek sahibi HM yapıyor.
- **Kendiliğinden güncellenen palet.** Kairos adası paleti `Scheme.qml`'deki `FileView { watchChanges: true }` ile izliyor (Ryoku kaynağı `services/Scheme.qml:97-103`; yol `kairos.nix:63-65` ile yönlendiriliyor), theme-sync'in sinyal göndermesine gerek yok.

## Bulgular

**[Orta] Kairos, lyrics, pano ve duvar kağıdı Ryoku modülüne gizli bağımlı; GUI anahtarı sessizce hepsini kapatır**
- Ref: `kairos.nix:10-11` (`enabled = ... && ryogami != null`), `kairos.nix:81`, `lyrics.nix:9-12`, `ryoku-bridge.nix:16-17,50`, `ryoku.nix:152,199` (`ryogami` birimi yalnız `mkIf cfg.enable` içinde), `configuration.nix:72` (`desktop.ryoku.enable = kor.apps.ryoku`), `lib/kor/schema.json:365` (etiket: "Ryoku oturumu (SDDM'de seçilir)"), `lua/binds.lua:27-33,64,66,68`, `default.nix:30`.
- Doğrulandı: `hypr.bar` hiçbir yerde atanmıyor (yalnız `kairos.nix:77` varsayılanı `kairos`), `bar.nix:73` yalnız `waybar` seçilince açılıyor. Ryoku kapalıyken: bar ve başlatıcı kurulmaz; `Super+Space`, `Super+V` (`ryoku-clip:toggle`), `Super+M` (`hypr-lyrics:toggle`) var olmayan global kısayollara gider; `Super+W` PATH'te olmayan `ryogami`'yi çağırır (`default.nix:30` geri dönüşü `"ryogami"`); Kor'daki `apps.lyrics = true` olsa da kart kurulmaz. `assertions`/`warnings` yok.
- Neden önemli: anahtar Kor Merkezi'nde tek tıkla erişilebilir ve etiketi yalnız SDDM girdisini etkilediğini söylüyor. Tek host ve geri alınabilir (yeniden inşa) olduğu için Orta.
- Öneri: ya `assertions`/`warnings` ile Ryoku'yu UWSM rice'ının açık bağımlılığı yapın ve şema etiketini düzeltin, ya da `hypr.bar` varsayılanını `if ryogami != null then "kairos" else "waybar"` yapıp waybar kolunu gerçek yedek olarak yaşatın.

**[Orta] Seçilmeyen waybar/hypr-launcher kolu**
- Ref: `bar.nix:73` (777 satır), `waybar-island.patch` (406), `launcher/launcher.py` (1220), `launcher/style.css` (154), `session.nix:15-64` (`launcherCss`/`launcherConfig`), `session.nix:392-405` (`hypr-launcher`), `lua/rules.lua:198-226`, `lua/binds.lua:27-33`, `theme-sync.nix:103`, `theme-sync.py:353-354`.
- Doğrulandı: canlıda `waybar.service` ve `hypr-launcher.service` `not-found`; `hypr.bar` seçeneği Kor Merkezi'nde yok, yalnız Nix'te elle değiştirilebilir. Toplam ~2.560 satır.
- Düzeltme: kol tamamen "ölü" değil; şu an Ryoku'dan bağımsız tek bar. Silme kararı yukarıdaki bağımlılık kararıyla birlikte verilmeli.
- Öneri: Ryoku sert bağımlılık olacaksa `hypr.bar`, `bar.nix`, yama, `launcher/`, `session.nix:15-64,392-405`, ilgili Lua kuralları ve theme-sync referansları silinsin; değilse kol otomatik yedeğe bağlansın.

**[Orta] Yamalı niri-glass kolu fiilen kullanılmıyor (karar gerekli)**
- Ref: `ryoku.nix:74-91` (`niriGlass`: 8 dosya fork'tan kopyalanıyor, yorum "niri sürümü değişince derleme kırılabilir"), `ryoku.nix:93-121` (`niriSession`, `ryoku-on-niri.desktop`), `ryoku.nix:169` (`mkOverride 40`), `ryoku.nix:194`.
- Doğrulandı (canlı): `journalctl --user -u niri.service` son niri oturumunu 11 Eki 17:19:51-17:20:25 arası (34 saniye) gösteriyor; o tarihten beri yok. Katmandaki `niri/user.kdl.glass` 11 Eki tarihli. PATH'teki `niri` yamalı `niri-glass-26.04`. Her nixpkgs niri güncellemesi yerel Rust derlemesi demek.
- Öneri: niri-glass kullanılmayacaksa `niriGlass`, `niriSession`, `ryoku-on-niri` girdisi ve `programs.niri.package` geçersiz kılması kaldırılsın (Ryoku upstream stok niri'yi yine getirir); kalacaksa yorumdaki "kırılabilir" riskine karşı taban commit'i flake girdisinde sabitlensin.

**[Düşük] Kairos QML'de referanssız bileşenler ve `*.qml` glob'u (Orta'dan düşürüldü)**
- Ref: giriş `kairos/island.qml` yalnız `H.Sys`, `H.KorSettings`, `H.Bar`, `H.Launcher` kullanıyor; `Bar.qml:48` yalnız `KorBar`. Ölü zincir: `Island.qml` (453) → `ControlPanel.qml` (166) → `SliderRow.qml` (127), `StatChip.qml` (50); `Island.qml` → `Workspaces.qml` (114). Toplam 910 satır. `kairos.nix:54` hepsini store'a kopyalıyor. `Tile.qml` canlı (`KorBar.qml:746`).
- Neden düşük: QML bileşenleri yalnız örneklenince yüklenir; çalışma zamanı etkisi yok, yalnız yanlış dosyayı düzenleme riski. `island.qml`/`Island.qml` adları yalnız kaynak dizinde harf büyüklüğüyle ayrışıyor (`kairos.nix:55` girişi başka dizine taşıdığı için çıktıda çakışma yok).
- Öneri: ölü dosyaları silin; glob'u açık listeye çevirin.

**[Düşük] Ölü `lyrics/Panel.qml` (doğrulandı)**
- Ref: `lyrics/Panel.qml` (277 satır); `lyrics/shell.qml` yalnız `Main` (`:47`) ve `KorCard` (`:139`) örnekliyor, `Panel {` yok.
- Öneri: silin.

**[Düşük] Canlıda dört ayrı quickshell süreci: ölçüldü**
- Ref: `kairos.nix:90`, `lyrics.nix:28`, `ryoku-bridge.nix:93`, `ryoku-bridge.nix:65`.
- Ölçüm (`/proc/<pid>/smaps_rollup`, 20 Eki, ~25 saat çalışma sonrası): Pss `hypr-island` 324 MB, `hypr-lyrics` 117 MB, `ryoku-clip` 74 MB, ryogami 50 MB; toplam ~565 MB (31 GB RAM'in ~%1,8'i). CPU: island 73 s, lyrics 5 s, diğerleri ~0.
- Yorum: yalnız Super+M ile açılan bir kart için 117 MB göze çarpıyor. Birleştirmenin kazancı (paylaşılan Qt motoru) ölçülmeden karar verilmesin; ama birleştirme adayı lyrics → island.

**[Düşük] `ryokuBin` yardımcısı üç kez yazılmış**
- Ref: `kairos.nix:16-17` ve `ryoku-bridge.nix:22-23` birebir aynı; `lyrics.nix:16-17` (`ryokuQs`) aynı kalıp.
- Öneri: tek yardımcıya (`lib/` ya da `ryoku.nix`'te salt okunur bir seçenek) indirin; Ryoku bağımlılık kararıyla aynı yerde çözülür.

**[Düşük] Ryoku katman listeleri elle tutuluyor (Orta'dan düşürüldü; öneri düzeltildi)**
- Ref: `ryoku.nix:53-60` (`private`/`shared`), `ryoku-session.sh:48-61` (symlink çiftliği), `ryoku-session.sh:63-98` (tohumlar), `ryoku-session.sh:100-110` (sahte HOME).
- Doğrulandı: `private` dışındaki her `~/.config` girdisi katmanda gerçek dizine link (tasarım gereği ortak). Risk, Ryoku'nun ileride HM'in sahip olduğu yeni bir adı yazması: link üzerinden gerçek `~/.config`'e düşer.
- Çürütüldü: ilk rapordaki "listeyi `xdg.configFile` anahtarlarından üretin" önerisi yanlış; `private` listesi "HM'in dosyaları" değil "Ryoku'nun ezdiği adlar"dır, tüm HM adlarını özel yapmak ortak olması istenen ayarları (örn. `kitty` `shared`'da) ayırır. Tohumların yalnız ilk girişte yazılması kodda açık (`[ ! -e ... ]` kontrolleri) ve bilinçli.
- Öneri: Ryoku girdisi güncellenince materialize'ın yazdığı adları listeyle karşılaştıran küçük bir kontrol.

**[Düşük] `theme-sync.py` bar seçiminden habersiz (Orta'dan düşürüldü)**
- Ref: `theme-sync.py:353-354` (`waybar.service`, `hypr-launcher.service` için `systemctl kill`), `theme-sync.py:282-286` (`run()` çıktıyı ve hata kodunu yutuyor), `theme-sync.nix:103` (`Before=`).
- Doğrulandı: Kairos modunda iki `kill` no-op; `Before=` içinde olmayan birimler systemd'de zararsız. Ada paleti dosya izleyerek kendisi alıyor, yani işlev kaybı yok.
- Öneri: waybar kolu kararıyla birlikte temizlenir; ayrı iş olarak değmez.

**[Düşük] Ölü sayılan cliphist yapılandırması: yalnız waybar kolunda anlamlı**
- Ref: `session.nix:353-357`, `ryoku-bridge.nix:50-52`, `session.nix:55` (`launcherConfig` içinde `cliphist`), `launcher/launcher.py`.
- Doğrulandı: Ryoku açıkken `mkForce false` ile kapalı. Ryoku kapalıyken cliphist çalışır, ama geçmişi okuyan tek tüketici `launcher.py` (waybar kolu); `Super+V` her durumda `ryoku-clip:toggle`'a bağlı (`binds.lua:64`). Varsayılan Kairos + Ryoku kapalı durumunda cliphist arayüzsüz geçmiş biriktirir.
- Düzeltme: önceki notun "Ryoku kapalıyken Hyprland'in panosunu yöneten yaşayan yol" ifadesi abartılı; cliphist waybar yedeğinin parçası. Silme kararı waybar koluyla birlikte.

**[Düşük] Canlı Lua katmanı kod olarak çalıştırılıyor; güven sınırı belgelenmemiş**
- Ref: `lib/kor/default.nix:76` (`pcall(dofile, .../kor/live.lua)`), `lua/kor.lua:37-38` (`load("return " .. arg, "kor-bind", "t")`), `lua/kor.lua:42`.
- Değerlendirme: dosyalar aynı kullanıcının durum dosyaları; ayrıcalık yükseltme yüzeyi yok. `pcall` bozuk dosyada derlenmiş değerlere düşüyor.
- Öneri: tehdit modeli notu; `live.lua` yerine veri (JSON) okumak tercih edilir.

**[Düşük] Ryoku upstream yamaları: imgborders filtresinin kendini doğrulaması yok**
- Ref: `ryoku.nix:33-42` (dpms `state`→`action`), `ryoku.nix:44-49` ve `186-188` (imgborders filtresi).
- Düzeltme: dpms yaması `--replace-fail` taşıdığı için upstream değişince derleme durur; geri alma koşulu kendiliğinden işliyor. imgborders filtresi ise `case imgborders.*` ile eşleşmezse (dosya adı değişirse) sessizce hiçbir şey çıkarmaz ve eklenti yeniden yüklenebilir hâle gelir.
- Öneri: `hyprPlugins` derlemesine "imgborders dosyası kaynakta vardı ve çıkarıldı" kontrolü ekleyin.
- Doğrulanmadı: "Hyprland 0.56 Lua bağlaması yalnız `action` okur" iddiası (Hyprland kaynağı okunmadı).

**[Düşük] Ryoku zamanlayıcısı UWSM oturumunda boşa uyanıyor (eklendi)**
- Ref: `ryoku.nix:202` (`ryoku-ai-usage = onlyInRyoku`; zamanlayıcıya koşul yok).
- Doğrulandı (canlı): `ryoku-ai-usage.timer` UWSM oturumunda `active`; ~11 dakikada bir tetikleniyor ve journal'a "skipped, unmet condition check ConditionEnvironment=RYOKU_SESSION=1" yazıyor (bugün 19 satır).
- Öneri: `systemd.user.timers.ryoku-ai-usage.unitConfig.ConditionEnvironment` ya da zamanlayıcıyı `ryoku-session.target`'a bağlama.

**[Düşük] Sabit uid ve sabit depo yolu**
- Ref: `default.nix:101` (`?/run/user/1000/ghostty-hyprland`) ile `default.nix:112-113` (`%t`) tutarsız; `ryoku.nix:164` (`updateFlake = "/home/zixar/nixos-zixar"`).
- Tek kullanıcılı makine için düşük risk.

**[Öneri] `external-display.nix` boş `config` bloğu ve bayat yorum (Düşük'ten düşürüldü)**
- Ref: `external-display.nix:1` ("iki DRM guard'ı"), `external-display.nix:15-17`, `hyprland.nix:28-32`.
- Düzeltme: önceki notun "seçenek kodda uygulanmayan bir etki anlatıyor" iddiası çürütüldü. "Guard", `AQ_DRM_DEVICES`'in yalnız birincil kartı vermesi; bayrak bunu `hyprland.nix:28-32`'de gevşetiyor ve `external-display.nix:16` yorumu oraya işaret ediyor. Yalnız "iki" sayısı bayat ve boş `config` bloğu gereksiz.

**[Öneri] Launcher mantığı Python ve JS'de çoğaltılmış**
- Ref: `kairos/lib.js:3-5` (136 satır), `launcher/launcher.py`. Waybar kolu kaldırılırsa kendiliğinden çözülür.

**[Bilgi] İki hypridle birimi: çakışma yok (Düşük'ten düşürüldü, risk çürütüldü)**
- Ref: `session.nix:204-258` (`hyprland-idle`, HM `hypridle.conf`), `ryoku.nix:200`.
- Doğrulandı (canlı): Ryoku'nun `hypridle.service`'i `ryoku-helpers/libexec/ryoku-idle start` çalıştırıyor, `ConditionEnvironment=RYOKU_SESSION=1` ve `PartOf=ryoku-session.target`; HM `hypridle.conf`'unu okumuyor. Ryoku katmanında `hypr/hypridle.conf` yok. İki politika ayrı oturumlarda, birbirine dokunmuyor.

## Çürütülen ilk rapor / önceki not iddiaları

- **`main.lua` VRR "6.09 → 5.40 W belgede yok":** yanlış. `Documentation/aerox16/power.md:410` tablosunda `6094 → 5398 mW, −696` var (5 Eki A/B). Başlıktaki "5 Eki, ölçümle" ölçüm tarihi, gövdedeki "18 Eki" sonraki ayar güncellemesi; çelişki değil. `main.lua:132` "varsayılan: fişte 1" yorumu şema varsayılanıyla (`schema.json:100`) tutarlı, gerçek değer `settings.json:2` `0`. Bulgu silindi.
- **`hiddenSessions` içindeki `ryoku-niri` adı yanlış (önceki notun eklemesi):** yanlış. Üretilen masaüstü dizininde upstream `ryoku-niri.desktop` ("Niri (Ryoku)", katmansız) ayrı bir dosya olarak var ve gizleniyor; yerel katmanlı `ryoku-on-niri.desktop` bilerek görünüyor (`login.nix:50-52` yorumu, canlı SDDM `SessionDir` içeriği: `hyprland-uwsm`, `ryoku`, `ryoku-on-niri`, `steam`).
- **Niri kullanımının kanıtı olarak `~/.config/niri` (Temmuz):** yanlış kanıt. O dizin `noctalia.kdl` içeren eski bir kalıntı; Ryoku-niri katmandaki `~/.local/share/ryoku/xdg-config/niri`'yi okuyor. Gerçek kanıt journal: son kullanım 11 Eki, 34 saniye.
- **external-display "uygulanmayan etki":** yanlış, etki `hyprland.nix:28-32`'de.
- **İki hypridle politikasının çakışma riski:** yok, Ryoku kendi `ryoku-idle` yardımcısını çalıştırıyor.
- **Katman listelerini `xdg.configFile`'dan üretme önerisi:** listenin anlamını ters okuyor.

## Sadeleştirme / silinebilecekler

- Ryoku bağımlılık kararına bağlı: `bar.nix` (777), `waybar-island.patch` (406), `launcher/` (1220 + 154), `session.nix:15-64` ve `392-405`, `session.nix:353-357` (cliphist), `lua/rules.lua:198-226`, `lua/binds.lua:27-33` waybar dalı, `theme-sync.py:353-354`, `theme-sync.nix:103` waybar/launcher adları.
- Koşulsuz: `kairos/Island.qml`, `ControlPanel.qml`, `SliderRow.qml`, `StatChip.qml`, `Workspaces.qml` (910 satır) ve `lyrics/Panel.qml` (277 satır).
- Kullanım kararına bağlı: niri-glass kolu (`ryoku.nix:74-121,169,194`).
- `ryokuBin` üç kopyası tek yardımcıya.
- `external-display.nix:15-17` boş `config` bloğu.

## Öncelikli yapılacaklar

1. **Ryoku bağımlılığını karara bağlayın.** Ya `assertions` + doğru şema etiketi (`schema.json:365`) ile sert bağımlılık, ya da `hypr.bar` varsayılanını Ryoku varlığına göre seçip waybar'ı otomatik yedek yapın. Bu karar waybar kolunun kaderini de belirler.
2. **Koşulsuz ölü QML'i silin** (`Island`, `ControlPanel`, `SliderRow`, `StatChip`, `Workspaces`, `lyrics/Panel.qml`) ve `kairos.nix:54` glob'unu açık listeye çevirin.
3. **Niri-glass kararını verin.** 11 Eki'den beri kullanılmıyor; tutulacaksa taban commit'i sabitleyin.
4. **Küçük sağlamlaştırmalar:** imgborders filtresine kendini doğrulama, `ryoku-ai-usage.timer`'a oturum koşulu, `ryokuBin` tek yardımcı.
5. **Lyrics kartının bellek maliyetini (117 MB Pss) değerlendirin;** ada ile birleştirme adayı.

## Doğrulama notu

Bu bölüm, raporun önceki sürümünü ve içindeki eski "Doğrulama notu"nu (ikisi de bağlayıcı sayılmadı) koda ve salt-okunur canlı okumalara karşı sınayan şüpheci doğrulamanın sonucudur; eski not bu bölümle değiştirildi. Kanıt: kaynak dosyalar, `systemctl --user list-units/cat`, `ps`, `/proc/<pid>/smaps_rollup`, `/etc/sddm.conf.d/00-nixos.conf` ve üretilen SDDM oturum dizini, `journalctl --user`, Ryoku flake girdisinin `Scheme.qml`'i (`nix eval` ile yol çözümü). `nix build`, rebuild ve hiçbir yazma işlemi yapılmadı.

**Doğrulanan:**
- Waybar ve `hypr-launcher` canlıda `not-found`; `hypr.bar` hiçbir yerde atanmıyor ve Kor'da yok. Satır sayıları (777, 406, 1220, 154) doğru.
- Kairos/lyrics/pano Ryoku'ya gizli bağımlı, `assertions` yok. Etki ilk rapordan geniş: Super+Space/V/M/W de kırılıyor ve anahtar GUI'de yanıltıcı etiketle duruyor.
- Ölü QML zinciri (910 satır) ve `lyrics/Panel.qml` (277); `kairos.nix:54` glob'u.
- `theme-sync.py:353-354` no-op `kill`'ler ve `run()`'ın hata yutması; `ryokuBin` kopyaları; sabit uid/depo yolu; `lib/kor/default.nix:76` ve `kor.lua:37` canlı Lua.

**Çürütülen veya düzeltilen:**
- VRR "belgede yok": `power.md:410` `6094 → 5398 mW`. Bulgu silindi (önceki not da "mutlak değerler yok" diyerek yanılmıştı).
- `hiddenSessions` "yanlış ad" (önceki notun eklemesi): upstream `ryoku-niri` bilerek gizleniyor, `ryoku-on-niri` bilerek görünüyor; canlı SDDM dizini doğruluyor.
- external-display "uygulanmayan etki": etki `hyprland.nix:28-32`'de; Öneri'ye indirildi.
- Hypridle çakışması: Ryoku `ryoku-idle` kullanıyor; Bilgi'ye indirildi.
- Cliphist "yaşayan yol" (önceki not): yalnız waybar kolunun tüketicisi var; abartı düzeltildi.
- Katman listesi önerisi ters; Düşük'e indirildi. theme-sync Orta → Düşük (ada paleti kendisi izliyor). Ölü Kairos QML Orta → Düşük (çalışma zamanı etkisi yok).
- Niri kanıtı: `~/.config/niri` yerine journal (son oturum 11 Eki, 34 sn).
- Satır referansları: `ryoku.nix:134-136`, `209-218`; `binds.lua:64,66,68`; `default.nix:30`; `power.md:410`.

**Eklenen:**
- Kor şema etiketi (`schema.json:365`) anahtarın etkisini yanlış anlatıyor; `apps.lyrics` Ryoku kapalıyken sessizce etkisiz.
- Waybar kolu Ryoku'dan bağımsız tek bar; silme kararı bağımlılık kararına bağlı.
- quickshell bellek ölçümü: toplam ~565 MB Pss, lyrics kartı 117 MB.
- `ryoku-ai-usage.timer` UWSM oturumunda ~11 dakikada bir boşa tetikleniyor.
- imgborders filtresinin kendini doğrulaması yok (dpms yamasının aksine).

**Puan düzeltmesi:** önceki 6/10 → **6.5/10**. Abartılı ya da yanlış bulguların (VRR, external-display, hypridle, hiddenSessions) düşmesi puanı yükseltiyor; Ryoku bağımlılığının GUI'den tetiklenebilir olması ve niri kolunun fiilen ölü olması 7'ye çıkmasını engelliyor.
