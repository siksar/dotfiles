# dGPU güç kaynağı yeniden eşitleme (NVIDIA D-Notifier).
# 28 Eki 2026: s2idle uyanışında EC'nin AC/D-Notifier bildirimleri dGPU tam güce dönmeden geliyor
# (NVRM: "Failed to handle Power Source change event, status=0x11" = GPU_NOT_FULL_POWER). GPU son
# gördüğü kademede kalıyor: NVML powerSource=UNDERSIZED, tavan 30 W, yükte P4 → FurMark 37 FPS.
# EC o sırada doğru durumdaydı (DNLV=1 = D1, ACST=1). _Q44 (yalnız Notify PEGP 0xD1..0xD5, DNLV'ye
# göre) elle çağrılınca powerSource=AC, tavan 60→85 W (Dynamic Boost), FurMark 78 FPS.
# _Q44 platformun GÜNCEL kademesini yeniden yollar → idempotent; pilde/zayıf adaptörde de doğru değer.
# _Q37 (Notify ACAD) işe yaramaz: sürücü olay değerini işlemeden önbelleğe alıyor, aynı değeri yutuyor.
{ pkgs, ... }:

let
  resync = pkgs.writeShellScript "aero-dnotifier-resync" ''
    # EC DNLV'yi güncellesin, dGPU uyanışı bitsin.
    sleep 3
    [ -w /proc/acpi/call ] || exit 0
    echo '\_SB.PCI0.SBRG.EC0._Q44' > /proc/acpi/call
    cat /proc/acpi/call > /dev/null
  '';
in
{
  systemd.services.aero-dnotifier-resync = {
    description = "dGPU D-Notifier kademesini EC'den yeniden gönder (uyanış/AC sonrası)";
    serviceConfig = {
      Type = "oneshot";
      ExecStart = resync;
    };
  };

  # --no-block: post-resume ve udev 3 sn beklemesin.
  powerManagement.resumeCommands = ''
    ${pkgs.systemd}/bin/systemctl --no-block start aero-dnotifier-resync.service
  '';

  services.udev.extraRules = ''
    ACTION=="change", SUBSYSTEM=="power_supply", KERNEL=="ACAD", \
      RUN+="${pkgs.systemd}/bin/systemctl start --no-block aero-dnotifier-resync.service"
  '';
}
