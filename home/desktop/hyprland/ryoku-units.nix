# MODÜL DEĞİL, fonksiyon: UWSM rice'ının Ryoku'dan aldığı parçalar (default.nix,
# kairos.nix, lyrics.nix, ryoku-bridge.nix aynı yardımcıyı çağırır).
#
# Ryoku'nun sarılı paketleri (ryoku-qs, ryogami…) NixOS'taki ryogami biriminin
# PATH'inde; HM'de yeniden değerlendirilmez (system/desktop/ryoku.nix onları kendi
# nixpkgs sarmalayıcısıyla kuruyor). Birim yalnız desktop.ryoku.enable iken var →
# Kairos barı/başlatıcısı, Super+V panosu, Super+W seçicisi ve Super+M kartı Ryoku'ya
# SERT bağımlı; default.nix bunu assertion'la şart koşar (sessizce barsız kalmasın).
{ lib, osConfig }:

let
  unit = osConfig.systemd.user.services.ryogami or null;

  bin = name: lib.findFirst (lib.hasSuffix "-${name}/bin")
    (throw "ryogami biriminin PATH'inde ${name} yok (Ryoku paketi yeniden adlandırmış olabilir)")
    (lib.splitString ":" unit.environment.PATH);
in
{
  available = unit != null;

  # NixOS ryogami birimi (ExecStart + environment); hypr-ryogami aynısını koşar.
  ryogami = unit;
  # Duvar kağıdı seçicisinin ikilisi (Super+W, ada). Yedek yalnız Ryoku kapalıyken eval'in
  # nixpaths/Paths.js'ten önce default.nix'teki assertion'a ulaşması için.
  ryogamiExec = unit.serviceConfig.ExecStart or "ryogami";

  # Ryoku paketinin bin/ dizini: bin "ryoku-qs" → /nix/store/…-ryoku-qs/bin.
  inherit bin;

  # ryoku-qs: Ryoku'nun QML modülleriyle sarılı quickshell (ada, şarkı kartı, pano yüzeyi).
  qs = "${bin "ryoku-qs"}/ryoku-qs";
}
