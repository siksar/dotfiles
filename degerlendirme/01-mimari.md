# Flake mimarisi ve modül yapısı

Değerlendirme tarihi: 20 Ekim 2026. Depo: `/home/zixar/nixos-zixar`, HEAD `667fa0f` (origin'in 1 commit önünde, push edilmemiş), çalışma ağacında 99 `git status` girdisi (`degerlendirme/` ve `degerlendirme.md` dahil). Salt okunur inceleme yapıldı; izlenen hiçbir dosya değiştirilmedi, commit/add/stash yapılmadı, build veya switch çalıştırılmadı. Kullanılanlar: `nix eval` (gerekirse `extendModules` ile bellek içi kapı denemesi), `nix flake metadata`, `nix path-info`/`nix why-depends` (canlı sistem closure'u), `statix`, `deadnix`, `jq` ile kilit dosyası analizi.

## Kapsam (incelenen dosyalar)

- Girdiler ve çıktılar: `flake.nix` (91 satır), `flake.lock` (47 düğüm; `git diff HEAD` ile çalışma ağacındaki değişiklik), `configuration.nix`, `home.nix`, `hardware-configuration.nix`.
- Kod tabanı yardımcıları: `lib/theme.nix`, `lib/theme-standalone.nix`, `lib/kor/default.nix` (+ `schema.json`, `settings.json`), `lib/gamerun.nix`, `lib/mfg.nix`, `lib/dlssnr.nix` (başlık ve tüketiciler).
- Modül sınırları ve seçenek tanımları: `system/nix.nix`, `system/kernel/linux.nix` (girdi kullanımı), `system/desktop/ryoku.nix`, `system/desktop/login.nix`, `system/desktop/theme.nix`, `system/desktop/hyprland.nix`, `system/desktop/external-display.nix`, `system/arch/aerox16/wmi.nix`, `usr/aero-eg61h.nix`, `home/apps/kor-center.nix`, `home/desktop/hyprland/{default,kor,kairos,bar,session,theme-sync,scripts,lyrics,ryoku-bridge}.nix`.
- Girdi kullanımı taraması: `inputs.` referansları (system/, usr/, home/), upstream Ryoku ve zen-browser flake'lerinin girdi kullanımı, `/home/zixar` sabit yolları.
- Canlı sistem (salt okunur): `/run/current-system` closure'u, `nixos-version --json`, `restic-backups-gdrive` kullanıcı servisi durumu, `~/aero-eg61h/.gcroots/`.
- Depo kökü artıkları: `result`, `DLC.7z`, `power-audit.tar.gz`, `ryzen-ai-350-linux-ekim-2026.md`, `.swp`, `Claude/`, `.gitignore`, `statix.toml`, `scripts/`.
- Kapsam dışı: `lib/kor` JSON şemasının alan alan içeriği, Ryoku/SDDM iç mantığı, donanım sürücülerinin içerik kalitesi, `Documentation/`.

## Genel yargı

Flake mimarisi küçük ve okunabilir. `flake.nix` 91 satır; girdilerin çoğunun neden `follows` aldığı ya da almadığı yorumla gerekçelendirilmiş (`flake.nix:27`, `:33-36`, `:39-41`, `:48-50`). Tek host için `nixosConfigurations.nixos` tek çıktı olarak yeterli; `specialArgs`/`extraSpecialArgs` ile yalnız `inputs` taşınıyor ve HM `useGlobalPkgs` ile NixOS'un `pkgs`'ini paylaşıyor (`flake.nix:72-82`). Çalışma ağacı `nix eval` ile değerlendiriliyor (drvPath `vv93hzz8...`, exit=0); `statix check .` ve `deadnix --fail` temiz.

