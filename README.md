# postmarketOS patches for the OnePlus 6T

Patches and package recipes for running postmarketOS on the OnePlus 6T
(`oneplus-fajita`). The folders follow the
[pmaports](https://gitlab.postmarketos.org/postmarketOS/pmaports) layout, so a
recipe can be copied over its counterpart in a pmaports checkout.

This is personal, device-specific work, tested on one phone. It is not an
official postmarketOS project and has not been reviewed upstream.

## Contents

| Recipe | Version | What it changes |
|---|---|---|
| `device/community/linux-postmarketos-qcom-sdm845` | 7.1_rc1-r15 | Kernel fixes for the cameras and phase detection data capture |
| `temp/libcamera` | 99990.7.2-r17 | Autofocus and image quality in the software ISP, and tuning files |

## Cameras

Autofocus and exposure were tuned for the Snapshot camera app (1920x1080).

| Camera | Sensor | Autofocus |
|---|---|---|
| Rear main | IMX519 | Phase detection, with contrast detection as the fallback |
| Rear second | IMX376K | Contrast detection |
| Front | IMX371 | None, no focus lens |

Kernel:

- Drive the SA3103 focus actuators this phone uses, with a retry for a probe
  failure seen on about one boot in three
- Fix the IMX519 C-PHY pixel rate
- Raise the IMX371 and IMX376 analogue gain limit to about 16x
- Vote for camera memory bandwidth on SDM845, which fixes stalls in high rate
  modes
- Capture the IMX519's on-chip phase detection data next to the image, in full
  resolution, 4K and the binned modes

libcamera:

- Contrast and phase detection autofocus in the simple pipeline's software ISP
- Faster exposure control, tunable exposure target and frame length control
- Auto white balance that ignores saturated samples
- Grid based local tone mapping
- Fixes to the GPU debayer's statistics and RAW10 handling
- Correct the IMX376's phase detection pixels, which it sends uncorrected and
  which otherwise show as a grid of blue dots
- List the cameras in a fixed order (front, rear main, rear second) instead of
  the order the sensors happened to probe in
- Sensor helpers and tuning files for all three sensors

Measured on the rear main camera with `cam` at 1920x1080: phase detection
focuses in about 0.6 s from the start of a session, in one lens move on a target
about 25 cm away.

### Known limitations

- Phase detection is only implemented for the IMX519.
- In dim light the IMX519's phase detection confidence drops below the
  threshold and autofocus falls back to the slower contrast search.
- The phase offsets were measured at about 25 cm on a single target and, for one
  mode, at 1-2 m. The 1920x1080 sensor mode's value is the least certain.
- In near darkness contrast autofocus can settle on a noise peak, so the lens
  may rest far from true focus until there is more light.
- With a subject closer than the lens can focus, autofocus keeps retrying without
  moving the lens.
- This unit uses the SA3103 actuator. Vendor files show the phone also shipped
  with an LC898217XC, which is untested with these calibration values.
- The `sa,sa3103` compatible string has no registered vendor prefix.
- The colour matrices come from another sensor (IMX363), not a calibration. The
  front camera uses them at reduced strength, chosen by eye in one light.

## Building

With [pmbootstrap](https://docs.postmarketos.org/pmbootstrap/), copy a recipe
over the same folder in your pmaports checkout, then build it:

```sh
pmbootstrap build linux-postmarketos-qcom-sdm845
pmbootstrap build libcamera
```

Installing the kernel flashes the boot partition, so make sure you can recover
the phone with fastboot first. The packages' version numbers are bumped locally,
so a newer upstream package will replace them.

## Licences

Each package keeps its project's licence: the Linux kernel is GPL-2.0-only and
libcamera is LGPL-2.1-or-later and GPL-2.0-or-later, and libcamera's tuning files
are CC0-1.0. The recipes come from pmaports.
