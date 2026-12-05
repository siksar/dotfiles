# Ada ölçüleri (bar.nix).
let
  header = 26;
in
{
  inherit header;
  radius = 18; # adanın alt köşeleri
  fillet = 14; # üst kenarla birleşen içbükey köşenin yarıçapı

  panelWidth = 560;

  # Yay fiziği (waybar-island.patch): [tepki süresi s, sönüm]; sönüm < 1 aşıp esner.
  spring = {
    open = [ 0.55 0.58 ];
    close = [ 0.42 1.0 ];
  };

  # Pencere SABİT boyutta (yeniden boyutlama 1 px titretiyordu); en büyük hal + aşma
  # payı sığmalı, ÇİFT olmalı. Giriş bölgesi adayla sınırlı (yama updateInputShape),
  # fazla yükseklik tıklama yutmaz; yalnız saydam tampon büyür. Ölçüm (10 Kas 2026,
  # başsız sway, medya oynatıcılı): açık ada 324 px, yay aşımı dahil tepe 356 px
  # (genişlikte 636 px); 400 px ≈ %12 pay bırakır. Panele satır eklenirse yeniden ölç.
  window = {
    width = 760;
    height = 400;
  };
}