Zayıflıklar dört yerde toplanıyor. (a) Çalışan sistem hiçbir commit'e karşılık gelmiyor: değerlendirilen drv'nin çıktısı `3zm1b482...` ile `/run/current-system` birebir aynı, ama bu çıktı commit edilmemiş ~10 bin satırlık değişiklikten ve commit edilmemiş `flake.lock`'tan üretilmiş; `configurationRevision` ayarlanmamış, `warn-dirty = false` uyarıyı susturuyor, yedek servisi çalışmıyor. (b) Kor kapıları (`kor.apps.*`) birbirinden bağımsız görünüyor ama değil: `apps.ryoku` kapatılınca varsayılan UWSM oturumu barını ve başlatıcısını hiçbir uyarı vermeden kaybediyor (eval ile gösterildi). (c) `follows` disiplini kök girdilerde iyi, iç içe girdilerde değil: Ryoku'nun `hermesAgent`'i kendi nixpkgs'iyle sistem closure'una ikinci bir glibc (2.42) ve ~3,3 GiB'lık kopya paket dünyası getiriyor; bu, `flake.nix:39-41`'deki glibc uyarısının tam olarak kaçınmak istediği durum. (d) AERO Kontrol uygulaması flake'in dışında, Eylül'de bir kez kurulmuş eski bir kütüphane ortamıyla çalışıyor.

Puan: **6.5 / 10**. Gerekçe: eval ve lint kapıları gerçek, girdi kararları gerekçeli, `lib/kor` tip doğrulaması sağlam; ancak tekrar üretilebilirlik (kirli ağaç + yedek yok + revizyon kaydı yok), Kor kapıları arasındaki gizli bağımlılık, iç içe `follows` eksikliğinin ölçülen closure maliyeti ve flake dışı çalışan donanım uygulaması puanı düşürüyor.

## Güçlü yönler

