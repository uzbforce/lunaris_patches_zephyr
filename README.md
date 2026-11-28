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

The files under `patches/` are generated against the Lunaris 3.13 revisions in
the manifest — not a replay of the older Lineage series. A project can carry
more than one patch when a later change builds on the first (the device tree
and `frameworks/base` carry `0001` plus a 24.0 backport in `0002`, and the
2026-11-28 audit appended `0003`–`0005`). `lineage-patches/` keeps the original
32 files for reference only; do not apply it. Its SELinux patch still adds the old permissive-domain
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
fetches the device tree, vendor blobs and SM6225 platform repos; the kernel is
not synced, the build uses the prebuilt tree in `device/xiaomi/zephyr-kernel`.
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
- **Blur** — the product sets `TARGET_LOW_END_BLUR := true` and
  `SURFACE_FLINGER_BOOST := true` before inheriting `common_full_phone.mk`.
  The first selects RenderEngine's four-tap `KawaseDarkmoon` filter instead of
  the default `KawaseDualFilterV2`, the second exports
  `ro.surface_flinger.uclamp.min=135` so SurfaceFlinger's threads keep a
  scheduler floor. The blur passes themselves measure ~0.2 ms per frame; what
  actually costs is that a full-screen background blur forces whole-display GPU
  composition (see the 2026-11-27 record below). RenderEngine also generates
  each blur radius over the union of the region bounds instead of the whole
  layer, so the small hotseat, search-bar, dialog and volume regions no longer
  blur the entire screen.
- **Maintainer** — `ro.lunaris.maintainer=uzbforce` in the product, and
  `vendor/OTA/builds/zephyr.json` for `createjson.sh`.
- **Envsetup** — `vendor/lineage/build/envsetup.sh` understands `lunaris_`
  lunch targets and `breakfast` prefers the Lunaris product.
- **Kernel headers** — `vendor/lineage/build/soong` only runs `headers_install`
  when the kernel source tree exists, and `TARGET_BOARD_KERNEL_HEADERS` is
  exported through `lineageVarsPlugin`, so the uapi headers are copied out of
  `device/xiaomi/zephyr-kernel/kernel-headers` instead of a kernel checkout.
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

## LineageOS 24.0 fixes backported

The device tree's `lineage-24.0` branch carries fixes that apply to the 23.2
tree unchanged. They are carried by
`patches/device/xiaomi/zephyr/0002-*`, `patches/frameworks/base/0002-*`,
`patches/vendor/xiaomi/zephyr/0001-*`, `patches/packages/modules/Wifi/0001-*`,
and the updated `patches/hardware/lineage/interfaces/0001-*` and
`patches/vendor/qcom/opensource/power/0001-*`.

| Fix | Where | What was wrong |
|---|---|---|
| Screen-off UDFPS | `sensors/udfps`, `device.mk`, `overlay/FrameworksResCommon`, vendor `hals.conf`, `hardware/lineage/interfaces` 0001, `frameworks/base` 0002 | The vendor SSC AOD sensor is a special-trigger sensor, which `requestTriggerSensor()` rejects. A device sub-HAL (`sensors.xiaomi.zephyr.udfps`) exposes a normal one-shot wakeup sensor, arms touch FOD mode 10 and watches `fod_press_status`; `hals.conf` loads it. The fingerprint wrapper now attaches the stock `libmifpext.so` FOD engine, waits for the panel's `disp_param` node, and drops the touch controller's spurious early release that made Goodix abort with `GF_ERROR_TOO_FAST`. `UdfpsController` ignores vendor acquired lifecycle events and the synthetic AOD touch-up, and raises the AOD fallback to 2.5 s. |
| Double-tap to wake | `BoardConfig.mk`, `power/power-mode.cpp`, `configs/idc/fts_ts.idc`, `overlay/FrameworksResCommon` | `TARGET_POWERHAL_MODE_EXT` is not read by `vendor/qcom/opensource/power`; the extension is only linked through `soong_config_set(qtipower,mode_ext_lib,...)`. The panel is a Focaltech FT3683G with no `in_wakeup_gesture_mode` node, so `TARGET_TAP_TO_WAKE` cannot work. The extension arms touch mode 14 through `/dev/xiaomi-touch`, sends `EV_SYN/SYN_CONFIG`, and the power HAL now runs in the `input` group. |
| Recovery touchscreen | `device.mk`, `recovery/root/system/etc/init/init.qcom.recovery.rc` | Recovery does not mount `vendor_dlkm`, so `ft3683g_spi` and its dependencies are copied from the prebuilt kernel tree into the recovery ramdisk and insmod'ed after their dependencies. |
| Denial cleanups | `sepolicy/vendor/*` | Labels and rules for `/data/vendor/wlan_logs` (`cnss_diag` was denied every second), vendor fingerprint properties, fingerprint `sys_nice`, sensors UDFPS ioctls, the camera/perf/audio/USB battery reads, the battery-anti-aging kmsg and supply traversal, and the QTI init shell's charger setattrs and camera VM knobs. The Lunaris tree already carried the NFC, display-feature, thermal and camera fixes from the earlier audit. |
| Face Unlock | `frameworks/base` 0002 | `SenseProvider.isHardwareDetected()` returned false until the on-demand `co.aospa.sense` service bound, so Settings hid the face entry on first open even though `FaceUnlock.apk`, `ro.face.sense_service=true` and the feature XML were installed. It now returns true when the service is enabled. |
| `system_dlkm` AVB | `rootdir/etc/fstab.qcom`, `fstab.emmc` | `system_dlkm` is chained from `vbmeta_system`, not the top-level `vbmeta`; the fstab now says `avb=vbmeta_system`. |
| Early HAL start | `rootdir/etc/init/hw/init.target.rc` | `wait_for_keymaster` is not built and `keymaster-4-0` is not a service on this vendor (keymint is), so both lines only produced init errors. Replaced with `class_start early_hal`. |
| Dalvik heap | `device.mk` | The tree inherited the 6 GB heap table on a 3.7 GiB device (256m growth limit, 32m max free). Uses the 4 GB table (192m/16m). |
| Biometric dialog corners | `overlay/SystemUIResCommon/res/values/dimens.xml` | Match the panel's 54.86dp corner radius. |
| Wi-Fi reconnects | `packages/modules/Wifi` `0001` | The ROM sets `WifiConfiguration.macRandomizationSetting` to `RANDOMIZATION_ALWAYS` (GrapheneOS hardening), so `updateRandomizedMacIfNeeded()` hands out a new MAC for **every** connection attempt. Managed/campus APs then see each retry as an unknown station: association rejects accumulate until `NETWORK_SELECTION_DISABLED_ASSOCIATION_REJECTION` disables auto-join, and a marginal link never gets a stable session. The default is now `RANDOMIZATION_PERSISTENT` (still a per-network random MAC; the factory MAC is never exposed), legacy `RANDOMIZATION_ALWAYS` values behave like `RANDOMIZATION_AUTO`, and saved networks are migrated on load. |

