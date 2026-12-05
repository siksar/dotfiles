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

    # plasma-manager: ablanın macOS temalı Plasma masaüstü, HM'den bildirimsel (home/abla/).
    plasma-manager = {
      url = "github:nix-community/plasma-manager";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };

    # Proton-CachyOS. follows EKLEME: cache hash'leri kendi nixpkgs pin'ine bağlı.
    chaotic.url = "github:chaotic-cx/nyx/nyxpkgs-unstable";
    # CachyOS çekirdek kalıbı (xddxdd): yalnız mkCachyKernel.nix kullanılır, bizim pkgs'imizle
    # (system/kernel/linux.nix). Paketleri/attic önbelleği kullanılmıyor. follows EKLEME.
    cachyos-kernel.url = "github:xddxdd/nix-cachyos-kernel";
    # Yalnız çekirdek (vanilla / zen) için güncel nixos-unstable (system/kernel/linux.nix).
    # Ana nixpkgs'i toptan güncellemeden güncel 7.3.x çekirdeklerini cache.nixos.org'dan alır.
    nixpkgs-kernel.url = "github:nixos/nixpkgs/nixos-unstable";

    # Hermes Agent (Nous Research), HM modülü: home/apps/hermes.nix. Nix desteği "Tier 2",
    # main kırılabiliyor → rev URL'de sabit, `nix flake update` ilerletmez; bilerek yükselt.
    # c15ebb14: 2 Kas 2026'da bu makinede derlenip çalıştığı doğrulandı.
    # follows EKLEME: kendi flake.lock'u önbellek isabetini tutar.
    hermes-agent.url = "github:NousResearch/hermes-agent/c15ebb143574ce8f6136b2519ca57cd684aeb3c5";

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
            # Abla: ayrı hesap, yalnız macOS temalı Plasma (system/desktop/plasma.nix).
            home-manager.users.abla = import ./home/abla;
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
