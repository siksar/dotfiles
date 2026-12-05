# USB DAC dongle'ları — WebHID EQ araçları için hidraw uaccess (systemd hidraw'a genel uaccess vermez).
{ pkgs, ... }:

let
  # vid/pid KÜÇÜK harf: udev ATTR karşılaştırması dizesel.
  dacAccessRules = vid: pid: ''
    # hidraw düğümü — WebHID'in açtığı dosya. ATTRS{} (ATTR{} değil): hidraw
    # düğümünün kendi idVendor'ı yoktur, değer üst USB cihazından miras alınır.
    # uaccess = oturumu açık kullanıcıya ACL; MODE/GROUP yalnız yedek katman
    # (logind oturumu görmezse, ör. uzak oturum/servis). 0666 yerine 0660+users:
    # tek kullanıcılı makinede erişim aynı, dünyaya açık düğüm bırakmıyor.
    KERNEL=="hidraw*", SUBSYSTEM=="hidraw", ATTRS{idVendor}=="${vid}", ATTRS{idProduct}=="${pid}", TAG+="uaccess", MODE="0660", GROUP="users"

    # USB cihaz düğümünün kendisi — tarayıcının cihazı numaralandırıp
    # seçiciye koyabilmesi (WebUSB yolu) ve çekirdek arayüzünü çözmesi için.
    SUBSYSTEM=="usb", ATTR{idVendor}=="${vid}", ATTR{idProduct}=="${pid}", TAG+="uaccess", MODE="0660", GROUP="users"
  '';

  # Autosuspend kapalı: USB ses cihazı askıya alınınca HID arayüzü de
  # uyur, uyanma gecikmesi rapor alışverişini zaman aşımına düşürebilir.
  # Idle bütçesine (4,28 W) etkisi yok — kural yalnız cihaz TAKILIYKEN
  # uygulanır, dongle çıkınca geriye hiçbir şey kalmaz; yoklama/timer yok.
  dacPowerRule = vid: pid: ''
    ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="${vid}", ATTR{idProduct}=="${pid}", ATTR{power/control}="on"
  '';
in
{
  # uaccess SIRALAMA TUZAĞI: extraRules 99-local.rules'a yazar ama etiketi ACL'e çeviren
  # 73-seat-late.rules daha önce koşar → uaccess satırları 73'ten önce sıralanan kendi dosyasında OLMALI.
  services.udev.packages = [
    (pkgs.writeTextFile {
      name = "usb-dac-udev-rules";
      destination = "/etc/udev/rules.d/70-usb-dac.rules";
      text = dacAccessRules "31b2" "0113";
    })
  ];

  # Kiwi Ears AD1 Pro (31b2:0113). power.nix'in genel USB "auto" kuralından sonra eşleşir (mkBefore).
  services.udev.extraRules = dacPowerRule "31b2" "0113";
}
