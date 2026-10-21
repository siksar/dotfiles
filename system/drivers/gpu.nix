# Hibrit: AMD 860M iGPU + NVIDIA RTX 5060 Max-Q (PRIME offload).
{ config, pkgs, ... }:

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
    # Sürücü nvidiaPackages.latest. Geri pinleme: mkDriver { version + hash }.
    # Clang (CachyOS-lto) ile nvidia-open nv-linux.h'te const gpio_device yüzünden -Werror'a takılıyor;
    # yalnız o tanı hatadan çıkarılır (davranışsal etkisi yok). Düzelince sil.
    # Kullanıcı-alanı gcc'ye döndürülür: clang stdenv clang/llvm lib'lerini kapanışa sokuyordu (+1.4 GiB);
    # çekirdek modülü (passthru.open) clang'da kalır.
    package =
      let
        base = config.boot.kernelPackages.nvidiaPackages.latest.override {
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
              NIX_CFLAGS_COMPILE =
                prev + " -Wno-error=incompatible-pointer-types-discards-qualifiers";
              # 7.3: dmem_cgroup_register_region() struct dmem_cgroup_init alıyor; 615.71.09'un
              # conftest'i imzayı değil yalnız varlığı yokluyor. 615.78+ kendi probe'unu getirir → sil.
              patches = (m.patches or [ ]) ++ [ ../kernel/linux/nvidia-open-7.3-dmem-cgroup.patch ];
            }
          );
        };
      });
    # nvidia-powerd: ACBT bütçesiyle GPU tavanını 50W→75W+ yapar (Dynamic Boost).
    dynamicBoost.enable = true;
    # finegrained → NVreg_DynamicPowerManagement=0x02 + udev power/control=auto (canlıda ikisi de yerinde).
    # GERİLEME (21 Eki 2026, scripts/dgpu-rtd3-probe.sh): 7.3 çekirdeğinden beri sürücü probe'da
    # "Runtime D3 status: Not supported" diyor, dGPU hiç uyumuyor (~3 W boşta). 7.2.6/7.2.11 boot'larında
    # RTD3 uyanması onlarca, 7.3.0'da 0; sürücü 615.71.09, NVreg ayarları ve ACPI (_PR3 → PG00, JT caps)
    # iki tarafta aynı → yapılandırmayla düzelmiyor. Sıradaki adım: eski 7.2.11 generation'ı boot edip
    # betiği koş; 7.3'te bir boot nvidia.NVreg_ResmanDebugLevel=0 ile hangi kontrolün düştüğünü oku
    # (RmCheckRtd3GcxSupport: GC6/GCOFF desteği, _PR3, sysfs config dosyası). nvidia ≥ 615.78 (resmî 7.3
    # desteği) gelince ilk deneme o. İkincil engel: Zen RDD süreci /dev/nvidia0'ı açık tutuyor.
    powerManagement = {
      enable      = true;
      finegrained = true;
    };
    prime = {
      offload = {
        enable          = true;
        enableOffloadCmd = true;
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
  ];
}
