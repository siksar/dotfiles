# Hibrit: AMD 860M iGPU + NVIDIA RTX 5060 Max-Q (PRIME offload).
{ config, lib, pkgs, ... }:

let
  # Nixpkgs'in ürettiği nvidia-offload oturum yalıtımını (uwsm/env-hyprland) temizlemiyor;
  # Vulkan/EGL süreçlerinin dGPU'yu görebilmesi için kendi sarmalayıcımız.
  nvidia-offload = pkgs.writeShellScriptBin "nvidia-offload" ''
    unset VK_LOADER_DRIVERS_DISABLE VK_DRIVER_FILES VK_ICD_FILENAMES __EGL_VENDOR_LIBRARY_FILENAMES
    export __NV_PRIME_RENDER_OFFLOAD=1
    export __NV_PRIME_RENDER_OFFLOAD_PROVIDER=NVIDIA-G0
    export __GLX_VENDOR_LIBRARY_NAME=nvidia
    export __VK_LAYER_NV_optimus=NVIDIA_only
    exec "$@"
  '';
in
{
  services.xserver.enable = true;
  services.xserver.videoDrivers = [ "amdgpu" "nvidia" ];

  hardware.graphics = {
    enable      = true;
    enable32Bit = true;
  };

  hardware.nvidia = {
    modesetting.enable = true;
    open           = true;
    nvidiaSettings = true;
    # Sürücü 615.78.08 (mkDriver ile pinli; kilitli nixpkgs latest de 615.78.08'e ulaştı).
    # 615.78.08 dahil (620.x'te de) Linux 7.3+ kthread nullfs kök değişikliği yüzünden RTD3
    # probe'da düşüyor → aşağıda passthru.open'a NVIDIA/open-gpu-kernel-modules PR #1512
    # yaması uygulanır. Yukarı akış birleşip sürücü yükselince pini ve yamayı birlikte sil.
    # Clang (CachyOS-lto) ile nvidia-open nv-linux.h'te const gpio_device yüzünden -Werror'a takılıyor;
    # yalnız o tanı hatadan çıkarılır (davranışsal etkisi yok). Düzelince sil.
    # Kullanıcı-alanı gcc'ye döndürülür: clang stdenv clang/llvm lib'lerini kapanışa sokuyordu (+1.4 GiB);
    # çekirdek modülü (passthru.open) clang'da kalır.
    package =
      let
        drv = config.boot.kernelPackages.nvidiaPackages.mkDriver {
          version            = "615.78.08";
          sha256_64bit       = "sha256-Pj9t3cLudnoIGFMAr3vjyyhuznZpjS3eNSRZl4LQf/4=";
          sha256_aarch64     = "sha256-UHYBE1AYHoGgMfD9AS/jX+S+N8eCDWUft6qolK9Eejc=";
          openSha256         = "sha256-HBINiOjL0ZJLIAJeNIBYHBnwgUXtNwPPtnFpAI1YwF4=";
          settingsSha256     = "sha256-inDRpG02sdDgHmlqgu/DsgK8OFdOt1fZIYyXdhlGC/c=";
          persistencedSha256 = "sha256-RzeR6Ldct6MUxjnXRyThdh5Y3jjMehTVg85MtwuWNX4=";
        };
        base = drv.override {
          inherit (pkgs) stdenv;
        };
      in
      base.overrideAttrs (o: {
        passthru = o.passthru // {
          open = o.passthru.open.overrideAttrs (
            m:
            let
              prev = m.NIX_CFLAGS_COMPILE or "";
            in
            {
              # Linux 7.3+ nullfs kthread RTD3 düzeltmesi (NVIDIA/open-gpu-kernel-modules#1507,
              # PR #1512, NV bug 7039712): nv_get_pci_sysfs_config() filp_open'ı scoped_with_init_fs()
              # içinde çağırır; 615.78.08 bağlamına uyarlandı.
              patches = (m.patches or [ ]) ++ [ ./nvidia-open-linux-7.3-rtd3.patch ];
              # macro-prefix-map: 7.3 başlıklarındaki WARN/BUG __FILE__'ları kernel.dev yolunu .ko'ya
              # gömüyor; zstd'li çıktıda hash bazen okunur kalıp allowedReferences = [ ]'e takılıyordu
              # (615.78.08 derlemesi, 1 Kas 2026). Yol kırpılınca referans kalmaz, kod değişmez.
              NIX_CFLAGS_COMPILE =
                prev
                + lib.optionalString config.boot.kernelPackages.kernel.stdenv.cc.isClang
                  " -Wno-error=incompatible-pointer-types-discards-qualifiers"
                + " -fmacro-prefix-map=${config.boot.kernelPackages.kernel.dev}/=";
            }
          );
        };
      });
    # nvidia-powerd: ACBT bütçesiyle GPU tavanını 50W→75W+ yapar (Dynamic Boost).
    dynamicBoost.enable = true;
    # finegrained → NVreg_DynamicPowerManagement=0x02 + udev power/control=auto (canlıda ikisi de yerinde).
    # 21 Eki 2026 (scripts/dgpu-rtd3-probe.sh): 7.2.6/7.2.11'de RTD3 çalışıyordu, 7.3'ten beri
    # "Runtime D3 status: Not supported" (~3 W boşta). 22 Kas 2026 (7.3.5-zen1 + 615.78.08):
    # canlı nvidia.ko sökümüyle kök neden doğrulandı — Linux 7.3 kthread'leri boş nullfs'te başlattığı
    # için nv_pci_probe_body'deki filp_open("/sys/bus/pci/.../config") düşüp sysfs_config_file=NULL
    # bırakıyordu (NV bug 7039712). Yukarıdaki PR #1512 yaması bunu düzeltir; kullanıcı alanı tutucuları
    # da (Hyprland AQ_DRM_DEVICES + uwsm/env-hyprland Vulkan/EGL yalıtımı) ayrıca kapatıldı.
    powerManagement = {
      enable      = true;
      finegrained = true;
    };
    prime = {
      offload = {
        enable           = true;
        # Özel nvidia-offload yukarıda (oturumun Vulkan/EGL yalıtımını unset eder).
        enableOffloadCmd = false;
      };
      nvidiaBusId = "PCI:100:0:0";
      amdgpuBusId = "PCI:101:0:0";
    };
  };

  environment.variables = {
    LIBVA_DRIVER_NAME = "radeonsi";
    VDPAU_DRIVER      = "radeonsi";
  };

  environment.systemPackages = with pkgs; [
    libva-utils
    vdpauinfo
    nvidia-offload
  ];
}