## 2026-11-28 audit fixes

The post-flash audit added seven patch files that are not part of the earlier
24.0 backport:

| Patch | What it fixes |
|---|---|
| `device/xiaomi/zephyr/0004` | Boot SELinux denials: labels the sensor `chip_name` and the six extcon `cable.N/name` nodes, lets `vendor_init` publish the Fluence and A2DP-offload properties, gives rild its QCRIL NV-option service, and turns harmless probes into `dontaudit` rules. |
| `system/sepolicy/0002` | System-private rules the device policy cannot reach: `system_suspend` reads the charger `wakeupN` counters, `gpuservice` resolves the graphics mapper HAL, and GMS stops probing `adbd_prop`. |
| `frameworks/base/0003` | Biometric prompt corners no longer apply the density twice and the duplicated default help text is gone; the lock-screen wallpaper button resolves its intent and returns instead of throwing when no picker handles `SET_WALLPAPER`. |
| `packages/apps/Launcher3/0001` | The taskbar and drag layer tolerate a missing controller list, an already-attached root view and a stale window token instead of crashing the launcher process. |
| `frameworks/base/0004` | Waits for the on-demand Sense service while it is still binding instead of reporting a zero challenge or `ERROR_HW_UNAVAILABLE`. The first face enrollment and the first face unlock after a boot no longer fail with "timeout" or "hardware not available". |
| `build/soong/0001` | The optional `CUSTOM_NINJA_BIN` override used by this build host. Without the variable the stock prebuilt ninja is used, so a normal checkout is unaffected. |
| `device/xiaomi/zephyr/0005` | Follow-up to the 2026-11-28 boot audit: lets the battery anti-aging daemon create `/data/vendor/batteryantiaging` and sets its netlink options, grants the health HAL write access for charging control, labels the ATFwd service, and silences the remaining probe denials. |

## Notes on the Lineage patch set

- `vendor/lineage/0004-report-november-2026-platform-security-patch` is kept in
  `lineage-patches/` only. It targets `2026-10-01`; Lunaris 3.13 already
  reports `2026-11-01`, which is newer, so bumping to `2026-11-05` was not
  applied.
- `build/soong/0001-report-the-build-bootstrap-as-ninja` is kept in
  `lineage-patches/` only. Lunaris 3.13 already carries the equivalent change,
  so no current patch is needed. `patches/build/soong/0001` is a different
  change: the optional `CUSTOM_NINJA_BIN` override.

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

The 24.0 backport was built again on 2026-11-26. `mka bacon` finished with
`BUILD_EXIT=0` in 17m03s and produced
`Lunaris-AOSP-zephyr-Community-3.13-GMS-2026112620.zip` (2,637,778,528 bytes,
SHA-256 `a7d6845e617288c5cf436fc4e6d5b29897b5b1f1662ec7327d824b13bb1c24bd`).
Image checks confirmed `FaceUnlock.apk` plus its overlay and
`ro.face.sense_service=true`, the UDFPS sub-HAL and its `hals.conf` entry, the
DT2W power HAL (`group input`, FTS mode 14, `/dev/xiaomi-touch`), the recovery
ramdisk's three touch modules and `init.qcom.recovery.rc`, the
`avb=vbmeta_system` first-stage fstab, and the new allows in
`vendor_sepolicy.cil`; the boot kernel still hashes to the prebuilt kernel
(`7ca3f0c9b3130813fa4d24c9017936acf25dca2c54f7eb7fa716894470aeaa51`). The
package has not been flashed yet, so screen-off UDFPS, DT2W, recovery touch
and the Settings face entry still need a hardware check.

