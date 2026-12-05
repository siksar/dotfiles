# Çekirdek: kernel.org Linux 7.3 + CachyOS 7.3 tabanı + BORE + Zen 5 (-march=znver5), Clang ThinLTO -O3.
# CachyOS'un 7.3 final sürümü yok (19 Eki 2026: yalnız cachyos-7.3-rc6-1) → taban yamasını
# kendimiz çıkardık; köken ve yeniden üretme: linux/README.md.
# xddxdd mkCachyKernel BİZİM pkgs'imizle çağrılır (kendi nixpkgs pin'i değil): derleyici, nvidia ve
# dış modüller aynı clang'ı görür. Önbellek yok → her bump yerel derleme (~40-60 dk ThinLTO).
{ config, lib, pkgs, inputs, ... }:

let
  # A/B kolu (varsayılan KAPALI → varsayılan yolda drv değişmez). Açınca: CPU_MITIGATIONS=y ile
  # yeniden derleme (~40-60 dk), boot, ölç; eski generation B kolu olur. Ayrıntı: linux/README.md.
  mitigations = config.zixar.kernel.mitigations.enable;
  # Çekirdek araç zinciri LLVM 22: nixpkgs'in GCC 16 ile derlediği lld 21 kısmi bağlamada (`ld -r`)
  # adsız UNDEF semboller yazıyor (NixOS/nixpkgs#571232) → resolve_btfids bağlanmıyor, .ko'lar da
  # aynı yoldan geçiyor. Düzeltme lld 22'de. Yalnız çekirdek için: kernelPackages bu çekirdeğin
  # stdenv'ini (ve makeFlags'teki LLVM 22 yollarını) devraldığından dış modüller de 22 ile derlenir.
  # lld_21 düzelince (nixos-unstable'a inince) bu extend silinebilir; AutoFDO profili aynı LLVM ile üretilmeli.
  pkgsKernel = pkgs.extend (final: _: { llvmPackages = final.llvmPackages_22; });
  mkCachyKernel = pkgsKernel.callPackage "${inputs.cachyos-kernel}/kernel-cachyos/mkCachyKernel.nix" { };

  # AutoFDO: profil yoksa AUTOFDO_CLANG=y ile profil TOPLANABİLİR çekirdek derlenir (yalnız ek
  # DWARF ayrımcıları, çalışma zamanı etkisi yok). scripts/kernel-afdo.sh profili buraya yazar;
  # `git add` sonrası sonraki derleme profille optimize eder.
  afdoProfile = ./linux/kernel.afdo;
  hasAfdoProfile = builtins.pathExists afdoProfile;

  kernel = mkCachyKernel {
    pname = "linux-cachyos-zixar";
    version = "7.3";

    src = pkgsKernel.fetchurl {
      url = "https://cdn.kernel.org/pub/linux/kernel/v7.x/linux-7.3.tar.xz";
      hash = "sha256-hzY8JPEOBjIes2J2VSEJTpRHH2v/i84taz5A858ASVM=";
    };
    # CachyOS 7.3 config'i (linux-cachyos-rc, 7.3.0-rc1 tabanlı); 7.3 final'de olddefconfig'ten geçer.
    cachyosConfigFile = pkgsKernel.fetchurl {
      url = "https://raw.githubusercontent.com/CachyOS/linux-cachyos/7269746718b4352087c1418f67e71bbf45fe3184/linux-cachyos-rc/config";
      hash = "sha256-XlLOyfCohh9Irr0UO2KdQloMCddZXPI+YlLGUyZNBYw=";
    };
    # cpusched = null: mkCachyKernel BORE'u kendi yamalarından ÖNCE uygular, oysa BORE CachyOS
    # tabanının üstüne yazılmış → üçü de `patches`'te, sırayla. cachyosPatchesSrc bu yüzden boş.
    cachyosPatchesSrc = pkgs.emptyDirectory;
    cpusched = null;
    patches = [
      ./linux/0001-cachyos-base-7.3.patch
      ./linux/0002-bore-cachy-7.3.patch
      ./linux/0003-x86-add-MZEN5.patch
    ];

    lto = "thin";
    processorOpt = null; # MZEN5 aşağıda (CachyOS'ta yalnız MZEN4 var)
    hzTicks = "1000";
    # NO_HZ_FULL: zorunlu değil — RCU_NOCB_CPU "RCU_EXPERT || NO_HZ_FULL" ister ve CachyOS config'inde
    # RCU_EXPERT=y (7.3 kernel/rcu/Kconfig:276). nohz_full= CPU'su verilmediği için çalışmada
    # NO_HZ_IDLE gibi davranır (CONTEXT_TRACKING_USER yalnız derlenir). "−0.88 W lazy RCU" gerekçesi
    # ölçülmemişti (power.nix, power.md 2026-09-01). NO_HZ_IDLE'a dönmek yeniden derleme ister; bump'ta düşün.
    tickrate = "full";
    preemptType = "full"; # PREEMPT_DYNAMIC: preempt=lazy|voluntary boot'ta denenebilir
    ccHarder = true;
    hugepage = "always";
    autofdo = if hasAfdoProfile then afdoProfile else true;

    # Sıra: xddxdd temel // CachyOS mkForce // bunlar (son söz). nixpkgs common-config ayrı modül
    # olarak birleşir ve çelişen düz değer eval hatasıdır → hepsi mkForce (tek tek aramaya değmez).
    structuredExtraConfig = with lib.kernel; {
      SCHED_BORE = lib.mkForce yes;

      # Zen 5 / Zen 5c. Çekirdek -mno-sse/-mno-avx ile derlenir → Zen 5'in yeni (vektör) komutları
      # kullanılmaz; znver4'e göre fark yalnız zamanlama/maliyet modeli. Beklenti <%1, ölçülmedi.
      GENERIC_CPU = lib.mkForce no;
      MZEN4 = lib.mkForce no;
      MZEN5 = lib.mkForce yes;
      X86_NATIVE_CPU = lib.mkForce no;

      # 16 iş parçacığı: cpumask tek kelimeye iner, per-cpu alanlar küçülür.
      MAXSMP = lib.mkForce no;
      NR_CPUS = lib.mkForce (freeform "32");

      # Güvenlik azaltmaları derleme zamanında kapalı — tek otorite burası (kullanıcı kararı, bilinçli
      # risk; kazanç ÖLÇÜLMEDİ). Cmdline'daki mitigations= bu çekirdekte etkisiz ("Kernel compiled without
      # mitigations, ignoring 'mitigations'"), o yüzden power.nix'ten kaldırıldı. Canlı (20 Eki 2026):
      # spectre_v2, spec_store_bypass, spec_rstack_overflow, vmscape "Vulnerable".
      # Kalkanlar: retpoline/rethunk thunk'ları, SLS int3'leri ve call-depth-tracking'in fonksiyon
      # başına 16 bayt dolgusu (CALL_PADDING) → daha sıkı I-cache. A/B: zixar.kernel.mitigations.
      CPU_MITIGATIONS = lib.mkForce (if mitigations then yes else no);
      # IBT Intel CET; Zen 5'te çekirdek IBT yok → her fonksiyondaki endbr64 boş yer kaplıyor.
      X86_KERNEL_IBT = lib.mkForce no;

      # Sıcak yoldaki sertleştirmeler (her ayırma/kopya/syscall'da maliyet):
      INIT_ON_ALLOC_DEFAULT_ON = lib.mkForce no; # sayfa önbelleği dahil her ayırmayı sıfırlıyordu
      INIT_STACK_ALL_ZERO = lib.mkForce no;
      INIT_STACK_NONE = lib.mkForce yes;
      HARDENED_USERCOPY = lib.mkForce no;
      SLAB_FREELIST_HARDENED = lib.mkForce no;
      BUG_ON_DATA_CORRUPTION = lib.mkForce no;
      LIST_HARDENED = lib.mkForce no;
      SCHED_STACK_END_CHECK = lib.mkForce no;
      RANDOMIZE_KSTACK_OFFSET_DEFAULT = lib.mkForce no;
      KMALLOC_PARTITION_RANDOM = lib.mkForce no; # kmalloc'u rastgele kopya önbelleklere bölüyordu

      # Ayırma profillemesi: nixpkgs açık + varsayılan etkin zorluyor (CachyOS kapalı). Her
      # ayırmada sayaç günceller ve ayırma noktalarının __FILE__ yollarını modüllere gömer →
      # nvidia-open çıktısı -dev'e referans verip allowedReferences'a takılıyordu.
      MEM_ALLOC_PROFILING = lib.mkForce no;
      MEM_ALLOC_PROFILING_ENABLED_BY_DEFAULT = lib.mkForce no;

      # Modüller zstd: xz'den hızlı açılır (modprobe/boot); kmod --with-zstd.
      MODULE_COMPRESS_XZ = lib.mkForce no;
      MODULE_COMPRESS_ZSTD = lib.mkForce yes;

      # Bu makinede olamayacak alt sistemler: yalnız derleme süresi/boyut (autoModules hepsini
      # modül yapıyordu). USB ile takılabilecek sınıflara (depolama, HID, ses, ağ, UVC, gamepad) dokunulmadı.
      XEN = lib.mkForce no;
      HYPERV = lib.mkForce no;
      STAGING = lib.mkForce no;
      INFINIBAND = lib.mkForce no;
      ISDN = lib.mkForce no;
      ATM = lib.mkForce no;
      PCCARD = lib.mkForce no;
      MEDIA_DIGITAL_TV_SUPPORT = lib.mkForce no;
      MEDIA_ANALOG_TV_SUPPORT = lib.mkForce no;
      DRM_I915 = lib.mkForce no;
      DRM_XE = lib.mkForce no;
      DRM_RADEON = lib.mkForce no;
      DRM_NOUVEAU = lib.mkForce no; # nvidia-open kullanılıyor; NixOS nouveau'yu zaten kara listeye alıyor
      CHROME_PLATFORMS = lib.mkForce no;
      SURFACE_PLATFORMS = lib.mkForce no;
    } // lib.optionalAttrs (!mitigations) {
      # A/B açık kolunda SLS CachyOS varsayılanına bırakılır (Kconfig: CPU_MITIGATIONS'a bağlı).
      MITIGATION_SLS = lib.mkForce no;
    };
  };
