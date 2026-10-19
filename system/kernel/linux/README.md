# Çekirdek yamaları (linux.nix)

Uygulama sırası `linux.nix` → `patches`: kernel.org `linux-7.3.tar.xz` üstüne 0001 → 0002 → 0003.

| Dosya | Köken |
|---|---|
| `0001-cachyos-base-7.3.patch` | CachyOS 7.3 taban seti, final 7.3'e taşınmış (aşağıda). ADIOS, POC seçici, AMD bus-master, TSC directsync, amdgpu/DRM HDR-VRR-HDMI, AMD IOMMU PerfOpt, zram/LRU ayarları, v4l2loopback, vhba, -O3 |
| `0002-bore-cachy-7.3.patch` | `CachyOS/kernel-patches` `7.3/sched/0001-bore-cachy.patch` (BORE), değiştirilmeden |
| `0003-x86-add-MZEN5.patch` | Bizim: CachyOS'un Kconfig.cpu seçimine `MZEN5` (`-march=znver5`, `-Ctarget-cpu=znver5`) |
| `nvidia-open-7.3-dmem-cgroup.patch` | Bizim: nvidia-open 615.71.09 → 7.3 `dmem_cgroup_register_region(const struct dmem_cgroup_init *, fmt, ...)`; `gpu.nix` uygular |
| `kernel.afdo` (varsa) | `scripts/kernel-afdo.sh profile` çıktısı; varken çekirdek AutoFDO profiliyle derlenir |

## 0001 nasıl üretildi (19 Eki 2026)

CachyOS 7.3 final yayımlamadı; en yeni `cachyos-7.3-rc6-1` (= `CachyOS/linux` dalı `7.3/base`).

1. `cachyos-7.3-rc6-1.tar.gz` (GitHub release) git ağacına alındı, torvalds `v7.3-rc6` ile kıyaslandı.
2. `git merge-tree --merge-base=v7.3-rc6 v7.3 <cachy-rc6>` ile v7.3'e 3 yollu birleştirildi.
   Tek çakışma `arch/x86/kernel/cpu/amd.c`: CachyOS'un RDSEED32 değişikliği atıldı, upstream
   alındı (bu CPU'nun mikrokodu 0x0b600037 eşiğini zaten karşılıyor → yamanın etkisi yoktu).
3. `7.3/xswapv5` (sanal swap katmanı, 12 commit, rc4 üstü) ters uygulanarak ÇIKARILDI:
   swapfile/memcg muhasebesini kapalıyken bile yeniden yazıyor; zram'a yaslanan bu makinede
   (swappiness 180) veri bozulması riski kazancından büyük. CachyOS'un swap ayarları
   (`page_cluster=0`, swappiness 100, `lru_gen_min_ttl`) korundu.
4. `tag-release.sh` ve `scripts/package/PKGBUILD` (Arch paketleme) dışarıda bırakıldı.

Yeniden üretmek (CachyOS 7.3 final ya da 7.3.x çıkınca bu adımlar yerine doğrudan onların
tarball'ı `src` olur ve 0001 silinir):

```sh
git init linux && cd linux
git remote add torvalds https://github.com/torvalds/linux.git
git fetch --depth=1 torvalds tag v7.3 tag v7.3-rc6
curl -LO https://github.com/CachyOS/linux/releases/download/cachyos-7.3-rc6-1/cachyos-7.3-rc6-1.tar.gz
tar xzf cachyos-7.3-rc6-1.tar.gz
T=$(GIT_INDEX_FILE=../idx git --work-tree=cachyos-7.3-rc6-1 add -Af . && GIT_INDEX_FILE=../idx git write-tree)
C=$(git commit-tree "$T" -p 'v7.3-rc6^{commit}' -m cachy)
git merge-tree --write-tree --merge-base='v7.3-rc6^{commit}' 'v7.3^{commit}' "$C"
# çakışmayı çöz, xswapv5'i ters uygula:
#   https://api.github.com/repos/CachyOS/linux/compare/93f51579e7df...da16f8254065 (diff)
git diff v7.3 <çözülmüş-ağaç> -- . ':!tag-release.sh' ':!scripts/package/PKGBUILD' > 0001-cachyos-base-7.3.patch
```

## Bump kontrol listesi

- 7.3.x: `linux.nix` `version` + `src` hash; 0001/0002 genelde temiz uygulanır (`nix build …kernel`).
- nvidia ≥ 615.78: kendi conftest'i 7.3 imzasını yokluyor → `nvidia-open-7.3-dmem-cgroup.patch` sil.
- nixpkgs lld_21 düzeldiğinde (NixOS/nixpkgs#571232) `pkgsKernel` extend'i kaldırılabilir.
- Büyük sürüm (7.4): `kernel.afdo`'yu sil, profilsiz derle, `scripts/kernel-afdo.sh` ile yeniden topla.