The Wi-Fi MAC randomization fix was built on 2026-11-27. `mka bacon` finished
with `BUILD_EXIT=0` in 07m50s and produced
`Lunaris-AOSP-zephyr-Community-3.13-GMS-2026112706.zip` (2,637,776,908 bytes,
SHA-256 `aa781ea160ebfe9a1c582688e887cb93116c38934caa6483aea537c733e89d5f`).
The compiled `WifiConfiguration` in the rebuilt `com.android.wifi` APEX now
initialises `macRandomizationSetting` with `iconst_1` (`RANDOMIZATION_PERSISTENT`)
instead of `100`. Runtime check after flashing: `dumpsys wifi` should report
`macRandomizationSetting: 1` for the stored network, and the `SetMacAddress
succeeded on wlan0` log line should print the same MAC on every reconnect
attempt.

Why: on the `Haad Community` campus mesh the device only sees BSSIDs at
−75…−84 dBm (neighbouring APs are at −56…−59) and the AP rejects or drops the
link at 802.11 level (`auth_no_resp_received`, `assoc_no_ack_received`,
status 37, then a reason-34 disassociation with `locallyGenerated: false`).
That part is signal, not policy, and none of the 24.0 fixes touch it. The
per-attempt MAC did make it worse: every retry was a new station, five
association rejects set `NETWORK_SELECTION_DISABLED_ASSOCIATION_REJECTION`,
and auto-join stopped. Persistent randomization keeps a per-network random MAC
so the AP can keep session state across reconnects. The `hardware/qcom-caf/wlan`
multi-STA patch is unrelated and still required; the shipped `libwifi-hal.so`
contains it (`no concurrent STA support` string, hash differs from the Xiaomi
blob).

## Blur performance (2026-11-27)

The first attempt (2026-11-27 package, built in 24m01s as
`Lunaris-AOSP-zephyr-Community-3.13-GMS-2026112707.zip`) disabled the launcher's
HWUI `RenderEffect` re-blur with `ro.lunaris.launcher.disable_render_effect_blur`
and was flashed. Five app-drawer open/close cycles went from 448 launcher
frames / 70% janky / 48 ms median to 431 frames / 39% janky / 24 ms median, with
11 ms of GPU time per frame. It also removed the blur from the home-screen
content behind the drawer, which is user-visible, so the property is gone again
and the launcher's default `RenderEffect` blur is restored.

An `atrace` capture of the same animation explains why even 24 ms is nowhere
near 8.3 ms. The RenderEngine blur slices (`BackgroundBlur`, `BlurRegion`) cost
0.18 ms p50 each: the kernel is not the problem. The problem is
`compositionengine::Output::updateCompositionState`, which sets
`forceClientComposition = mLayerRequestingBackgroundBlur != nullptr`
(`CompositionEngine/src/Output.cpp`). Any layer with a full-screen
`setBackgroundBlurRadius` — the launcher's 45 px depth blur, and equally the
notification shade's — therefore moves the entire display onto the GPU.

| same animation | `composeSurfaces` p50 | `present` p50 | gfxinfo median |
|---|---|---|---|
| blur on | 4.76 ms | 10.11 ms | 24 ms |
| `disable_window_blurs=1` | 2.09 ms | 6.52 ms | 12 ms |

So the cost is structural: a full-screen background blur buys a whole-display
client composite, and on this 1080x2396/120 Hz Adreno 610 that composite alone
is about a frame. The build in this tree restores the default launcher blur and
adds `SURFACE_FLINGER_BOOST := true` (the scheduler floor). If the depth blur is
ever expected to hold 120 fps, the next lever is not a cheaper blur but
avoiding the background-blur path for the launcher altogether.

The follow-up package built from this tree the same day is
`Lunaris-AOSP-zephyr-Community-3.13-GMS-2026112710.zip` (2,622,700,570 bytes,
SHA-256 `2fcf09012809b97b0e93a0b23e8bfb332537818c182f7269f5a06e7f9555e7e3`).
It restores the launcher's `RenderEffect` blur (the .dex no longer contains the
opt-out property), carries `ro.surface_flinger.uclamp.min=135` in
`product/etc/build.prop`, and keeps the region-bounds RenderEngine patch.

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
the Xtra location daemon reads `/system/etc/hosts`; GMS probes `adbd_prop`;
MediaProvider looks up `radio_service`. The shell `find` denials are from
`lshal` without root. `/data/vendor/wlan_logs` is labelled and restored by the
24.0 backport above, so the per-second `cnss_diag` denials should stop once
the 2026-11-26 package boots.