in
{
  # Günlük 7.3.x / CachyOS final sinyali (yalnız bildirir; çekirdek drv'sine dokunmaz).
  imports = [ ./linux-update-check.nix ];

  # Çekirdek seçimi. "zixar": aşağıdaki kendi 7.3'ümüz (znver5, AutoFDO, azaltmasız; yerel derleme).
  # "vanilla": nixpkgs'in linux_7_3'ü (inputs.nixpkgs-kernel, cache.nixos.org; derleme yok): genel
  # x86-64, GCC, NixOS varsayılan config'i. Seçenek açıp kapamak gerekirse buradan override edilir.
  # 1 Kas 2026: 7.3'te RTD3 "Not supported" kendi çekirdeğimize mi özgü, A/B için eklendi.
  options.zixar.kernel.variant = lib.mkOption {
    # "lts": ana nixpkgs'in linux_6_18'i (önbellekli; linux_7_2 nixpkgs'ten kaldırıldı).
    # "zen" / "xanmod": nixpkgs linux_zen / linux_xanmod_latest (7.3.4, önbellekli, derleme yok).
    # 1 Kas 2026: 7.3.0'da dGPU RTD3 "Not supported" (vanilla 7.3 dahil); 7.2.x'te "Enabled (fine-grained)".
    # 7.3.4'e geçince /proc/driver/nvidia/gpus/*/power ile RTD3'ü yeniden ölç.
    type = lib.types.enum [ "zixar" "vanilla" "lts" "zen" "xanmod" ];
    default = "zixar";
    description = "Kullanılacak çekirdek (system/kernel/linux.nix).";
  };

  options.zixar.kernel.mitigations.enable = lib.mkEnableOption ''
    derleme zamanı CPU güvenlik azaltmaları (CPU_MITIGATIONS=y) — yalnız A/B ölçümü için;
    açmak çekirdeği yeniden derletir'';

  config =
    let
      # allowUnfree: dış modüller (nvidia) bu çekirdeğin stdenv'iyle değerlendirilir; config drv'yi değiştirmez.
      # 19 Kas 2026: ana nixpkgs d4f25a3'teki 7.3.4-zen1'de kernel/workqueue.c:3332 merge hatası var
      # (`if (worker->task)` dışında kalan ikinci `worker->task->se.sum_exec_runtime` erişimi → ilk
      # bh_worker / xhci_pci kesmesinde process_one_work+0xb5 NULL dereference panic). 7.3.4-zen2'de
      # düzeltildi; nixpkgs-kernel üzerinden önbellekten alınır. Ana nixpkgs >= 7.3.4-zen2 olunca
      # pkgs.linux_zen'e dönülebilir.
      nixpkgsKernel = import inputs.nixpkgs-kernel {
        inherit (pkgs.stdenv.hostPlatform) system;
        config.allowUnfree = true;
      };
    in
    {
      # Dış modüller (nvidia-open) çekirdeğin kendi stdenv'iyle derlenir; kullanıcı alanı bizim pkgs'imizden.
      boot.kernelPackages = pkgs.linuxPackagesFor (
        if config.zixar.kernel.variant == "zen" then nixpkgsKernel.linux_zen
        else if config.zixar.kernel.variant == "xanmod" then pkgs.linux_xanmod_latest
        else if config.zixar.kernel.variant == "lts" then pkgs.linux_6_18
        else if config.zixar.kernel.variant == "vanilla" then nixpkgsKernel.linux_7_3
        else kernel
      );

      # Toplama evresinde vmlinux (dev çıktısı) GC'ye gitmesin: kernel-afdo.sh profili boot edilen
      # çekirdeğin vmlinux'undan üretir. Profil depoya girince sabitleme kalkar.
      system.extraDependencies = lib.optional (!hasAfdoProfile && config.zixar.kernel.variant == "zixar") kernel.dev;

      boot.kernelParams = [
        # PREEMPT_DYNAMIC açık (zen ve zixar): lazy preemption derleme/arka plan yükünde throughput'u
        # korurken masaüstü/oyun gecikmesini full preempt'e yakın tutar.
        "preempt=lazy"
        # Bus-lock #DB tuzağı: split_lock_mitigate=0 zaten gecikme cezası vermiyor ama her kilitli
        # bölünmüş erişim yine trap. Eski oyunlar (Proton) bunu sık yapar.
        "split_lock_detect=off"
        # auditd yok (security.audit kapalı) → syscall audit bağlamı hiç kurulmasın.
        "audit=0"
      ];

      # Ayrıcalıksız kullanıcıların eBPF syscall'ına erişimini kapat (JIT/bilgi sızıntısı önlemi).
      boot.kernel.sysctl."kernel.unprivileged_bpf_disabled" = 1;
    };
}
