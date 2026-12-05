# Adam (Apple Music Linux)

## Durum

`home/apps/adam.nix`, Adam `1.5.0` x86_64 AppImage'ını Home Manager'a ekler.
Kaynak SHA-256 ile sabitlenmiştir; AppImage'ın bağımsız imzası yoktur.

Adam, Apple'ın resmi Linux uygulaması değildir. Sidra ve Slipmat'in Widevine
yolundan farklı olarak Apple'ın Android FairPlay kütüphanelerini kullanıcı
alanına indirerek ALAC'i libVLC ile çözer. Bu, Linux'ta Lossless/Hi-Res için
çalışan yol olabilir; ancak Apple hesabı, üçüncü taraf DRM runtime'ı ve uzak
web içeriği nedeniyle güven sınırı yüksektir.

## İlk çalıştırma

AppImage FHS uyumluluğu nedeniyle NixOS'ta `appimageTools` sarmalayıcısı ile
çalışır. İlk açılışta FairPlay dosyaları şuraya gelir:

```text
~/.config/adam/drm/
```

Web oturumu katalog/AAC içindir. `Settings → Account → Sign In…` altındaki
ayrı oturum FairPlay Lossless içindir ve 2FA ister.

## Doğrulama

- Adam içindeki `Lossless` / `Hi-Res Lossless` rozeti kaynak codec bilgisidir.
- PipeWire, ALAC'i çözdükten sonraki PCM akışını gösterir; `pw-dump` ile
  `application.name = Adam` düğümünün `format` ve `rate` alanlarına bakılır.
- `Hi-Res Lossless` seçiliyken PipeWire hâlâ 48 kHz gösteriyorsa kaynak
  Lossless olsa bile çıkış zincirinde downsample vardır.

Örnek:

```bash
pw-dump | jq -r '.[] | select(type=="object" and .type=="PipeWire:Interface:Node" and ((.info.props["application.name"] // "")|test("Adam";"i"))) | {id, state:.info.state, rate:.info.props["node.rate"], format:.info.params.EnumFormat[0]}'
```

## Güvenlik notu

Adam kaynak kodlu olsa da Apple'ın resmi uygulaması değildir; FairPlay bileşeni
kapalı Android kütüphanelerine dayanır, AppImage release imzalı değildir ve
Electron renderer `--no-sandbox` ile çalışır. Apple hesabı/2FA yalnızca bilinçli
olarak kullanılmalı, Adam otomatik olarak yeni sürüme yükseltilmemeli ve sistem
`switch` işlemi kullanıcı tarafından yapılmalıdır.
