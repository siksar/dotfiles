# Fabrika SSDT9 yaması: \_SB.PCI0.GPP9.PEGP.GPS LTGP'yi var olmayan \_SB.PC00.AMW0.LTGP'den
# okuyor (Intel şablon artığı) → AE_NOT_FOUND spam, WMBD 0x4B işlevsiz. initrd ACPI upgrade ile
# binary-patch'li SSDT9 yüklenir.
#
# KORUMA KATMANLARI (BIOS güncellenince yama sessizce yanlış tabloyu ezmesin diye):
#  1) Build-time sha256: yalnız DEPODAKİ dökümün değişmediğini denetler. BIOS güncellemesi bu
#     dosyayı kendiliğinden değiştirmez, yani tek başına BIOS değişimini YAKALAMAZ.
#  2) Çalışma zamanı (aero-acpi-verify, aşağıda): dmi bios_version beklenenden farklıysa VEYA canlı
#     SSDT9 yamalı tabloyla bayt bayt eşleşmiyorsa açılışta yüksek sesli uyarı (journal err +
#     kmsg + başarısız birim). initrd'de koşullu yükleme mümkün değil (cpio bir kez eklenir,
#     çekirdek yalnız imza/OemId/OemTableId/OemRev'e bakar), bu yüzden engelleme değil uyarı.
#     Elle: `sudo aero-acpi-verify`.
{ pkgs, ... }:

let
  # Yamanın doğrulandığı BIOS. Güncellemeden sonra: yeni dökümü al, patch-ssdt9.py'yi doğrula,
  # pristine + sha256 + bu sürümü birlikte güncelle.
  expectedBios = "FB0A";

  pristine       = ./acpi/ssdt9-pristine.dat;
  pristineSha256 = "03b2207ec1db487d3b2235435c5a42778c841ff2286f035bae63b1b639cb01dd";

  acpiOverride = pkgs.runCommand "acpi-ssdt9-pc00fix"
    { nativeBuildInputs = [ pkgs.python3 pkgs.acpica-tools pkgs.libarchive ]; } ''
      # 1) Guard: depodaki dump bozulur/değiştirilirse build DURSUN (BIOS'u değil dosyayı denetler)
      echo "${pristineSha256}  ${pristine}" | sha256sum -c -

      # 2) Binary patch (2x PC00->PCI0, OemRev 0x1000->0x1001, checksum)
      python3 ${./acpi/patch-ssdt9.py} ${pristine} ssdt9-pc00fix.aml

      # 3) Denetim: patch'li tablo temiz disassemble olmalı, doğru path görünmeli
      iasl -d ssdt9-pc00fix.aml
      grep -q 'PCI0.AMW0.LTGP' ssdt9-pc00fix.dsl
      ! grep -q 'PC00' ssdt9-pc00fix.dsl

      # 4) Sıkıştırmasız newc cpio — nixpkgs microcode-amd ile aynı yöntem.
      #    Dosya adı kernel için önemsiz (içerikteki imzaya bakar), path önemli.
      mkdir -p kernel/firmware/acpi "$out"
      cp ssdt9-pc00fix.aml kernel/firmware/acpi/
      touch -d @$SOURCE_DATE_EPOCH kernel/firmware/acpi/ssdt9-pc00fix.aml
      echo kernel/firmware/acpi/ssdt9-pc00fix.aml \
        | bsdtar --uid 0 --gid 0 -cnf - -T - \
        | bsdtar --null -cf - --format=newc @- > "$out/acpi-override.img"
      cp ssdt9-pc00fix.aml "$out/"   # reboot sonrası cmp doğrulaması için
    '';

  verify = pkgs.writeShellApplication {
    name = "aero-acpi-verify";
    # diffutils: cmp. Servis PATH'i yalnız coreutils/findutils/grep/sed/systemd; cmp yokken
    # `cmp -s` 127 dönüp "ne yamalı ne fabrika" yanlış alarmına düşerdi.
    runtimeInputs = [ pkgs.coreutils pkgs.diffutils ];
    text = ''
      # Çıkış: 0 = her şey beklendiği gibi, 1 = BIOS veya tablo uyuşmazlığı.
      patched=${acpiOverride}/ssdt9-pc00fix.aml
      pristine=${pristine}
      expected=${expectedBios}
      bad=0
      loud() {
        bad=1
        echo "<2>aero-acpi-verify: $1"
        echo "<2>aero-acpi-verify: $1" > /dev/kmsg 2>/dev/null || true
      }

      bios=$(cat /sys/class/dmi/id/bios_version 2>/dev/null || echo "?")
      if [ "$bios" != "$expected" ]; then
        loud "BIOS sürümü '$bios', yama '$expected' için doğrulandı. SSDT9 yaması YENİ BIOS'un tablosunu eski içerikle ezmiş olabilir: system/arch/aerox16/acpi.nix'i yeniden doğrula."
      else
        echo "BIOS $bios = beklenen"
      fi

      # Canlı SSDT9'u OemId (ofs 10, 6B) + OemTableId (ofs 16, 8B) ile bul.
      hdr() { head -c 24 "$1" | tail -c 14 | od -An -tx1 | tr -d " \n"; }
      id=$(hdr "$pristine")
      found=""
      for t in /sys/firmware/acpi/tables/SSDT*; do
        [ -r "$t" ] || continue
        if [ "$(hdr "$t")" = "$id" ]; then found=$t; break; fi
      done

      if [ -z "$found" ]; then
        loud "canlı tablolarda SSDT9 (OptRf2/Opt2Tabl) yok veya okunamadı (root gerekir)."
      elif cmp -s "$found" "$patched"; then
        echo "canlı $(basename "$found") = yamalı tablo (override yüklü)"
      elif cmp -s "$found" "$pristine"; then
        loud "canlı $(basename "$found") YAMASIZ fabrika tablosu: initrd override yüklenmedi (AE_NOT_FOUND spam geri gelir)."
      else
        loud "canlı $(basename "$found") ne yamalı ne fabrika tablosuyla eşleşiyor: BIOS tabloyu değiştirmiş olabilir."
      fi
      exit "$bad"
    '';
  };
in
{
  environment.systemPackages = [ verify ];

  # Açılışta bir kez: uyuşmazlıkta birim FAILED kalır (systemctl --failed) ve journal'a err düşer.
  systemd.services.aero-acpi-verify = {
    description = "SSDT9 override + BIOS sürümü denetimi";
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${verify}/bin/aero-acpi-verify";
      ProtectHome = true;
      PrivateNetwork = true;
      NoNewPrivileges = true;
    };
  };

  # amd-ucode mkOrder 1 ile ilk cpio; bu varsayılan sırayla ondan sonra gelir.
  boot.initrd.prepend = [ "${acpiOverride}/acpi-override.img" ];
}
