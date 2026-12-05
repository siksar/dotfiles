# Bluetooth — kaldırılan eski masaüstü modülünden devralındı (5 Kas 2026); davranış değişmesin diye.
# Eşleştirme ajanı taşınmadı: eşleştirme bluetuith/bluetoothctl ile.
{ ... }:

{
  hardware.bluetooth = {
    enable = true;
    powerOnBoot = true;
    settings = {
      General = {
        Experimental = true;
        FastConnectable = true;
        JustWorksRepairing = "confirm";
        MultiProfile = "multiple";
      };
      Policy.AutoEnable = true;
    };
  };

  # btusb otomatik askıya almasın (denetleyici kopması); ERTM kapalı (bazı cihazlarda bağlantı takılması).
  boot.extraModprobeConfig = ''
    options btusb enable_autosuspend=0
    options bluetooth disable_ertm=1
  '';
}
