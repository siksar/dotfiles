# ryzen_smu — SMU/SMN okuma kapısı (/sys/kernel/ryzen_smu_drv). Açılışta YÜKLENMEZ: PCI modalias
# otomatik yüklemesi blacklistedKernelModules ile engelli (21 Eki 2026'da depoda tüketici yok).
# Paket kalır → elle: `sudo modprobe ryzen_smu` (ryzenadj/pm_table denemeleri için). postPatch
# CachyOS ad çakışmalarını ve const imzalarını düzeltir. '' '' içindeki her değişiklik modülü yeniden derletir.
{ config, ... }:

let
  ryzen-smu = config.boot.kernelPackages.callPackage (
    { fetchFromGitHub, kernel, kernelModuleMakeFlags, lib, stdenv }:
    stdenv.mkDerivation {
      pname = "ryzen_smu";
      version = "unstable-2025-09-21";

      src = fetchFromGitHub {
        owner = "kylon";
        repo = "ryzen_smu";
        rev = "d2a4c942398d46ce5f6b97314cf236409d92bb18";
        hash = "sha256-uTYu3RlVRpqwfffPQB+9fLUCX7T0UnkZTSvOgkq1qkg=";
      };

      nativeBuildInputs = kernel.moduleBuildDependencies ++ [ kernel.stdenv.cc ];
      # modules_install ile kurulur: kernelModuleMakeFlags imzayı kmodigest'e verir, Kbuild
      # her .ko için .ko.cer yazar ve çekirdek modules.cer'i bunlardan birleştirir (elle
      # `install` .cer üretmez → modules türetimi düşer). extra/ yolu korunur.
      makeFlags = kernelModuleMakeFlags ++ [
        "KERNEL_BUILD=${kernel.dev}/lib/modules/${kernel.modDirVersion}/build"
        "INSTALL_MOD_PATH=${placeholder "out"}"
        "INSTALL_MOD_DIR=extra"
        "DEPMOD=true"
      ] ++ lib.optionals kernel.stdenv.cc.isClang [
        # Çekirdeğin derleyicisini izler: zixar = clang/LLVM, vanilla = GCC (linux.nix variant).
        "CC=clang"
        "LLVM=1"
      ];

      postPatch = ''
        substituteInPlace drv.c \
          --replace-fail \
            'struct bin_attribute *attr, char *buff' \
            'const struct bin_attribute *attr, char *buff' \
          --replace-fail \
            'static struct bin_attribute *drv_bin_attrs[MAX_BIN_ATTRS_LEN]' \
            'static const struct bin_attribute *drv_bin_attrs[MAX_BIN_ATTRS_LEN]'

        substituteInPlace smu.c \
          --replace-fail \
            '#include <asm/io.h>' \
            '#include <asm/io.h>

        static inline u32 ryzen_smu_cpuid_eax(const u32 leaf)
        {
            u32 eax, ebx, ecx, edx;
            asm volatile("cpuid"
                : "=a"(eax), "=b"(ebx), "=c"(ecx), "=d"(edx)
                : "a"(leaf));
            return eax;
        }

        static inline u32 ryzen_smu_cpuid_ebx(const u32 leaf)
        {
            u32 eax, ebx, ecx, edx;
            asm volatile("cpuid"
                : "=a"(eax), "=b"(ebx), "=c"(ecx), "=d"(edx)
                : "a"(leaf));
            return ebx;
        }'
        substituteInPlace smu.c \
          --replace-fail 'cpuid_eax(0x00000001)' 'ryzen_smu_cpuid_eax(0x00000001)' \
          --replace-fail 'cpuid_ebx(0x80000001)' 'ryzen_smu_cpuid_ebx(0x80000001)'
      '';

      installTargets = [ "modules_install" ];
      installFlags = [
        "-C"
        "${kernel.dev}/lib/modules/${kernel.modDirVersion}/build"
        "M=$(PWD)"
      ];

      dontFixup = true;

      meta = {
        description = "Linux kernel driver exposing AMD Ryzen SMU access";
        homepage = "https://github.com/kylon/ryzen_smu";
        license = lib.licenses.gpl3Only;
        platforms = lib.platforms.linux;
      };
    }
  ) { };
in
{
  boot.extraModulePackages = [ ryzen-smu ];
  # PCI modalias otomatik yüklemesini engelle; gerektiğinde `sudo modprobe ryzen_smu` elle yükler.
  boot.blacklistedKernelModules = [ "ryzen_smu" ];
}
