{ lib, pkgs, ... }:

let
  korPower = (import ../../lib/kor { inherit lib; }).v.power;
in
{
  services.power-profiles-daemon.enable = true;

  services.printing.enable = false;

  # Çekirdeğin kendisi linux.nix'te (7.3 + CachyOS + znver5); burada yalnız güç parametreleri.

  boot.initrd.kernelModules = [ "amdgpu" ];

  boot.blacklistedKernelModules = [ "amdxdna" ];

  boot.consoleLogLevel = 0;

  boot.kernelParams = [
    # mitigations= YOK: azaltmalar derleme zamanında kapalı (linux.nix CPU_MITIGATIONS=n), çekirdek
    # cmdline'ı yok sayıyordu ("Kernel compiled without mitigations, ignoring 'mitigations'").
    # Eski "~%3-7 kazanç" ölçülmemişti; A/B için linux.nix zixar.kernel.mitigations.

    "amd_pstate=active"
    # amdgpu.gfx_off diye parametre yok (kernel reddeder).
    # amdgpu.abmlevel=4 KULLANILMIYOR: verilirse çekirdek ABM'yi AC'de de 4'e kilitler (renk kaybı)
    # ve sysfs panel_power_savings düğümünü hiç oluşturmaz. AC/BAT ABM kararını power-display.nix verir.

    # zswap kapalı: zram ile çift sıkıştırma olmasın.
    "zswap.enabled=0"

    # lazy RCU (CachyOS RCU_LAZY_DEFAULT_OFF=y → boot parametresiyle açılır). Lazy kuyruk YALNIZ
    # offload edilmiş (nocb) CPU'larda çalışır (7.3 kernel/rcu/Kconfig:349, tree.c __call_rcu_common):
    # 21 Eki 2026'ya kadar rcu_nocbs= yoktu, rcuo iş parçacığı 0 → parametre ölüydü ve "+0.88 W"
    # (2026-09-01, iki çekirdeğin toplam farkı) ona hiç ayrılmamıştı. rcu_nocbs=all ile etkin;
    # ölçüm (reboot'lu A/B): scripts/rcu-lazy-ab.sh. Kazanç çıkmazsa ikisini birden sil.
    "rcu_nocbs=all"
    "rcutree.enable_rcu_lazy=1"

    "nowatchdog"  # soft + NMI watchdog ikisi de kapalı (nmi_watchdog=0 alt kümesiydi)
    "pcie_aspm=force"
    "pcie_aspm.policy=powersupersave"
    "pcie_port_pm=force"
    "workqueue.power_efficient=1"
    "mem_sleep_default=s2idle"
    "nohibernate"  # hibernate kapalı: aşağıdaki not

    "quiet"
    "rd.systemd.show_status=false"
    "rd.udev.log_level=3"
    "udev.log_priority=3"
    # boot.shell_on_fail bilerek YOK: kök bağlanamazsa initrd'de parolasız root kabuğu açar;
    # LUKS ile birlikte kilit sonrası fiziksel erişimde açık kapıdır. Bkz. Documentation/luks-secureboot.md.
  ];

  # HDA power_save'in tek tanımı burası (cmdline'da kopyası yok). mkOrder 2000: başka
  # modprobe blokları sonra gelip ezmesin; modprobe'da aynı parametrenin sonuncusu geçer.
  boot.extraModprobeConfig = lib.mkOrder 2000 ''
    options rtw89_pci disable_clkreq=0 disable_aspm_l1=0 disable_aspm_l1ss=0
    options rtw89_core disable_ps_mode=n
    options snd_hda_intel power_save=1 power_save_controller=Y
  '';

  boot.kernel.sysctl = {
    "vm.dirty_writeback_centisecs" = 6000;
    "vm.dirty_expire_centisecs"   = 6000;
  };

  # commit=60: jbd2 her 5 s NVMe'yi uyandırıyordu. lazytime + noatime.
  fileSystems."/".options = [ "noatime" "lazytime" "commit=60" ];

  # powertop --auto-tune YOK: açılışın kritik yolunda 3.9 s koşuyor, sysctl/udev'den sonra gelip
  # writeback'i, girdi istisnalarını ve WiFi PS'i eziyordu (geri yazan ayrı servis gerekiyordu).
  # Bu makinede fiilen yaptığı iş PCI/USB runtime PM = auto ve WoL kapalı; aynısı udev'de, tek geçişte.
  # mkBefore: genel "auto" 99-local.rules'un başında → aynı olayda sonra gelen cihaz istisnaları
  # (girdi burada, DAC usb-dac.nix'te) "on" ile ezer. /proc/acpi/wakeup TOGGLE'dır, kullanma.
  services.udev.extraRules = lib.mkMerge [
    (lib.mkBefore ''
      ACTION=="add", SUBSYSTEM=="pci", TEST=="power/control", ATTR{power/control}="auto"
      ACTION=="add", SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_device", TEST=="power/control", ATTR{power/control}="auto"
      ACTION=="add", SUBSYSTEM=="net", KERNEL=="eno1", RUN+="${pkgs.ethtool}/bin/ethtool -s eno1 wol d"
    '')
    ''
      # power/control="on"      : autosuspend kapalı (dahili klavye askıda tuş gecikmesi yapıyordu)
      # power/wakeup="disabled" : uykudayken sistemi uyandıramasın
      ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="0414", ATTR{idProduct}=="8104", ATTR{power/control}="on", ATTR{power/wakeup}="disabled"
      ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="258a", ATTR{idProduct}=="0049", ATTR{power/control}="on", ATTR{power/wakeup}="disabled"
      ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="22d4", ATTR{idProduct}=="1503", ATTR{power/control}="on", ATTR{power/wakeup}="disabled"
      # Sahte s2idle uyanışlarını kes (kapak PNP0C0D:00 ve güç tuşu PNP0C0C:00 açık kalır).
      ACTION=="add", SUBSYSTEM=="i2c", KERNEL=="i2c-ELAN0A05:00", TEST=="power/wakeup", ATTR{power/wakeup}="disabled"
      ACTION=="add", SUBSYSTEM=="pci", KERNEL=="0000:63:00.0", TEST=="power/wakeup", ATTR{power/wakeup}="disabled"
      ACTION=="add", SUBSYSTEM=="serio", KERNEL=="serio0", TEST=="power/wakeup", ATTR{power/wakeup}="disabled"
    ''
  ];

  # Hibernate KAPALI (nohibernate): freeze amdgpu TTM'yi bozuyor → oyunda tam kilitlenme.
  # Geri açılırsa: boot.resumeDevice = (builtins.head config.swapDevices).device; gerekir.

  # Kapak / suspend tuşu düz s2idle (mem_sleep'te deep yok).
  services.logind.settings.Login = {
    # Kor Merkezi → Güç ve gece → Kapak (suspend | lock | ignore).
    HandleLidSwitch              = korPower.lid;
    HandleLidSwitchExternalPower = korPower.lidAC;
    HandleSuspendKey             = "suspend";
    # Uyanış sonrası kısa süre içinde kapak tetiklerini yoksay (s2idle geri uyku yarışı).
    HoldoffTimeoutSec            = "5s";
  };
}
