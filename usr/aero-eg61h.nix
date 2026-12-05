# AERO X16 kontrol uygulaması ("AERO Control"): aero-eg61h deposunun GTK3 yüzü
# (app/aero-gtk, ikili `aero-control-gtk`), kilitli kaynaktan Nix paketi olarak.
# Paket tanımı o depoda: nix/aero-control-gtk.nix (rustPlatform.buildRustPackage,
# cargoLock.lockFile, wrapGAppsHook3 + gtk3/librsvg, .desktop + hicolor simgeleri);
# modülün `gui.enable` seçeneği onu systemPackages'a koyuyor. Tek başına derlemek
# için: `nix build .#aero-control`.
#
# Tek GUI (21 Eki): eskiden burada ikinci bir "AERO Kontrol" girişi vardı; COSMIC
# yüzünü (app/aero-control, libcosmic) ~/aero-eg61h/app/run.sh üzerinden store
# dışındaki cargo ikilisi + elle kurulmuş gui-env LD_LIBRARY_PATH'iyle başlatıyordu.
# Kaldırıldı, çünkü: iki yüz aynı panelleri taşıyor (ön ayarlar, durum, fan/termal,
# fan eğrisi, güç, grafik/MUX, pil, klavye ışığı; GTK'da "Hakkında" başlık
# menüsünde), MUX paneli 730071b'de ikisine de girdi; GTK yüzü yalnız crates.io
# bağımlılığıyla saf paketleniyor, COSMIC yüzü ise libcosmic git bağımlılığı +
# winit'in çalışma anında dlopen ettiği wayland/vulkan yüzünden paketlenmemişti.
# Güncelleme akışı: ~/aero-eg61h'de commit + `git push` → `nix flake update aero-eg61h`.
_:

{
  hardware.aero-eg61h.gui.enable = true;
}