- **Girdi gerekçesi yorumlarda**: `flake.nix:33-36` (chaotic/cachyos `follows`-sız; cachyos girdisinden yalnız `mkCachyKernel.nix` kaynak yolu kullanılıyor, `system/kernel/linux.nix:15`, bu yüzden cachyos'un kendi nixpkgs'i değerlendirilmiyor), `flake.nix:39-41` (ryoku için `follows`), `flake.nix:48-50` ve `:57-59` (`flake = false` kararları), `flake.nix:87-89` (standalone HM'nin neden olmadığı).
- **Eval kapısı gerçek**: `scripts/verify-context.sh` sistem ve HM drvPath'ini değerlendiriyor, statix ve deadnix'i çalıştırıyor; eval uyarılarını ayrı bir bölümde listeliyor (`scripts/verify-context.sh:78-85`). `statix.toml` devre dışı kuralların gerekçesini yazıyor.
- **Modül graf görünürlüğü**: `configuration.nix:13-67` ve `home.nix:9-38` import listelerini tek yerde tutuyor; `on cond path` (`lib.optional`) deseni basit.
- **`lib/kor` tek kaynak ve tipli**: `lib/kor/default.nix:22-40` her alan için tip denetimi, `:43-44` aralık kırpma, `:50` tip uymazsa uyarıyla varsayılana düşme; `configuration.nix` içinde yanlış yazılmış bir `kor.apps.<ad>` erişimi ise eksik öznitelik hatasıyla eval'i yüksek sesle durdurur. Kodda referans verilen 29 `apps.*` anahtarının tamamı şemada var. `imports` içinde `pkgs`'e dokunmama kararı özyinelemeyi doğru önlüyor (`lib/kor/default.nix:6`).
- **Sistem/HM ayrımı büyük ölçüde korunuyor**: `home/` hiçbir `system/` modülünü `imports` ile almıyor (tek istisna aşağıda, `callPackage` ile paket dosyası).
- **Sır yönetimi**: `secrets/` `.gitignore`'da (`.gitignore:9`), flake onu görmüyor.

## Bulgular (önem sırasına göre)

**[Yüksek] Çalışan sistem commit'lenmemiş ağaçtan üretilmiş; revizyon kaydı yok, ağaç makine dışında hiçbir yerde değil**
- Kanıt: `nix eval .#…toplevel.drvPath` → `vv93hzz8…drv`, çıktısı `3zm1b482…-nixos-system-nixos-26.11.20261008.e7439b6`; `readlink /run/current-system` aynı yol. Yani canlı sistem çalışma ağacının kendisi. `git diff --cached --stat`: 56 dosya, +7928; `git diff --stat`: 49 dosya, +2490/−1135; `flake.lock` değişikliği `cachyos-kernel`'i `01308a5` → `e61f03b`'ye ilerletiyor ve bu girdi çekirdek inşasında gerçekten kullanılıyor (`system/kernel/linux.nix:15`). `nixos-version --json` çıktısında `configurationRevision` yok; repoda `system.configurationRevision` tanımı yok. `system/nix.nix:20` `warn-dirty = false` gerekçesiz. `git status -sb`: `ahead 1` (HEAD bile push edilmemiş). `restic-backups-gdrive.service` 20 Eki 07:36'da `ConditionPathExists=/home/zixar/.config/rclone/rclone.conf` sağlanmadığı için atlandı; yani yedek de çalışmıyor.
- Sorun: Disk kaybında Kor Merkezi, Kairos ve çekirdek işinin (~10 bin satır) tek kopyası gider; "bu sistem hangi kaynaktan" sorusunun cevabı yok, geri dönmek için ancak eski nesil (`system-245-link`) kalıyor. Önceki doğrulama notu bunu "kasıtlı WIP" diye Orta'ya indirmişti; yedeğin çalışmadığı ve HEAD'in bile push edilmediği ölçüldüğü için Yüksek'e geri alındı.
- Somut öneri: Değişiklikleri mantıksal commit'lere bölüp push edin (`flake.lock` ayrı commit). `flake.nix` modüllerine `{ system.configurationRevision = inputs.self.rev or inputs.self.dirtyRev or null; }` ekleyin (`inputs.self` zaten `inputs @ {…}` ile geliyor); böylece `nixos-version --json` kirli kurulumu da `…-dirty` olarak gösterir. `warn-dirty` kararını gerekçelendirin ya da kaldırın.

**[Orta] Kor kapıları arasında gizli bağımlılık: `apps.ryoku = false` varsayılan oturumun barını ve başlatıcısını sessizce kaldırıyor**
- Kanıt: `configuration.nix:72` `desktop.ryoku.enable = kor.apps.ryoku`; `system/desktop/ryoku.nix:152` `config = lib.mkIf cfg.enable` → kapalıyken `systemd.user.services.ryogami` tanımlanmıyor. `home/desktop/hyprland/kairos.nix:10-11` `enabled = (osConfig.desktop.hyprland.enable or false) && ryogami != null`, `:77` `hypr.bar` varsayılanı `"kairos"`; `bar.nix:73` waybar yalnız `hypr.bar == "waybar"` iken; `session.nix:392` `hypr-launcher` de yalnız waybar kipinde. Aynı `ryogami != null` koşulu `lyrics.nix:9-11` ve `ryoku-bridge.nix:16-17`'de de var. Bellek içi deneme (`extendModules` ile `desktop.ryoku.enable = mkForce false`): açıkken `{island=true, waybar=false, launcher=false}`, kapalıyken `{island=false, waybar=false, launcher=false}`; eval hatasız ve uyarısız geçiyor.
- Sorun: Kor Merkezi'nde "Ryoku" anahtarı yalnız SDDM'deki ikinci oturumu kapatıyor gibi görünüyor; gerçekte varsayılan Hyprland/UWSM oturumunda bar, başlatıcı, söz kartı ve Ryoku panosu da gidiyor. Bu, önceki raporun "üç yapılandırma modeli" bulgusunun somut kanıtı: `kor` JSON'u, NixOS option'ları ve `osConfig … or` varsayılanları birbirine yazılı olmayan koşullarla bağlı. Önceki taslağın "kapılar tip denetiminden geçmiyor" iddiası ise yanlıştı (tip denetimi `lib/kor/default.nix:22-40`'ta var); sorun tip değil, bağımlılık.
- Somut öneri: `hypr.bar` varsayılanını `if ryogami != null then "kairos" else "waybar"` yapın ya da `kairos.nix`'e `warnings = lib.optional (osConfig.desktop.hyprland.enable or false && ryogami == null && config.hypr.bar == "kairos") "…"` ekleyin. Şemada `apps.ryoku` etiketine bağımlılığı yazın.

**[Orta] İç içe `follows` eksikliği: `ryoku → hermesAgent` sistem closure'una ikinci glibc ve ~3,3 GiB kopya paket getiriyor**
- Kanıt (kilit): kök `nixpkgs = nixpkgs_3`, `home-manager = home-manager_2` (follows). `ryoku.inputs.hermesAgent → nixpkgs_4` (`NixOS/nixpkgs 0954f7ee`, follows yok); upstream Ryoku modülü `hermesPackage`'ı Ryoku açıkken koşulsuz `environment.systemPackages`'a koyuyor (upstream `nix/modules/ryoku.nix:14`, `:721`).
- Kanıt (canlı sistem): `nix why-depends /run/current-system …glibc-2.42-67` → `system-path → hermes-agent-0.0.0 → tirith-0.3.1 → glibc-2.42-67`; sistemin geri kalanı `glibc-2.44-25`. `hermes-agent` closure'u 3,9 GiB; sistem closure'unda glibc-2.42'ye bağlı 459 yol, toplam narSize ≈ 3,3 GiB (en büyükleri `clang-21.1.8-lib` 813 MiB ve `llvm-21.1.8-lib` 540 MiB, `hermes-agent → ffmpeg-8.1.2-bin → clang` zinciriyle).
- Diğer düğümler (önceki taslak hepsini "fetch/eval maliyeti" diye genelledi; kısmen yanlış): `chaotic → nixpkgs_2` bilinçli ve `proton-cachyos` için değerlendiriliyor; `chaotic → home-manager` ve `cachyos-kernel → nixpkgs` hiç değerlendirilmiyor (tembel; maliyet yalnız `nix flake update` sırasındaki indirme). `zen-browser → home-manager_4` ise kullanılıyor: zen'in HM modülü kendi HM revizyonundaki `modules/programs/firefox/mkFirefoxModule.nix`'i bizim HM'imizin içinde çalıştırıyor; sürüm kayması riski.
- Somut öneri: `ryoku.inputs.hermesAgent.inputs.nixpkgs.follows = "nixpkgs";` (gerekirse `…home-manager.follows`) ekleyip `nh os build` ve `nix path-info -r … | grep glibc-` ile tek glibc kaldığını ölçün; hermes uv2nix ile paketlendiği için kırılırsa geri alın ve gerekçeyi yorum olarak yazın. `zen-browser.inputs.home-manager.follows = "home-manager";` düşük maliyetli bir hizalama.

**[Orta] (yeni) AERO Kontrol uygulaması flake dışında, bir kez kurulmuş eski kütüphane ortamıyla çalışıyor**
- Kanıt: `usr/aero-eg61h.nix:9` `exec /home/zixar/aero-eg61h/app/run.sh`; `run.sh` Nix dışında `cargo` ile derlenmiş `app/target/release/aero-control` ikilisini (10 Eki) `LD_LIBRARY_PATH` ile `.gcroots/gui-env`'den çalıştırıyor ve bu ortamı yalnız yoksa kuruyor (`if [ ! -e "$GCROOTS/gui-env" ]`). Mevcut `gui-env` 8 Eylül tarihli: `glibc-2.42-84`, `mesa-26.2.1`; sistem `glibc-2.44-25`, `mesa-26.2.4`. Aynı depodan çekirdek modülü `flake.lock`'ta `a047d3f`'ye sabit (`system/arch/aerox16/wmi.nix:6`), ama `~/aero-eg61h` çalışma ağacında `app/` altında commit'lenmemiş değişiklikler var; sürücü ile uygulama farklı kaynak durumlarından geliyor.
- Sorun: Fan/güç kontrol uygulaması sistemin tekrar üretilebilir parçası değil; `flake.nix:39-41`'in uyardığı glibc/mesa uyumsuzluğu sınıfına açık ve ortam hiçbir zaman tazelenmiyor.
- Somut öneri: Uygulamayı `aero-eg61h` flake'inde `rustPlatform.buildRustPackage` ile paketleyip girdiden alın; o yapılana kadar `run.sh`'in `gui-env`'i her flake güncellemesinde yeniden kurmasını sağlayın.

**[Düşük] (önceki: Orta) HM, `system/` altındaki paket dosyasını `callPackage` ile çağırıyor**
- Kanıt: `home/apps/kor-center.nix:16` ve `home/desktop/hyprland/scripts.nix:240` `pkgs.callPackage …/system/drivers/input/keyboard-rgb/package.nix { }`.
- Sorun: CLAUDE.md'nin "birbirini import etmez, ortak kod `lib/`" kuralının harfiyen ihlali; ama bu bir modül değil, saf bir paket ifadesi ve dosya taşınırsa eval yüksek sesle düşer. Pratik risk küçük.
- Somut öneri: `package.nix`'i `lib/` altına taşıyıp üç tüketiciyi oradan çağırın.

**[Düşük] (önceki: Orta) Eksik paket adı `lib.warn` ile atlanıyor**
- Kanıt: `configuration.nix:8-10`, `home.nix:41-43`; davranış `home.nix:40` yorumunda ve `scripts/verify-context.sh:78-85`'te bilinçli olarak belirtilmiş. Bugün `packages.system` ve `packages.home` boş (`lib/kor/settings.json`'da yok, şema varsayılanı `[]`).
- Sorun: İleride yazım hatası paketi uyarıyla düşürür. GUI'nin paket araması (`korctl.py:934`) `nix search nixpkgs` ile registry'deki nixpkgs'e bakıyor; sistem registry'si çalışan sistemin nixpkgs kaynağına sabit (`nix registry list`), yani kilitten yalnız `flake update` ile `switch` arasındaki pencerede ayrışır. Risk küçük.
- Somut öneri: `verify-context.sh`'de `kor: nixpkgs'te` uyarısını başarısızlık sayın.

**[Düşük] (önceki: Orta) `lib/theme-standalone.nix` ölü dosya**
- Kanıt: Repoda hiçbir referans yok; tek iç satırı `:5` `import ./theme.nix`. `:1` "Yalnız standalone homeConfigurations'ta" diyor, `flake.nix:87-89` standalone HM'yi bilerek kaldırmış. `deadnix` referanssız dosyaları yakalamaz.
- Somut öneri: Silin.

**[Düşük] (önceki: Orta) Ryoku flake'inin `outputs`'u elle çağrılıyor**
- Kanıt: `system/desktop/ryoku.nix:13-29` (`nixpkgsShim` + `(import "${inputs.ryoku}/flake.nix").outputs (inputs.ryoku.inputs // { self = ryoku; ryokuPackagesNixpkgs = nixpkgsShim; })`), `:147` modül bu yeniden değerlendirilmiş çıktıdan alınıyor.
- Düzeltme: Önceki taslağın "upstream imzası değişirse hata çalışma zamanında görünebilir" iddiası yanlış: `outputs` bir fonksiyon çağrısı; argüman ya da öznitelik uyuşmazlığı eval'de hata verir. `allowInsecurePredicate` yalnız `electron` 41.x ile sınırlı; dar ve gerekçeli bir istisna.
- Kalan sorun: Upstream'in `outputs`'unun içine bağımlılık (flake semantiğini taklit etme). Upstream ryomotion electron'u yükseltince shim kaldırılmalı.
- Somut öneri: Yorumda "electron 41 bitince kaldır" koşulunu açıkça yazın.

**[Düşük] Yerel `git+file://` girdisi (`aero-eg61h`)**
- Kanıt: `flake.nix:57-59`; `flake.lock:12,16` `file:///home/zixar/aero-eg61h`. Tek host hedefinde beklenen durum; temiz klonda eval kırılır.
- Somut öneri: README'ye yazın ya da uzak depoya taşıyın.

**[Düşük] Sabit `/home/zixar` yolları**
- Kanıt (`.nix`, 12 eşleşme): `flake.nix:58`, `home.nix:46` (önceki listede yanlışlıkla `home/home.nix:46`), `home/apps/games.nix:72`, `home/apps/kor-center.nix:14`, `home/shell/ghostty.nix:22`, `lib/kor/default.nix:75`, `system/nix.nix:35`, `system/desktop/ryoku.nix:164`, `system/drivers/input/keyboard-rgb/system.nix:56`, `system/arch/aerox16/fn-keys.nix:37`, `usr/aero-eg61h.nix:9`, `usr/github-copilot.nix:9`. Ayrıca `.nix` dışı: `lib/kor/schema.json:336`, `home/apps/kor-center/korctl.py:35`.
- Somut öneri: Uygulama yollarını `config.home.homeDirectory` / `config.users.users.zixar.home` üzerinden üretin; repo yolu için tek bir değer (`programs.nh.flake`) tanımlayıp diğerleri oradan okusun (kor-center zaten böyle yapıyor).

**[Düşük] Kök dizinde ignore dışı artıklar**
- Kanıt: `.swp` (12 KB, `??`), `ryzen-ai-350-linux-ekim-2026.md` (`??`), `degerlendirme.md` (`??`); `DLC.7z` (2,9 GB) `.gitignore:16`, `power-audit.tar.gz` `.gitignore:6`; `Claude/` boş dizin. `DLC.7z` yedekten hariç (`home/apps/backup.nix:46`).
- Somut öneri: `.gitignore`'a `*.swp`/`.swp` ekleyin; büyük arşivleri repo dışına taşıyın.

**[Düşük] `checks`, `devShells`, `formatter` yok; geliştirme araçları sistem PATH'inde**
- Kanıt: `flake.nix:69-90` yalnız `nixosConfigurations.nixos`; `configuration.nix:100-108` `rustup`, `deadnix`, `statix`, `nixfmt`, `claude-code`, `codex`, `opencode`.
- Somut öneri: `checks.x86_64-linux` ile statix/deadnix'i `nix flake check`'e bağlayın.

**[Düşük] `trusted-users = [ "root" "@wheel" ]`**
- Kanıt: `system/nix.nix:11-12`. Wheel üyesi Nix daemon'a karşı root eşdeğeri; tek kullanıcılı makinede kabul edilebilir, gerekçe yalnız işlevsel.
- Somut öneri: Yorumu risk kabulü olarak genişletin.

**[Düşük] `on` ve `kor` tanımı iki dosyada**
- Kanıt: `configuration.nix:6-7`, `home.nix:5-6`; paket çözümleme ifadesi de iki kez (`configuration.nix:8-10`, `home.nix:41-43`).
- Somut öneri: `on` ve `resolvePkgs` yardımcılarını `lib/kor/default.nix`'e taşıyın.

**[Öneri] `flake.nix` küçük temizlik**
- `flake.nix:66-68` `nixpkgsConfig` tek kullanımlık let bağlaması.

## Yorumlarla/belgelerle çelişen veya desteklenmeyen iddialar

- **Çelişki**: `lib/theme-standalone.nix:1` standalone HM'den söz ediyor; `flake.nix:87-89` standalone HM'yi kaldırmış.
- **Çelişki**: CLAUDE.md "birbirini import etmez" kuralı `home/apps/kor-center.nix:16` ve `home/desktop/hyprland/scripts.nix:240` ile harfiyen ihlal ediliyor.
- **Çelişki (ölçüldü)**: `flake.nix:39-41` eski glibc'li ayrı nixpkgs'in sorun çıkardığını söyleyip `follows`'u "ŞART" sayıyor; ama aynı Ryoku girdisinin `hermesAgent`'i ayrı nixpkgs ile `glibc-2.42-67`'yi sistem closure'una sokuyor.
- **Desteklenmiyor**: `configuration.nix:72` yorumu "Kor Merkezi → Uygulamalar" diyor; anahtarın UWSM barını da kapattığı hiçbir yerde yazılı değil.
- **Doğru (önceki notun aksine)**: `lib/theme.nix:1` "(NixOS + HM)" başlığı yanıltıcı değil: dosyayı yalnız `system/desktop/theme.nix:4` içe alıyor, ama `stylix.homeManagerIntegration.autoImport = true` (eval ile okundu) olduğu için tema HM'ye de ulaşıyor.
- **Doğrulandı**: cachyos girdisi yalnız kaynak yolu olarak kullanılıyor (`system/kernel/linux.nix:15`).
- **Ölçülmedi**: `flake.nix:33` (chaotic `follows` olursa önbellek hash'leri tutmaz) ve `flake.nix:27` (Helium'un binary cache'i yok).

## Sadeleştirme / silinebilecekler

- `lib/theme-standalone.nix`: referanssız.
- `Claude/` boş dizini, kökteki `.swp`.
- `configuration.nix`/`home.nix` içindeki `on` ve paket çözümleme tekrarı.
- `flake.nix:66-68` `nixpkgsConfig`.
- Kilitteki `hermesAgent → nixpkgs_4` ve `zen-browser → home-manager_4` düğümleri `follows` ile (deneyle) daraltılabilir.

## Öncelikli yapılacaklar

1. Çalışma ağacını commit'leyip push edin; `system.configurationRevision` ekleyin; rclone yapılandırmasını tamamlayın ya da yedek servisini kaldırın (şu an her gün atlanıyor).
2. `apps.ryoku` kapanınca UWSM barının waybar'a düşmesini (ya da uyarı vermesini) sağlayın.
3. `ryoku.inputs.hermesAgent.inputs.nixpkgs.follows = "nixpkgs"` deneyin; `nh os build` sonrası closure'da tek glibc kaldığını ölçün.
4. AERO Kontrol'ü `aero-eg61h` flake'inde paketleyin.
5. `lib/theme-standalone.nix`'i silin, `keyboard-rgb/package.nix`'i `lib/`'e taşıyın, `checks` ekleyin.

## Doğrulama notu

Doğrulayıcı (şüpheci tur): 20 Ekim 2026, salt okunur. Yalnız bu rapor düzenlendi; build, switch, git yazma, sudo yok. Bu not, önceki (zayıf modelin yazdığı) doğrulama notunun yerine geçer; o notun iki kararı (kirli ağacı Orta'ya indirmek, `lib/theme.nix` başlığını yanıltıcı saymak) ölçümle çürütüldü.

**Doğrulanan:**
- `system/nix.nix:20` `warn-dirty = false` gerekçesiz; çalışma ağacı eval'i `vv93hzz8…drv` (exit=0) ve çıktısı `/run/current-system` ile aynı (`3zm1b482…`); `statix` ve `deadnix --fail` exit=0.
- Kilit eşlemesi: kök `nixpkgs_3`/`home-manager_2`; `hermesAgent → nixpkgs_4` ve `zen-browser → home-manager_4` follows-sız; 47 düğüm.
- `callPackage ../system/…` iki yerde (`kor-center.nix:16`, `scripts.nix:240`); `lib.warn` ile paket atlama (`configuration.nix:8-10`, `home.nix:41-43`); `lib/theme-standalone.nix` referanssız; `on`/`kor` tekrarı; 12 sabit yol (bir yol adı düzeltildi).

**Çürütülen veya düzeltilen:**
- Önceki notun "kirli ağaç kasıtlı WIP, Orta" kararı: HEAD push edilmemiş, yedek servisi `rclone.conf` olmadığı için çalışmıyor, `configurationRevision` yok, canlı sistem doğrudan kirli ağaçtan → Yüksek'e geri alındı.
- "Üç model tip denetiminden geçmiyor": yanlış, `lib/kor` alan tiplerini denetliyor; ama "kapı kapatmanın başka modülü kırdığı gösterilemedi" de yanlış: `apps.ryoku=false` bar/başlatıcıyı kaldırıyor (eval ile gösterildi). Bulgu bu somut kanıtla yeniden yazıldı.
- "Gereksiz düğümler fetch/eval maliyetini büyütüyor": genelleme kısmen yanlış (chaotic HM ve cachyos nixpkgs tembel, değerlendirilmiyor); gerçek maliyet `hermesAgent`'te ölçüldü.
- "Ryoku `outputs` imzası değişirse hata çalışma zamanında": yanlış, eval'de düşer; Orta → Düşük.
- `lib/theme.nix:1` "yanıltıcı": yanlış, Stylix `autoImport = true` ile tema HM'ye ulaşıyor.
- `callPackage` sınır ihlali Orta → Düşük (saf paket ifadesi, kırılması gürültülü); `lib.warn` Orta → Düşük (listeler bugün boş, davranış belgeli); `theme-standalone` Düşük kaldı.
- Sabit yol listesindeki `home/home.nix:46` → `home.nix:46`.

**Eklenen:**
- `apps.ryoku` → Kairos/waybar/başlatıcı/lyrics/ryoku-bridge gizli bağımlılığı (Orta).
- `hermesAgent` kaynaklı `glibc-2.42-67` + ~3,3 GiB kopya closure (Orta, `nix why-depends` ile).
- AERO Kontrol'ün flake dışı, 8 Eylül'den kalma `gui-env` (glibc 2.42 / mesa 26.2.1) ile çalışması ve sürücü/uygulama kaynak ayrışması (Orta).
- `system.configurationRevision` eksikliği; yedek servisinin çalışmaması; `korctl` paket aramasının registry nixpkgs'ine bakması (küçük risk); `.nix` dışı iki sabit yol.

**Puan düzeltmesi:** 7.0 → 6.5 (eleştirmenin ilk puanına dönüş, ama farklı gerekçeyle): iki abartılı Orta bulgu Düşük'e indi, buna karşılık ölçülen üç yeni Orta sorun ve kanıtı güçlenen bir Yüksek eklendi.

**Sınırlar:** `follows` önerileri uygulanıp inşa edilmedi (hermes yerel derleme gerektirebilir); AERO Kontrol'ün eski `gui-env` ile bugün gerçekten hata verip vermediği çalıştırılarak denenmedi; `flake.nix:27` ve `:33` gerekçeleri ölçülmedi.
