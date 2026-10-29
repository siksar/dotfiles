{
  description = "NixOS Flake Configuration with unstable channel";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    stylix = {
      url = "github:nix-community/stylix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # nix-index haftalık veritabanı + comma; follows güvenli (fetchurl).
    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    zen-browser = {
      url = "github:0xc000022070/zen-browser-flake";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };

    # Helium: nixpkgs'te yok; upstream'de binary cache yok → follows güvenli.
    helium-browser = {
      url = "github:oxcl/nix-flake-helium-browser";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Proton-CachyOS. follows EKLEME: cache hash'leri kendi nixpkgs pin'ine bağlı.
    chaotic.url = "github:chaotic-cx/nyx/nyxpkgs-unstable";
    # CachyOS çekirdek kalıbı (xddxdd): yalnız mkCachyKernel.nix kullanılır, bizim pkgs'imizle
    # (system/kernel/linux.nix). Paketleri/attic önbelleği kullanılmıyor. follows EKLEME.
    cachyos-kernel.url = "github:xddxdd/nix-cachyos-kernel";

    # Ryoku masaüstü (system/desktop/ryoku.nix). Upstream kendi nixpkgs pin'ini önerir ama
    # pin'in glibc'si eskiyse Hyprland/niri/quickshell sistemin mesa'sını yükleyemez
    # (GLIBC_2.43 not found → iGPU açılmaz, compositor çöker; 9 Eki). follows ŞART.
    ryoku = {
      url = "github:aethctl/Ryoku-on-NixOS";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.ryokuPackagesNixpkgs.follows = "nixpkgs";
      # hermesAgent.inputs.nixpkgs.follows = "nixpkgs" DENENDİ ve bırakıldı (21 Eki 2026):
      # ikinci glibc 2.42 + ~3,3 GiB kopya paket gidiyor (drv closure'unda yalnız 2.44 kalıyor)
      # AMA hermes upstream önbellek isabetini kaybeder: nix build --dry-run 28 → 1277 drv
      # (nodejs-26 + uv2nix Python wheel'leri + ~700 npm tgz) yerel derleme çıkarıyor.
      # Ryoku'nun kendi test ettiği pin kalır; derleme maliyetini kabul edersen satırı aç.
    };

    # niri cam efekti (kırılma/kenar ışığı/saçılma, hyprglass karşılığı): yalnız kaynak
    # dosyaları; sistemin pkgs.niri'sine postPatch ile uygulanır (ryoku.nix). flake=false:
    # kendi nixpkgs'i glibc/mesa uyumsuzluğu getirirdi (yukarıdaki Ryoku notu).
    # Kullanımda: Ryoku niri katmanındaki user.kdl `liquid-glass` bloğu stok niri'de ayrışmaz.
    # Rev sabit: 8 dosya sistemin niri'siyle birlikte derlendiği için `nix flake update`
    # bunu sessizce ilerletip Rust derlemesini kırmasın; bilerek yükselt.
    niri-glass = {
      url = "github:zaroutt/Niri-glass/72ee16331994b43a9460b713b828a218a023a857";
      flake = false;
    };

    # aero_eg61h: bu makinenin WMI/platform sürücüsü (yerel git deposu, flake değil).
    aero-eg61h = {
      url = "git+file:///home/zixar/aero-eg61h";
      flake = false;
    };
  };

  outputs = inputs @ { self, nixpkgs, home-manager, stylix, ... }:
    let
      system = "x86_64-linux";
      nixpkgsConfig = {
        allowUnfree = true;
      };
    in {
      nixosConfigurations.nixos = nixpkgs.lib.nixosSystem {
        inherit system;
        specialArgs = { inherit inputs; };
        modules = [
          { nixpkgs.config = nixpkgsConfig; }
          # Çalışan sistem hangi commit'ten: `nixos-version --configuration-revision`.
          # Kirli ağaçta self.dirtyRev (<rev>-dirty) → commit edilmemiş switch'ler izlenir.
          { system.configurationRevision = self.rev or self.dirtyRev or "unknown"; }
          ./configuration.nix
          stylix.nixosModules.stylix
          home-manager.nixosModules.home-manager
          {
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            home-manager.extraSpecialArgs = { inherit inputs; };
            home-manager.backupFileExtension = "hm-backup";
            home-manager.users.zixar = import ./home.nix;
          }
        ];
      };
      # AERO Control (GTK3) tek başına: `nix build .#aero-control`. Sistemin pkgs'i ve
      # modülün kullandığı aynı tanım → systemPackages'taki türetmeyle birebir aynı.
      packages.${system}.aero-control =
        inputs.self.nixosConfigurations.nixos.pkgs.callPackage
          "${inputs.aero-eg61h}/nix/aero-control-gtk.nix" { };

      templates.agent = {
        path = ./templates/agent;
        description = "Claude Agent SDK projesi: uv + Node devShell";
      };

      # Standalone homeConfigurations BİLEREK YOK: `nh home switch` paketleri ~/.nix-profile'a,
      # NixOS'taki HM /etc/profiles'a kurup öncekini siliyordu → her geçişte açık kabukların
      # starship yolu kırılıyordu (11 Eki). HM yalnız `nh os switch` ile.
    };
}
