# lunaris_patches_zephyr

Lunaris 3.13 (LineageOS 23.2 base) port for the **Redmi Note 17 4G** —
codename `zephyr`, Xiaomi project `p19a`, SM6225-AF (`bengal`).

Maintainer: **uzbforce**

This repository is the durable record of the port. It holds every edit made to
the Lunaris source tree, a bootstrap manifest, and the Lunaris OTA metadata. The
device tree, vendor blobs and kernel live in their own repositories and are
pulled in by the manifest.

| Repo | Holds |
|---|---|
| [android_device_xiaomi_zephyr](https://github.com/uzbforce/android_device_xiaomi_zephyr) | device tree: `BoardConfig.mk`, product makefiles, `rootdir/`, `configs/`, `sepolicy/`, `overlay/`, `tools/` |
| [android_vendor_xiaomi_zephyr](https://github.com/uzbforce/android_vendor_xiaomi_zephyr) | blobs extracted from the stock firmware |
| [xiaomi_zephyr_cusrom_patches](https://github.com/uzbforce/xiaomi_zephyr_cusrom_patches) | the original LineageOS 23.2 source patches this port came from |
| **lunaris_patches_zephyr** (this repo) | Lunaris-specific edits, the local manifest and OTA metadata |

## Layout

```
manifest/zephyr.xml              -> .repo/local_manifests/zephyr.xml
overlays/vendor/OTA/builds/      -> vendor/OTA/builds/
patches/<project>/0001-*.patch   -> applied with apply.sh
lineage-patches/                 -> reference copy of the 32 LineageOS patches
```

`patches/` mirrors the source checkout exactly: a patch at
`patches/frameworks/base/0001-*.patch` applies in `$ANDROID_BUILD_TOP/frameworks/base`.
Kernel patches are under `patches/kernel/xiaomi/zephyr/`; `apply.sh` skips them
when that checkout is absent, exactly like the Lineage patch repo does.

The files under `patches/` are **one current patch per project**, generated
against the Lunaris 3.13 revisions in the manifest — not a replay of the older
Lineage series. `lineage-patches/` keeps the original 32 files for reference
only; do not apply it. Its SELinux patch still adds the old permissive-domain
allowlist, which this port deliberately replaced with enforcing rules.

## Bootstrap a fresh Lunaris checkout

```bash
git clone https://github.com/uzbforce/lunaris_patches_zephyr.git ~/lunaris_patches_zephyr

./lunaris_patches_zephyr/bootstrap.sh /path/to/lunaris-3.13
cd /path/to/lunaris-3.13
repo sync -c -j8 --force-sync
./lunaris_patches_zephyr/apply.sh .
```

`bootstrap.sh` installs the local manifest and the OTA JSON. `repo sync` then
fetches the device tree, vendor blobs, kernel and SM6225 platform repos.
`apply.sh` applies every patch, skips what is already present, and leaves the
changes unstaged for review.

## Build

```bash
cd /path/to/lunaris-3.13
source build/envsetup.sh
lunch lunaris_zephyr-bp4a-userdebug      # or: breakfast zephyr
mka bacon
```

`lunch` is enough; `breakfast zephyr` was patched to prefer the `lunaris_`
product when the device tree provides one, and `LINEAGE_BUILD` is derived from
the `lunaris_` prefix so the version string is
`Lunaris-AOSP-zephyr-Community-3.13-GMS-<date>`.

## What the Lunaris port changes

- **Product** — `device/xiaomi/zephyr/lunaris_zephyr.mk`, registered in
  `AndroidProducts.mk`. It inherits Lunaris' `common_full_phone.mk`, sets
  `WITH_GMS := true` so GMS comes from `vendor/pixel`, and keeps the device's
  `device.mk` hardware configuration. `lineage_zephyr.mk` stays usable; its
  `vendor/gapps` inherit is now `inherit-product-if-exists`.
- **Blur** — the product sets `TARGET_LOW_END_BLUR := true` before inheriting
  `common_full_phone.mk`, so RenderEngine uses the four-tap `KawaseDarkmoon`
  filter instead of the default `KawaseDualFilterV2`. The launcher blurs the
  whole 1080x2396 screen, which forces all-client composition on this GPU; the
  low-end filter keeps blur enabled at a fraction of the per-frame cost.
- **Maintainer** — `ro.lunaris.maintainer=uzbforce` in the product, and
  `vendor/OTA/builds/zephyr.json` for `createjson.sh`.
- **Envsetup** — `vendor/lineage/build/envsetup.sh` understands `lunaris_`
  lunch targets and `breakfast` prefers the Lunaris product.
- **SELinux** — the four domains that were previously permissive
  (`displayfeature`, `hal_displayfeature_xiaomi_default`,
  `hal_touchfeature_xiaomi_default`, `mi_thermald`) are now enforcing. The
  allow rules were derived from the boot audit logs; the two vendor properties
  they write have dedicated types in `sepolicy/public/vendor_prop_types.te`
  and labels in `sepolicy/vendor/property_contexts`. No
  `permissive_domains_on_user_builds` entry was added to `system/sepolicy`.
- **Kernel / platform** — the SM6225 platform repos and the kernel patches are
  the ones validated on the LineageOS tree. They are pinned by revision in
  `manifest/zephyr.xml`.

## Notes on the Lineage patch set

- `vendor/lineage/0004-report-november-2026-platform-security-patch` is kept in
  `lineage-patches/` only. It targets `2026-10-01`; Lunaris 3.13 already
  reports `2026-11-01`, which is newer, so bumping to `2026-11-05` was not
  applied.
- `build/soong/0001-report-the-build-bootstrap-as-ninja` is kept in
  `lineage-patches/` only. Lunaris 3.13 already carries the equivalent change,
  so no current patch is needed.

## Capturing a new edit

```bash
./capture.sh frameworks/base "fix the thing the build found"
```

It diffs the project against its HEAD, includes untracked files, and writes the
next numbered patch. The working tree is left alone.

## Verification

The product configuration was validated with:

```bash
lunch lunaris_zephyr-bp4a-userdebug
get_build_var PRODUCT_NAME       # lunaris_zephyr
get_build_var TARGET_DEVICE      # zephyr
get_build_var LINEAGE_BUILD      # zephyr
get_build_var WITH_GMS           # true
get_build_var LUNARIS_VERSION    # 3.13
```

A full `mka bacon` completed successfully on 2026-11-15, producing
`Lunaris-AOSP-zephyr-Community-3.13-GMS-2026111515.zip` (2.6G) and
`lunaris_zephyr-ota.zip`. The installed artifact reports `ro.build.type=user`,
so the post-flash audit was necessarily shell-only. Both
`lunch lunaris_zephyr-bp4a-userdebug && m precompiled_sepolicy` and
`lunch lunaris_zephyr-bp4a-user && m precompiled_sepolicy` compile
successfully; the user policy has only the platform `su` and `backuptool`
permissive domains.

## Post-flash audit (2026-11-15)

The first boot audit found 183 SELinux denials in the kernel buffer; the
all-buffer has 2,452 denial records across 83 signatures (646 records / 25
signatures on the current boot), mostly boot-time init/tee/wlan noise and
shell `lshal` probes. No custom domain is permissive. The high-confidence fixes
are included here:

- labelled `/dev/tms_nfc` and `/sys/nfc/chip_name`, so vendor_init can wait for
  and chown them and sscrpcd can read the NFC chip id;
- labelled `init.qti.cam.perfopt.sh` as `vendor_qti_init_shell_exec` instead of
  `vendor_file`, fixing the camera provider's repeated `execv` EACCES;
- added the `display.qservice`, `/sys/class/backlight`, `vendor_mpctl_prop` and
  display-postproc lookups used by Xiaomi's display feature HAL;
- added the audio/camera battery reads, the USB brightness read, and the perf
  HAL's camera-process traversal;
- gave rild a dedicated `vendor_ril_status_prop` for
  `odm.ril.radio.status.*`;
- overrode the GMS shared-connectivity service config in
  `FrameworksResCommon`, stopping the boot-time SystemUI
  `Service without Chimera impl` crash.

Remaining low-impact items are device-specific rather than build blockers:
`/data/vendor/wlan_logs` is still labelled `vendor_data_file` and needs a
dedicated data type or a restorecon; the Xtra location daemon reads
`/system/etc/hosts`; GMS probes `adbd_prop`; MediaProvider looks up
`radio_service`. The shell `find` denials are from `lshal` without root.
