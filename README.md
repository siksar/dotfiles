# nixos-zixar

Flake tabanlı NixOS: **Gigabyte AERO X16 (EG61H)**, kullanıcı `zixar`, host `nixos`.
Masaüstü: Hyprland (UWSM, varsayılan) + [Ryoku](https://github.com/aethctl/Ryoku-on-NixOS);
giriş SDDM + Ryoku greeter. Ryoku oturumu ayrı config katmanında koşar
(`~/.local/share/ryoku/xdg-config`, bkz. `system/desktop/ryoku-session.sh`).

```bash
nh os switch                                               # günlük (HM dahil; ayrı HM yolu yok)
nixos-rebuild build --flake /home/zixar/nixos-zixar#nixos  # aktivasyonsuz kontrol
bash scripts/verify-context.sh                             # iki eval + statix + deadnix
```

`/etc/nixos` bu repoya symlink. Pil watt'ı: `current_now × voltage_now / 1e12`
(firmware `power_now` bildirmez).

## Geri alma

Kötü bir `switch` sonrası, en kolaydan en köklüye:

1. **Açılışta (sistem açılmıyorsa):** Limine menüsünden önceki nesli seç (en fazla
   `boot.generations` kadar, varsayılan 10; `lib/kor/schema.json`). Geçici, yeniden başlatınca
   kaybolur; kalıcı yapmak için açılan sistemde aşağıdaki adım.
2. **Çalışan sistemde:** `sudo nixos-rebuild switch --rollback` (bir önceki nesle döner ve
   önyükleme girdisini de ona çevirir). Belirli nesil: `nixos-rebuild list-generations`, sonra
   `sudo /nix/var/nix/profiles/system-<N>-link/bin/switch-to-configuration switch`.
3. **Home Manager** ayrı nesil tutmaz (NixOS modülü olarak sistemle birlikte döner); tek tek
   dosyalar için `*.hm-backup` yedeklerine bak. Standalone HM yolu yok (bkz. `flake.nix`).

Hangi commit'ten çalıştığını görmek: `nixos-version --configuration-revision` (kirli ağaçta
`<rev>-dirty`). Nesilleri temizlemek için `ngc` kullan: `nh clean all --keep 3 --keep-since 4d`
(`nh clean all` tek başına yalnız 1 nesil bırakır, geri alma yolunu siler). ESP'deki eski
systemd-boot girdisi güncellenmeyen donmuş bir kalıntıdır, yedek sayılmaz.

## Kor Merkezi

Bar, başlatıcı, Hyprland, oturum ve Nix ayarlarının GUI'si; inşa et / test et / uygula
düğmeleriyle (`Super+,`, başlatıcıda "Kor Merkezi", ya da `kor-center [sayfa]`).

- Ayarların tek kaynağı `lib/kor/schema.json` (alanlar, varsayılanlar) + `lib/kor/settings.json`
  (yalnız varsayılandan farklılar). Nix bunları `lib/kor/default.nix` ile okur; GUI ve `korctl` yazar.
- Bar/Hyprland/kitty değişiklikleri inşa beklemeden canlı gelir (`~/.local/state/kor/live.*`);
  kalıcı olması için **Uygula** (= inşa + `switch-to-configuration switch`, parola sorar).
- Komut satırı: `korctl state | set <anahtar> <json> | ops start build|test|switch | gens | binds`.
- Gece kipi `night.*` (varsayılan 01:30 → 07:00): ekran, klavye ve fare ışığı söner, uyku kilitlenir.

## Ağaç

```
flake.nix  configuration.nix  home.nix   girdiler/çıktılar, iki katmanın import listeleri
system/    NixOS modülleri (arch/aerox16 = bu donanıma özgü EC/WMI/ACPI)
usr/       sistem geneli programlar
home/      Home Manager modülleri
lib/       iki katmanın ortak verisi/fonksiyonları (theme, gamerun)
scripts/   doğrulama ve ölçüm betikleri
Documentation/  ölçüm defterleri (tarihçe); upstream/ = gönderilecek raporlar
```

## Donanım

| Bileşen | Ayrıntı |
|---|---|
| CPU | AMD Ryzen AI 7 350 (Zen 5, 8C/16T; Zen5c = 1,3,5,7 + SMT) |
| iGPU | Radeon 860M (gfx1152), PCI `65:00.0`, `1002:1114` |
| dGPU | RTX 5060 Max-Q (Blackwell), PCI `64:00.0`, `10de:2d19`; HDMI bu karta bağlı |
| RAM | 32 GB DDR5 5600 |
| Depolama | Kingston OM8PGP4 NVMe 1 TB |
| WiFi | Realtek RTL8852CE (rtw89) |
| Ekran | eDP-1 2560×1600 @ 165 Hz, VRR |
| BIOS | AMI FB0A |
