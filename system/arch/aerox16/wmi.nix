# Gigabyte WMI/EC: kendi sürücümüz aero_eg61h (~/aero-eg61h) + acpi_call ile ham EC yazımı.
# UYARI: 0x4B ve 0xF1-F3 EC tarafından geri yazılıyor.
{ inputs, pkgs, ... }:

{
  imports = [ "${inputs.aero-eg61h}/nix/aero-eg61h.nix" ];

  hardware.aero-eg61h = {
    enable = true;

    # AC'de responsive, pilde balanced: aynı duty merdiveni, responsive eşikleri ~14 °C erken.
    fanMode.ac = "responsive";
    fanMode.battery = "balanced";

    # Makine neredeyse hep fişte (25 Eki: 4 ayda 65 döngü, kapasite %91,3): %100'de beklemesin.
    chargeLimit = 80;

    # ACBT (0x4C, ×8W): AC'de 80W → nvidia-powerd tavanı 50→75W+. gpu_boost (0x51) YAZILMAZ:
    # bu DSDT'de 3 = dGPU eject.
    gpuBoost.ac = 10;
    gpuBoost.battery = 0;

    # input git+file: aero-eg61h'deki değişiklik commit + `nix flake update aero-eg61h` ister.
    # GUI (gui.enable) kullanıcı uygulaması olarak usr/aero-eg61h.nix'te.
  };

  # Çıplak Fn tuşu F20 gönderiyor, xkb onu XF86AudioMicMute'a eşliyor → kernel seviyesinde sustur.
  services.udev.extraHwdb = ''
    evdev:input:b0003v0414p8104*
     KEYBOARD_KEY_7006f=reserved
  '';

  # Açılış yarışı (BAT1 geç bağlanınca aero-charge-limit erken düşmesin) ve uyanış sonrası BCPS=4 koruması.
  services.udev.extraRules = ''
    ACTION=="add", SUBSYSTEM=="power_supply", KERNEL=="BAT1", \
      RUN+="${pkgs.systemd}/bin/systemctl --no-block start aero-charge-limit.service"
  '';

  powerManagement.resumeCommands = ''
    ${pkgs.systemd}/bin/systemctl --no-block start aero-charge-limit.service
  '';

  # zixar'ın diğer birimleri aero-eg61h.nix'te tanımlı; burada yalnızca aero-charge-limit.service eklenir.
  # abla için Kor Merkezi (Seyahat Kipi / Fan Modu) etkin oturumda şifresiz çalışsın.
  security.polkit.extraConfig = ''
    polkit.addRule(function(action, subject) {
      var unit = action.lookup("unit");
      if (action.id == "org.freedesktop.systemd1.manage-units" &&
          action.lookup("verb") == "start" && unit) {
        if (subject.user == "zixar" && unit == "aero-charge-limit.service") {
          return polkit.Result.YES;
        }
        if (subject.user == "abla" && subject.active &&
            (unit == "aero-charge-limit.service" ||
             unit == "aero-fan-cycle.service" ||
             unit.indexOf("aero-set-fan@") === 0 ||
             unit.indexOf("aero-set-charge@") === 0)) {
          return polkit.Result.YES;
        }
      }
    });
  '';

  # aero-power-profile, game-perf.service aktifken fan_mode yazmaz (oyunun fan kipini ezmesin).
}
