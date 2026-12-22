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
| `device/community/linux-postmarketos-qcom-sdm845` | 7.1_rc1-r84 | Bluetooth headsets in calls, kernel fixes for the cameras, optical image stabilisation, phase detection data capture, a storage hang, clocks left on in suspend, a display that never fully turned off, speakerphone during calls, cameras missing after some boots, calls and SMS waking the phone, votes that kept the SoC out of its sleep states, a battery that reported full while discharging, car kits that connected without sound, Wi-Fi that stayed dead after a firmware crash during suspend, a volume control for the loudspeaker amplifier (call volume on the speaker), and sensors that were lost after some suspends |
| `device/community/alsa-ucm-conf-sdm845` | 3-r5 | The loudspeaker and Bluetooth headsets as call outputs |
| `temp/libcamera` | 99990.7.2-r22 | Autofocus and image quality in the software ISP, tuning files, and focus motors that are only powered while a camera streams |
| `temp/snapshot` | 51.0-r103 | Snapshot camera app that uses the full field of view, follows rotation, records smoothly, takes pictures with the volume keys and opens captures in the image viewer |
| `temp/calls` | 51.1-r101 | Pick earpiece, speaker or Bluetooth headset in the call screen |
| `temp/gnome-settings-daemon` | 51.1-r101 | The screen stays off when the phone wakes without the user, and turns on for alarms and calls after a refused suspend |
| `temp/gnome-clocks` | 51.0-r102 | Alarms wake the phone from suspend and turn the screen on |
| `temp/usb-moded-notify` | 0.4.2-r102 | The USB mode notification only shows up when something is plugged in |
| `temp/phoc` | 0.59.0-r102 | Screen rotation turns the old picture into the new orientation instead of blanking the screen, and a slower flick closes the quick settings |
| `temp/bluez` | 5.88-r104 | Car kits that reconnect get music as well as calls, and their display and buttons control the player that is playing |
| `extra-repos/systemd/networkmanager` | 99991.58.0-r5 | Mobile data no longer disconnects the modem's other connections, such as the VoLTE connection, at every suspend |
| `extra-repos/systemd/phosh` | 0.59.0-r108 | Switch apps by swiping along the home bar with a sliding animation, a shorter drag up to leave an app, smooth auto brightness, screen rotation that no longer gets stuck, the volume keys as camera shutter, picking earpiece, speaker or Bluetooth headset in the call screen, a screen that stays off when the phone wakes without the user, a screen that turns on for incoming calls, a shorter swipe to close the quick settings or an app in the overview, the app grid staying open when a window opens and closes right away (Waydroid at session start), and no 5 second wait before each suspend after a wake with the screen off |

## Cameras

Autofocus and exposure were tuned for the Snapshot camera app. With the
patched Snapshot, the rear main camera takes pictures at 2320x1748 (4 MP), the
IMX519's 2x2 binned mode, which covers the sensor's full field of view at
30 fps. Stock Snapshot uses 1920x1080, a crop of that mode.

| Camera | Sensor | Autofocus |
|---|---|---|
| Rear main | IMX519 | Phase detection, with contrast detection as the fallback |
| Rear second | IMX376K | Contrast detection |
| Front | IMX371 | None, no focus lens |

Kernel:

- Drive the SA3103 focus actuators this phone uses, with a retry for a probe
  failure seen on about one boot in three
- Fix the IMX519 C-PHY pixel rate
- Retry the IMX519 chip id read: when it timed out at boot, the probe failed
  and, as the camera subsystem waits for all sensors, no camera appeared
- Raise the IMX371 and IMX376 analogue gain limit to about 16x
- Vote for camera memory bandwidth on SDM845, which fixes stalls in high rate
  modes
- Capture the IMX519's on-chip phase detection data next to the image, in full
  resolution, 4K and the binned modes
- Optical image stabilisation for the rear main camera (see below)

libcamera:

- Contrast and phase detection autofocus in the simple pipeline's software ISP
- Auto exposure that computes the needed exposure from the full histogram and
  fades to it over a few frames instead of jumping, a tunable exposure target
  and frame length control
- Auto white balance that ignores saturated samples
- Grid based local tone mapping
- Fixes to the GPU debayer's statistics and RAW10 handling
- Correct the IMX376's phase detection pixels, which it sends uncorrected and
  which otherwise show as a grid of blue dots
- List the cameras in a fixed order (front, rear main, rear second) instead of
  the order the sensors happened to probe in
- Sensor helpers and tuning files for all three sensors
- Centre the crop when the GPU debayer scales to a different aspect ratio
- List the largest output size of each sensor mode, such as 2320x1748, so
  applications can choose it
- Power the focus motors only while a camera streams (see Standby power)

Snapshot:

- Prefer the largest 4:3 mode up to 1748 lines over 1080p
- Keep the viewfinder upright when the screen rotates, and save pictures and
  recordings with the orientation the phone was held in, from the
  accelerometer
- The gallery button opens the newest picture or recording in the default
  image viewer (Loupe, with pinch zoom) instead of Snapshot's own gallery

Measured on the rear main camera with `cam` at 1920x1080: phase detection
focuses in about 0.6 s from the start of a session, in one lens move on a target
about 25 cm away.

### Optical image stabilisation

The rear main camera has a ROHM BU24218GWL stabilisation controller at 0x3e
on the camera's CCI bus, which mainline left unpowered. The `bu24218` driver
starts it whenever the IMX519 is powered: it downloads the controller's
program and coefficients, writes the module's calibration from the module
EEPROM (0x50, offset 0x0112) and switches stabilisation on. The program,
coefficients and start sequence come from the OnePlus 6T kernel
([OnePlusOSS/android_kernel_oneplus_sdm845](https://github.com/OnePlusOSS/android_kernel_oneplus_sdm845),
`ROHM_BU24218GWL_OIS.h`), as there is no datasheet.

In a handheld test in dim light, 5 photos with stabilisation had an average
sharpness (variance of the Laplacian) of 62, against 42 for 5 photos without,
about 1.5 times sharper, with no overlap between the two sets.

Module parameters, applied at the next camera start:

- `enable`: `N` leaves the controller off
- `calibration`: `0` module EEPROM (default), `1` the OnePlus default values,
  `2` none

```sh
echo N | sudo tee /sys/module/bu24218/parameters/enable
```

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
- The patched Snapshot records video at 1280x964, in 4:3, not 16:9 1080p.
  Video is encoded in software (openh264), which reaches only about 15 fps at
  the full 2320x1748, so recordings are scaled down (nearest neighbour, which
  can show some aliasing). The phone's hardware encoder (Venus) failed in
  tests and is not used.
- The screen rotation is inferred from the accelerometer, the window shape and
  the rotation lock, because phosh does not report it. Turning the phone
  upside down with rotation unlocked is untested, and so are recordings in
  landscape.
- The full 4656x3496 resolution works with GStreamer's `libcamerasrc` at
  10 fps, but Snapshot does not use it.
- Stabilisation was tested in one session, 5 photos each way. The meaning of
  most controller registers is unknown. Reads from the controller return the
  next register's value, as with the vendor driver. Once, the controller took
  longer than 0.5 s to report ready after the servo was switched on; it
  started normally anyway.
- The colour matrices come from another sensor (IMX363), not a calibration. The
  front camera uses them at reduced strength, chosen by eye in one light. The
  main camera uses them at half strength: at full strength, small white balance
  errors became strong casts, such as a white cable that looked yellow.

## Storage

The kernel takes the UFS `clk_scaling_lock` before it quiesces the request
queues. Without this, UFS clock scaling can deadlock with a device management
command under heavy storage load (for example a large `apk` install), and every
process that touches storage hangs until a reboot.

Tested with clock scaling enabled: 10 minutes of heavy writes (about 52 GB),
and 10 minutes of write bursts that made the clock switch speed 66 times while
device management queries ran, with no hang. If a hang still occurs, clock
scaling can be turned off as a workaround with a tmpfiles rule. One hang
that looked like this happened again on 2026-12-07 (writes stopped while the
phone still answered pings); its cause was not confirmed:

```
w /sys/bus/platform/devices/1d84000.ufshc/clkscale_enable - - - - 0
```

## Standby power

libcamera opened each camera's lens device when it listed the cameras and
kept it open. The lens driver powers the focus motor while its device is open,
and WirePlumber keeps libcamera loaded, both for the login screen and in the
user session. So both rear focus motors were powered all the time, awake and
in suspend. libcamera now closes the lens device after listing the cameras
and opens it only while the camera streams.

The kernel also left clocks on that keep the SoC's main oscillator running:

- The UFS driver enabled the lane clocks twice on every resume but disabled
  them once, so the storage clocks never turned off again.
- The camera bus (CCI) driver enabled its clocks on every resume from system
  sleep, even when it had been runtime suspended, so each suspend added one.
- The focus motor driver now also powers the motor off in suspend, in case an
  application holds the lens open.

With these fixes the clock enable counts no longer grow across suspend cycles.

The display never fully turned off either. The DSI driver took one runtime PM
reference more than it released each time the screen turned off, so the
display subsystem stayed powered with the screen off and kept a DDR bandwidth
request that also applied in sleep. Releasing that reference lets the display
subsystem suspend, which in turn exposed a reset: with nothing voting for the
multimedia NoC (BCM MM1) in the sleep set, RPMh switched it off when the CPU
cluster powered down, and the phone reset within seconds of the screen
turning off. The interconnect driver now keeps a minimal MM1 vote in the sleep
set, ported from
[JumpLink/linux-fajita](https://github.com/JumpLink/linux-fajita/issues/1).
Tested with 5 of 5 screen offs and several suspends without a reset; before,
4 of 5 screen offs reset the phone.

Measured with the battery gauge, Bluetooth and Wi-Fi on, screen off, at the
login screen:

| | Awake | Suspended |
|---|---|---|
| Focus motors always powered (libcamera r20, kernel r18) | 228 mA | 198 mA |
| Focus motors only powered while streaming, clock fixes (libcamera r21, kernel r19) | 54-60 mA | 29-64 mA |
| Display fully off with the screen (libcamera r21, kernel r22) | 36 mA | 23-34 mA |

The r19 values come from 10 minute runs and the r22 values from 5 minute runs;
the gauge reports whole mAh, so they are accurate to about 6 and 12 mA, and
its charge estimate moves in steps, which explains most of the spread. In
suspend the DDR sleep vote is now 0, but the SoC still never reaches its
deepest sleep states (the `aosd` and `cxsd` counters in
`/sys/kernel/debug/qcom_stats` stay at 0), so suspend saves little over
staying awake.

### Deep sleep

To reach these states, every processor in the SoC has to sleep, and nothing
may hold the main oscillator (XO) or the CX voltage rail in suspend. Kernel
r26 to r29 remove four votes that held them:

- The audio DSP never slept again after the first sound. The machine driver
  switched the speaker interface's (quaternary MI2S) bit clock on for each
  stream but never off. It now switches it off when the stream stops.
- The audio codec (WCD9340) skipped releasing its reference to its external
  clock when an audio path stopped while its SoundWire clock was on, so the
  clock (`ln_bb_clk2`, fed by the XO) stayed on after the first use.
- The Bluetooth UART is always open, and the serial driver could not power an
  open port down in system suspend: it does that through runtime PM, which
  the PM core blocks during system suspend. Its clock kept the XO on whenever
  Bluetooth was on. The driver now powers the port down itself.
- The UFS storage controller kept its operating point in system suspend,
  which held CX at LOW_SVS; only runtime suspend dropped it. It now drops it
  in system suspend too, and CX goes down to retention.

With these, all four DSPs sleep through suspend, and RPMh traces show the XO,
DDR and interconnect sleep votes at 0. The `aosd` and `cxsd` counters still
stay at 0, also with Bluetooth, Wi-Fi and the SIM out, so something else
still blocks the deepest states.

The clock controllers `gcc` and `gpucc` also wait for the GPU's management
unit (GMU), which has no driver of its own, so their `sync_state()` never
runs, and the kernel keeps every power domain that was on at boot powered.
Seven of them hang off CX and kept it at retention in suspend.
`extras/sync-state/clock-sync-state.service` forces `sync_state()` once the
system is up; with it, CX and MX drop to 0 in suspend. Upstream has a fix in
review ("drm/msm: Attach a driver to the GMU").

```sh
sudo install -m 0644 extras/sync-state/clock-sync-state.service /etc/systemd/system/
sudo systemctl enable --now clock-sync-state.service
```

Measured over one hour with all of this, Bluetooth and Wi-Fi on, no SIM:
28 mA suspended. In that hour the audio DSP stayed awake for an unknown
reason, which it did not in shorter tests.

After the earpiece or a microphone was used, for example in a call, the audio
DSP used to stay awake until the next reboot: the SLIMbus controller driver
never removed its channels from the DSP. Kernel r44 removes them when a
stream stops (see Bluetooth headsets in calls), and the DSP now sleeps
through suspend after a call's earpiece and microphone were used.

## Phosh

A horizontal swipe along the home bar at the bottom of the screen switches
apps: to the right for the previous app, to the left for the next. While
swiping, the current app follows the finger and the next app slides in from
the other side. The switch happens when released after an eighth of the screen
width or after a quick flick, otherwise the current app slides back. Dragging
up still opens the overview, now already when released after an eighth of the
screen height instead of 30 %. Install the `phosh-systemd`
subpackage together with `phosh`, otherwise the session has no shell unit and
login hangs at the spinner.

With automatic brightness on, phosh moved the backlight to a new level in
visible jumps of 12-20 % in light output, one every 150 ms when getting brighter
and every 400 ms when getting darker. It now updates the backlight every 20 ms,
so the change is a smooth fade of the same length.

Screen rotation could get stuck in the wrong orientation in two ways, both
fixed:

- When the sensor reported two orientations a few milliseconds apart, phosh
  dropped the second one while the first rotation was still being applied.
  Phosh now checks the sensor again after each rotation, and waits until the
  orientation has been stable for 150 ms before rotating.
- iio-sensor-proxy sends orientation changes only to programs that currently
  claim the sensor, and phosh releases it while the screen is off. After
  unlocking, phosh used the orientation from before the screen went off. It
  now asks for the current orientation when it claims the sensor again.

On every rotation the screen went black until the apps had redrawn for the
new size. phoc, the compositor, now keeps the last picture of the old
orientation on screen instead: it stays still while the apps redraw, then
turns into the new orientation in 350 ms, shrinking to fit and fading into
the new layout. wlroots draws rotated pictures only in steps of 90 degrees, so
phoc draws it with OpenGL ES directly; flips, and rotations together with a
resolution or scale change, still use the black screen. `temp/phoc` is
Alpine's phoc recipe with the patch, built with the bundled wlroots like the
original.

While Snapshot is the app in front, the volume keys work as the camera
shutter: they take a picture, or start and stop a recording in video mode,
instead of changing the volume. Phosh grabs the volume keys, so it calls
Snapshot's `take-picture` action over D-Bus; this needs the patched Snapshot.

The recipe builds with pmbootstrap's crossdirect, which compiles with the PC's
native cross compiler. Upstream disables it only because of an ARMv7 compiler
crash.

## Mobile data

NetworkManager keeps mobile data connected next to Wi-Fi. Traffic goes over
Wi-Fi, but the LTE connection stays up and costs about 15 mA in suspend
(measured with a SIM in: 23-35 mA with mobile data off, 41-47 mA with it on).

`extras/networkmanager/60-wwan-wifi-switch` is a NetworkManager dispatcher
script that disconnects mobile data while a Wi-Fi connection reaches the
internet, and reconnects it 3-6 s after Wi-Fi is gone:

- Mobile data is only switched off when NetworkManager's connectivity check
  passes on Wi-Fi, so a Wi-Fi network without internet access (a captive
  portal, a broken router) leaves it on.
- It only reconnects mobile data that it disconnected itself. Mobile data
  switched off by hand stays off; mobile data switched on while on Wi-Fi is
  disconnected and comes back once Wi-Fi is gone. With the modem switched off
  it does nothing.
- Mobile data that is still connecting is only disconnected once it is up:
  cancelling it halfway left ModemManager unable to disconnect it, and mobile
  data stayed dead until ModemManager was restarted.
- Wi-Fi going down for a suspend does not count as Wi-Fi being gone, as
  NetworkManager reconnects both after the suspend.
- Calls and SMS are not affected, as the modem stays registered. MMS needs
  mobile data, so it arrives only once the phone is off Wi-Fi.

Install it with:

```sh
sudo install -o root -g root -m 0755 extras/networkmanager/60-wwan-wifi-switch /etc/NetworkManager/dispatcher.d/
```

## VoLTE

The phone can make calls over LTE (VoLTE) with O2 Germany, with AMR-WB
(wideband) audio. Without it, every call falls back to 3G or 2G.

The modem picks a carrier configuration (MBN) from the SIM at every start,
and has none for O2 Germany: it takes a generic one without VoLTE. With
"Commercial-DT-VOLTE" (Telekom), the phone registers for VoLTE on O2's
network and calls use AMR-WB. "Telefonica_UK_Commercial" also registers, but
O2 then picks EVS and the audio from the other side is garbled (each tone
four times higher). 81voltd (Alpine package, enabled by postmarketOS) brings
up the IMS connection the modem asks for.

- `extras/volte-profile/`: the modem goes back to the generic configuration
  at every start (boot, or a restart after a modem crash). `volte-profile` is
  a system service that activates the configured profile
  (`VOLTE_PDC_PROFILE`, default `Commercial-DT-VOLTE`) whenever ModemManager
  reports a modem, unless a call is in progress. It takes effect without a
  modem restart.
- `networkmanager`: NetworkManager disconnected all of the modem's
  connections when it took its own mobile data connection down, which it
  does at every suspend. That included the IMS connection: VoLTE was gone
  during every suspend, and the reconnects on resume raced NetworkManager's
  own until ModemManager answered "InvalidHandle" and mobile data stayed dead
  until a reboot. It now disconnects only its own connection.

Tested: mobile data and VoLTE registration after forced suspend cycles (the
IMS connection now stays up through suspend), calls over VoLTE with
earpiece, speaker and Bluetooth headset, and the profile coming back after a
reboot.

Which profiles the modem has: `qmicli -d qrtr://0 --pdc-list-configs=software`.

```sh
sudo install -m 0755 extras/volte-profile/volte-profile /usr/local/bin/
sudo install -m 0644 extras/volte-profile/volte-profile.service /etc/systemd/system/
sudo systemctl enable --now volte-profile
```

## Wi-Fi

The Wi-Fi firmware of the WCN3990 runs on the modem, and crashes now and
then. If the phone suspended while the driver waited for the restarted
firmware, the restart collided with the resume and Wi-Fi stayed dead until a
reboot. The kernel now keeps the system awake from the crash until the
restart is done (at most 30 seconds). Seen twice on one day since: the
driver reported "device successfully recovered" and Wi-Fi was back within
ten seconds both times.

## Calls

The speaker button in the call app did nothing: the call audio always came
from the earpiece. Three changes make speakerphone work:

- `alsa-ucm-conf-sdm845`: the 6T's Voice Call configuration only had the
  earpiece. It now also has the loudspeaker, which moves the call audio from
  the codec's earpiece output to the loudspeaker amplifier.
- Kernel: the DSP's voice session takes its output when the call starts, so
  changing it during a call only took effect on the next call. The q6voice
  driver now rebuilds the routing part of the session when the output of a
  running call changes; the call itself stays up.
- `extras/call-speaker/`: call apps ask callaudiod for the speaker, and
  callaudiod (deprecated upstream) switches the port of the call output. With
  UCM, PipeWire makes a separate profile for each call output instead,
  "Voice Call (Earpiece, Mic)" and "Voice Call (Mic, Speaker)", so the port
  switch does nothing. `call-speaker-switch` is a user service that follows
  callaudiod's speaker state. It does not switch to the speaker profile:
  a profile switch makes PipeWire close and reopen its PCMs, which stops the
  DSP's microphone port under the running call, and the other side heard
  nothing while the loudspeaker was on. Cutting and restoring the codec's
  earpiece route under the call silenced the earpiece the same way. So
  PipeWire stays on the earpiece profile, and the script only moves the
  call's voice output to the loudspeaker amplifier with the mixer, and back.
  The UCM verb resets those routes when the call ends.
- The DSP's ports to the codec and the speaker amplifier only run while an
  ordinary PCM uses them; the call's own voice PCMs don't count. When
  PipeWire suspended the idle call output, or a profile change replaced it,
  the earpiece went silent. `bt-call-audio` therefore keeps a silent stream
  on the call output and microphone while a call runs on the sound card.

Tested with automated calls (the phone calls a SIP line on the PC, which
measures test tones in both directions, with the PC as Bluetooth headset):
every switch between earpiece, speaker and headset, music playing when the
call starts, a call that ends on the speaker, and the headset disconnecting
and reconnecting during a call.

This needs PipeWire as the audio backend, as WirePlumber switches to the call
profile when a call starts:

```sh
sudo apk add postmarketos-base-ui-audio-backend-pipewire '!postmarketos-base-ui-audio-backend-pulseaudio'
sudo install -m 0755 extras/call-speaker/call-speaker-switch /usr/local/bin/
sudo install -m 0644 extras/call-speaker/call-speaker-switch.service /etc/systemd/user/
systemctl --user enable --now call-speaker-switch
```

### Call volume

On the loudspeaker the volume keys changed the earpiece instead. The call's
voice goes from the DSP straight to the loudspeaker amplifier (TFA9894), past
the codec and PipeWire, and nothing on that path had a volume control: the
amplifier driver's volume steps come from its firmware container, which has a
single step per profile. The kernel now adds "mono Amp Volume" to the
amplifier driver. It sets the amplifier's own volume (0 to -127 dB in 0.5 dB
steps, applied by its firmware) and applies it again after each start of the
amplifier.

`call-speaker-switch` gives the earpiece and the speaker separate volumes,
both remembered across calls (in `~/.local/state/call-speaker-switch`):

- On the earpiece, the call sink's volume is the earpiece volume. On the
  speaker it is the speaker volume, and the amplifier follows it as
  30 * log10(p / 100) dB (100 % = 0 dB, 32 % = -15 dB, 10 % = -30 dB, not
  below -60 dB). Outside of speaker calls the amplifier stays at 0 dB.
- On every switch, and at the start of each call, the call sink gets the
  volume saved for the new output, so the volume slider shows it.
- With a Bluetooth headset connected, the headset's music sink stayed the
  default sink when the call moved from the headset to the earpiece or the
  speaker, and the volume keys changed the headset. While the call is on the
  earpiece or speaker, the call sink is now the configured default;
  WirePlumber's previous setting comes back afterwards.

Tested in calls: the amplifier volume lowered the speaker by the set amount
(-24 dB set, 21-22 dB measured), and earpiece and speaker kept their volumes
across switches, with and without a headset connected.

Android apps in Waydroid sounded quiet because Android's own media volume
was at 5 of 15: phosh takes the volume keys, so Android never sees them. Set
it to the maximum once and use phosh's volume control:

```sh
sudo waydroid shell -- cmd media_session volume --stream 3 --set 15
```

### Waking for calls and SMS

Incoming calls and SMS did not wake the phone from suspend: the kernel leaves
waking disabled for the modem's message channel. An SMS then waited until
something else woke the phone, and as the phone had not acknowledged it, the
network sent it again every few minutes; it showed up 14 times in Chats.

Enabling the wakeup was not enough, as then every suspend failed. While
suspending, the Wi-Fi driver switches the WLAN firmware off with a request to
the modem, and the reply counted as a wakeup event. The kernel now only signals
a wakeup for messages to user space, such as those for ModemManager, and not
for replies to kernel drivers. `extras/modem-wakeup/90-modem-wakeup.rules`
enables the wakeup:

```sh
sudo install -m 0644 extras/modem-wakeup/90-modem-wakeup.rules /etc/udev/rules.d/
```

With this, a call woke the phone and it rang about two seconds later. Standby
power did not change measurably (35-41 mA suspended with the SIM). A map app
that uses the location keeps the modem's GPS sending positions about 20 times
a second, and each of them now wakes the phone: close map apps before putting
the phone away.

### Fetching mail while suspended

GNOME suspends the phone after 15 minutes on battery with the screen off, and
from then on mail and chat apps receive nothing until the phone wakes.
`extras/wake-sync/` wakes the phone every 15 minutes with a systemd timer,
gives the apps 20 seconds to sync, and suspends it again if the screen is
still off and no call is in progress. It does nothing when the phone was
awake anyway. GNOME does not suspend again by itself after such a wake, as
there was no user activity.

```sh
sudo install -m 0755 extras/wake-sync/wake-sync /usr/local/bin/
sudo install -m 0644 extras/wake-sync/wake-sync.service extras/wake-sync/wake-sync.timer /etc/systemd/system/
sudo systemctl enable --now wake-sync.timer
```

The window is set with `WAKE_SYNC_WINDOW` (seconds) in the service. 20
seconds every 15 minutes keep the phone awake about 3% of the time. The
measurement below still used 75 seconds every 10 minutes (about 12%); with
Waydroid kept awake the phone draws about 95 mA in these windows and about
24 mA suspended, so the windows had cost about as much as the suspend.

### Waking without the user

The phone also wakes from suspend on its own: the modem syncs its file
system through `rmtfs`, and each of these requests wakes the phone (traced with kprobes on `qrtr_endpoint_post`: a QMI request,
message 3, from the modem to rmtfs, about 20 to 90 seconds into a suspend).
That wake is needed, the modem waits for the answer. But then Phosh and
gnome-settings-daemon both turned the screen on, as they do after every
resume, and nothing suspended the phone again until GNOME's 15 minutes of
inactivity had passed: one modem sync turned a suspended phone into one with
the screen on for a minute and awake for a quarter of an hour.

- `phosh` and `gnome-settings-daemon` no longer turn the screen on after a
  resume if it was off when the phone suspended. A wake by the user still
  does: the power key press counts as user activity, and notifications wake
  the screen themselves.
- Phosh turned the screen on for a ringing call only through that resume, so
  a call that came in while the phone was already awake with the screen off
  rang with the screen off and went unnoticed. Phosh now turns the screen on
  when a call starts ringing; tested with three calls to the awake phone, the
  screen came on about a second after each started ringing.
- `extras/wake-sync/wake-resuspend.service` runs `wake-sync --resume` after
  every resume. If the screen is still off after 10 seconds
  (`WAKE_RESUSPEND_WINDOW`), long enough for ModemManager to fetch an SMS,
  and no call is in progress, it suspends the phone again. Timer wakes keep
  their 20 second window. Only the resume the timer caused counts as a timer
  wake: the phone often woke again on its own a few seconds after the
  window, and that wake used to be taken for the timer's and left the phone
  awake until the next timer, about half of each night.
- A sound that is still playing at the end of a window (a notification in
  Waydroid) is waited for, up to 60 seconds (`WAKE_SYNC_PLAYBACK_WAIT`),
  instead of keeping the phone awake for good: one such sound kept it awake
  a whole night.
- As a safety net, each timer run also suspends a phone that is awake with
  the screen off while the session has been idle for 10 minutes
  (`WAKE_SYNC_IDLE_SUSPEND`, from logind's idle hint), after giving the
  apps their window.

```sh
sudo install -m 0755 extras/wake-sync/wake-sync /usr/local/bin/
sudo install -m 0644 extras/wake-sync/wake-resuspend.service /etc/systemd/system/
sudo systemctl enable wake-resuspend.service
```

Tested at the login screen: a modem wake 15 seconds into a suspend left the
screen off, and the phone suspended again 16 seconds later and stayed
suspended for the rest of the test (more than 3 minutes).

How often the modem wakes the phone varies: during the tests above it was
every 20 seconds to 2 minutes, but left untouched overnight the phone slept
through whole 10 minute timer intervals for an hour, until a single wake
after which, without `wake-resuspend`, it stayed awake for the next five
hours.

Measured in the user session (kernel r47) with the battery gauge, unplugged
and untouched, Wi-Fi, Bluetooth and the SIM on, screen off, about an hour
each:

| | Average | Suspended |
|---|---|---|
| Awake, no suspend | 47-56 mA | 0% |
| Auto-suspend, `wake-sync` and `wake-resuspend` | 34 mA | 87% |

In the second hour the phone woke 8 times: 7 times for the timer, which
kept it awake for 75 seconds each, and once on its own, after which
`wake-resuspend` suspended it again 10 seconds later. The suspended current
works out to about 31 mA. With a 2.8 Ah battery that is about three and a
half days of standby instead of about two and a quarter. The deepest sleep
states would save more (see [Deep sleep](#deep-sleep)).

### Suspending on battery after a full charge

After a full charge the phone did not suspend at all, and phosh kept showing
it as plugged in, until the battery had dropped below 100%, which took hours.
The battery gauge (bq27411) keeps its "full" flag while the remaining charge
is above its learned full capacity (here 2693 mAh remaining against 2569 mAh
full, so it shows 100%), and the kernel reported the battery as full whenever
that flag was set, even with current flowing out. UPower then did not count
the phone as on battery, and GNOME used its settings for mains power, which
never suspend. The kernel now reports the battery as discharging whenever
current flows out of it, and full only otherwise; after unplugging, UPower
reports the phone on battery straight away.

### Alarms

GNOME Clocks (51) only rang an alarm if the phone happened to be awake at
that time: it schedules nothing that wakes the phone, and it did not even run
in the background. `temp/gnome-clocks` adds both:

- A wakeup timer for each alarm, based on Guido Günther's upstream merge
  request [!344](https://gitlab.gnome.org/GNOME/gnome-clocks/-/merge_requests/344)
  (not merged yet): Clocks arms a `CLOCK_BOOTTIME_ALARM` timer through
  gmobile, which takes the phone out of suspend at the alarm time. Only alarms
  in the alarm list arm one: the dialog for setting an alarm creates a
  throwaway alarm for every turn of the hour or minute wheel, to look for
  duplicates, and each of these armed a timer of its own at first.
- From that wakeup until the alarm has rung, and while it rings, Clocks
  blocks suspend through logind, so that `wake-resuspend` or GNOME do not put
  the phone back to sleep, and it keeps the screen from going idle.
- The alarm notification is sent as urgent: GLib sends a "high" priority
  notification with normal urgency, and Phosh only turns the screen on for
  critical ones.
- A background mode (`-b`, a patch postmarketOS carried before), started at
  login by the `gnome-clocks.service` user unit of `gnome-clocks-systemd`.
  The package adds a drop-in that grants the unit `CAP_WAKE_ALARM` (the
  systemd user manager already holds it, so no file capabilities are needed)
  and restarts it if it quits, and it lets D-Bus activation start Clocks
  through the unit, so that it always runs with the capability.

The screen still stayed off when GNOME's suspend had been refused before the
alarm: gnome-settings-daemon then stays in its "sleep" idle state and ignored
the shell's request to wake the screen, which it only accepts from the "dim"
and "blank" states. `temp/gnome-settings-daemon` accepts it from "sleep" too
and goes back to a blank screen afterwards. This also helps calls that come
in while a program blocks suspend.

Tested: with the screen turned off by the power key, the phone suspended
after 3 minutes, Clocks woke it 1.8 seconds after the alarm time, the alarm
rang and the screen turned on.

## Bluetooth audio

`extras/bluetooth-audio/` (needs PipeWire, see [Calls](#calls)):

- `bluetooth-default.lua`: a WirePlumber script that makes a Bluetooth audio
  output the default output when it connects, for example a headset. When it
  disconnects, WirePlumber goes back to the previous default.
- `greetd-60-no-bluetooth.conf`: the login screen runs its own WirePlumber as
  the user greetd. It registered the Bluetooth hands-free profile at boot and
  still held it when the user session's WirePlumber started, so headsets had
  no call profile in the user session. This turns Bluetooth off for the login
  screen's WirePlumber.

```sh
sudo install -Dm 0644 extras/bluetooth-audio/bluetooth-default.lua /usr/local/share/wireplumber/scripts/bluetooth-default.lua
sudo install -Dm 0644 extras/bluetooth-audio/60-bluetooth-default.conf /etc/wireplumber/wireplumber.conf.d/60-bluetooth-default.conf
sudo install -d -o greetd -g greetd -m 0700 /var/lib/greetd/.config/wireplumber/wireplumber.conf.d
sudo install -o greetd -g greetd -m 0644 extras/bluetooth-audio/greetd-60-no-bluetooth.conf /var/lib/greetd/.config/wireplumber/wireplumber.conf.d/60-no-bluetooth.conf
systemctl --user restart wireplumber
```

### Bluetooth headsets in calls

Calls go to a connected Bluetooth headset, both ways. On this phone the
Bluetooth chip (WCN3990) does not send call audio over its serial link to
the CPU: in the hands-free profile no voice packets arrived at all. It
exchanges call audio with the audio DSP over a second SLIMbus, like on
Android, and mainline Linux had no support for that path. Three parts
add it:

- Kernel: the second SLIMbus controller and its DSP ports (SLIMBUS_7), a
  driver for the WCN3990's SLIMbus audio interface, and the sound card
  links. The SLIMbus driver computed the wrong register block for a second
  controller, registered itself twice, and never removed a stream's
  channels from the DSP, so a stream could not be set up again at another
  rate until the next boot. Like Qualcomm's own driver, the WCN3990 driver
  sets up its port once per stream instead of on every start and stop.
- `alsa-ucm-conf-sdm845`: a "Bluetooth" device in the Voice Call
  configuration, so PipeWire offers a "Voice Call (Bluetooth)" profile
  that moves the call audio to the SLIMbus ports. It has the lowest
  priority, as it only works while the headset's call link is up. It
  shares its PCMs with the earpiece, so when switching it disconnects the
  PCMs from the old ports before connecting them to the new ones. In the
  other order a PCM that PipeWire keeps open stays attached to the
  Bluetooth ports after leaving the profile, and the headset was silent
  after switching back to it (the phone's own microphone failed as well).
  The call's voice routes still switch new-before-old: without any voice
  port the DSP drops the call audio.
- `extras/bluetooth-audio/bt-call-audio`: a user service that, while a
  headset is connected, switches the headset to its hands-free profile
  when an outgoing call starts dialing or a call is answered, keeps the
  headset's call link open (the chip only answers on the SLIMbus while it
  is up), and then selects the Bluetooth call profile. When the call ends,
  the headset goes back to its previous profile. The speaker button still
  works: on moves the call to the loudspeaker, off back to the headset.
  Profiles are set without saving them, so WirePlumber never restores the
  Bluetooth call profile on its own. It also offers the call's output on the
  session bus (`org.postmarketos.CallAudioOutput`) for the call screen.
  It takes the headset only while ModemManager reports a call, reopens the
  headset link if PipeWire drops it during the call (up to three times,
  then the call stays on the earpiece), and switches the sound card back
  to HiFi when a call profile is left on without a call (callaudiod's own
  switch at hang-up sometimes fails).
  The call audio bypasses PipeWire, so the volume keys, which change the
  sound card's Bluetooth call sink, would do nothing: the helper passes
  that volume on to the headset's sink, which PipeWire sends to the
  headset, and the headset's own buttons back to the phone.
  For two minutes after a call it moves the default output and input off
  the sound card's call devices (the call stack makes them the default, and
  then nothing is heard), and reselects HiFi if a call device outlives its
  profile. A car kit that connects hands-free before A2DP stays on the
  hands-free profile; without a call it is switched to A2DP after 3 s, so
  music does not play over the narrowband call link.
- `calls` and `phosh`: their call screens (both use a copy of libcall-ui)
  replace the speaker button with an output button while a headset is
  connected. It shows the current output and opens a menu with Earpiece,
  Speaker and the headset's name. A chosen earpiece stays for the rest of
  the call; the next call starts on the headset again. Without the helper
  or a headset, the speaker button stays as before.

```sh
sudo install -m 0755 extras/bluetooth-audio/bt-call-audio /usr/local/bin/
sudo install -m 0644 extras/bluetooth-audio/bt-call-audio.service /etc/systemd/user/
sudo install -m 0644 extras/bluetooth-audio/bt-msbc.conf /etc/modprobe.d/
systemctl --user enable --now bt-call-audio
```

The modprobe setting takes effect at the next boot.

Incoming calls ring on the phone; the audio moves to the headset when the
call is answered.

During a call the output can be switched between the headset, the
earpiece and the speaker; a test call with 10 switches had sound on every
output.

Calls use wideband audio (mSBC, 16 kHz) when the headset supports it,
otherwise narrowband (CVSD, 8 kHz). The controller has to encode mSBC
itself, because the audio reaches it as plain samples over the SLIMbus,
while PipeWire asks for a link that carries its own mSBC data. The kernel
parameter in `bt-msbc.conf` turns such links into links the controller
encodes; without it the helper falls back to narrowband. To always use
narrowband:

```sh
systemctl --user edit bt-call-audio   # add: [Service] Environment=BT_CALL_WIDEBAND=0
```

Checked by ear with a 6 kHz test tone (`tools/bt-sco-slimbus/wbtest.sh` in
the development tree): narrowband cannot carry it and it stays silent, over
mSBC it is audible, and a 440 Hz tone sounds clearer. A real call over
mSBC had sound on the headset after every switch between headset,
earpiece and speaker.

### Car kits

A car kit (an Alpine unit) connected but played no music, and calls did not
go through it. It encrypts the link while the connection is still being set
up. The kernel then marked the connection as complete before it had read the
car's features, skipped the name request, and so never told bluetoothd that
the car was connected (bluetoothd logged "Authorization request for
non-connected device!?"). The music and hands-free connections the car opened
next timed out. The kernel now also requests the name for such connections,
which announces them to bluetoothd.

`temp/bluez` fixes what came after that:

- When the car reconnects, it opens hands-free and then sets up A2DP
  itself. bluez started its own A2DP setup 2 s after hands-free and, when
  that crossed the car's, the car stalled with hands-free only. bluez now
  waits 6 s like Android, and while the car has the A2DP signalling channel
  open, up to 10 s more for the car's own setup.
- The car's display and buttons controlled the first registered player,
  with `mpris-proxy` often an idle audio player instead of the one that was
  playing. bluez now addresses the player that starts playing.
- NewPipe sends the artist as a single string; bluez rejected the player,
  so the car could neither show nor control it.

### Playback and suspend

`extras/playback-inhibit/` is a user service that keeps the phone from
suspending while audio plays or a Bluetooth audio device is connected:
gnome-settings-daemon otherwise suspends during music or podcasts, and a
suspend drops headsets and car kits. It marks this in
`$XDG_RUNTIME_DIR/playback-inhibit.active` for `wake-sync`, which suspends
through logind and does not see gnome-session inhibitors. Like Android, it
pauses the playing media players when a Bluetooth audio device disconnects,
and during phone calls, continuing those it paused when the last call ends.

```sh
sudo install -m 0755 extras/playback-inhibit/playback-inhibit /usr/local/bin/
sudo install -m 0644 extras/playback-inhibit/playback-inhibit.service /etc/systemd/user/
systemctl --user enable --now playback-inhibit
```

## Location

The modem's GPS works through ModemManager and geoclue: outdoors the first fix
came about 48 s after a cold start, with 7 satellites. geoclue switches the GPS
on while an app asks for a location and off again afterwards.

### Location in Waydroid

Waydroid has no GPS of its own, so Android apps such as CoMaps never got a
position. `extras/waydroid-location/` is a system service that replaces
Android's `fused` and `gps` location providers with test providers and, while
an Android app asks for a location, feeds them the position from geoclue once
a second:

- It starts with Waydroid and does nothing until an app asks for a location.
  Then it starts geoclue, which switches the GPS on. 30 s after the last app
  stopped asking, it stops geoclue again, so the GPS is off while no app needs
  it.
- Indoors geoclue only has the position estimated from the mobile network and
  Wi-Fi, with an accuracy of tens of kilometres; outdoors the GPS fix takes over.
- geoclue makes every client wait for a permission agent of its user, and phosh
  only runs one for the logged-in user, not for root. The service therefore
  talks to geoclue as the user running phosh and needs a phosh session.
- Only the position is passed on, so Android gets no heading. The phone's
  compass works through iio-sensor-proxy, but it is not passed on yet.

Install it with:

```sh
sudo install -m 0755 extras/waydroid-location/waydroid-location-bridge /usr/local/bin/
sudo install -m 0644 extras/waydroid-location/waydroid-location-bridge.service /etc/systemd/system/
sudo install -m 0644 extras/waydroid-location/90-waydroid-location-bridge.conf /etc/geoclue/conf.d/
sudo systemctl restart geoclue
sudo systemctl enable --now waydroid-location-bridge
```

## Messengers in Waydroid

WhatsApp and Molly (a Signal client, linked to the Signal account as a
secondary device) run as Android apps in Waydroid, and they did not start
until they were opened after a boot. `extras/waydroid-messengers/` starts
them in the background after every Android boot and exempts them from
Android's battery saving (doze, app standby, background restrictions), so
they receive messages without being opened first. Set `WAYDROID_MESSENGERS`
in the service for other apps.

Android itself also has to boot at login: Waydroid's autostart entry
`waydroid-session.desktop` is marked to be skipped under systemd, but no
systemd unit replaces it, so the session only started when an app was
opened. `waydroid-session.service` starts it with the graphical session.

Android also goes to sleep when its 60 s screen timeout runs out, and
Waydroid then freezes the whole container, so the messengers received
nothing until an app was opened again. The script keeps Android's virtual
screen on (`svc power stayon true`). This also matters for suspend: a
frozen container can leave an app thread stuck in a FUSE request, and the
kernel then fails every suspend attempt ("Freezing user space processes
failed").
Waydroid's multi-window mode (`waydroid prop set
persist.waydroid.multi_windows true`, as the user) is not used: it gives
every app a desktop title bar with close and maximize buttons instead of
Android's navigation buttons.
Waydroid maps and closes a window right after the session starts,
which left Phosh's home folded on the bare wallpaper; phosh r107 fixes that.

```sh
sudo install -m 0755 extras/waydroid-messengers/waydroid-messengers /usr/local/bin/
sudo install -m 0644 extras/waydroid-messengers/waydroid-messengers.service /etc/systemd/system/
sudo systemctl enable --now waydroid-messengers
install -Dm 0644 extras/waydroid-messengers/waydroid-session.service ~/.config/systemd/user/waydroid-session.service
systemctl --user enable waydroid-session
```

## Alert slider in Waydroid

The alert slider switches feedbackd's profile (`fbd-alert-slider`), which
silences the native apps. Android apps in Waydroid play their notification
and ring sounds themselves and kept ringing with the slider on silent.
`extras/waydroid-ringer/` sets Android's ringer mode from the profile:
full gives normal, quiet vibrate, silent silent; media playback is not
affected, and Do Not Disturb inside Android is left as it is. The switch
reaches Android within a second. Android keeps the ringer mode across
restarts; a switch while Waydroid is down is applied when it is back.

Android 13 has no shell command for the ringer mode, so the script calls
the audio service directly (`service call audio 40`, `setRingerModeInternal`
in LineageOS 20; AOSP numbers it 35).

```sh
sudo install -m 0755 extras/waydroid-ringer/waydroid-ringer /usr/local/bin/
sudo install -m 0644 extras/waydroid-ringer/waydroid-ringer.service /etc/systemd/system/
sudo systemctl enable --now waydroid-ringer
```

## Waydroid after a boot from charging

When the phone is switched on from the charging screen, the bootloader passes
`androidboot.mode=charger` on the kernel command line, before
`androidboot.mode=normal`. Waydroid's Android reads the same command line,
takes the first value and runs its charger boot: it never starts the Android
system, and an app started from phosh hangs on an empty screen.

`extras/waydroid-charger-boot/` gives the container a command line in normal
mode. `waydroid-cmdline` runs before the Waydroid container starts, writes a
copy of the command line with `charger` replaced by `normal`, and adds an LXC
mount hook, `waydroid-cmdline-hook`, that bind-mounts the copy over the
container's `/proc/cmdline`. LXC refuses mount entries onto `/proc` from
outside the container, hence the hook. `waydroid init` and upgrades rewrite
the LXC config, so the hook is added again on every start.

Install it with:

```sh
sudo install -m 0755 extras/waydroid-charger-boot/waydroid-cmdline extras/waydroid-charger-boot/waydroid-cmdline-hook /usr/local/bin/
sudo install -d /etc/systemd/system/waydroid-container.service.d
sudo install -m 0644 extras/waydroid-charger-boot/waydroid-cmdline.conf /etc/systemd/system/waydroid-container.service.d/
sudo systemctl daemon-reload
sudo systemctl restart waydroid-container
```

## Building

With [pmbootstrap](https://docs.postmarketos.org/pmbootstrap/), copy a recipe
over the same folder in your pmaports checkout, then build it:

```sh
pmbootstrap build linux-postmarketos-qcom-sdm845
pmbootstrap build --arch aarch64 libcamera
pmbootstrap build --arch aarch64 snapshot
pmbootstrap build --arch aarch64 calls
pmbootstrap build --arch aarch64 gnome-settings-daemon
pmbootstrap build --arch aarch64 gnome-clocks
pmbootstrap build --arch aarch64 phosh
pmbootstrap build --arch aarch64 phoc
pmbootstrap build --arch aarch64 alsa-ucm-conf-sdm845
```

Packages other than the kernel need `--arch aarch64` when built on an x86 PC,
otherwise pmbootstrap builds them for the PC. phosh lands in
`packages/systemd-edge/aarch64/` in pmbootstrap's work folder.

Installing the kernel flashes the boot partition, so make sure you can recover
the phone with fastboot first. The packages' version numbers are bumped locally,
so a newer upstream package will replace them.

## Licences

Each package keeps its project's licence: the Linux kernel is GPL-2.0-only, including the OIS
controller data taken from the OnePlus kernel, and
libcamera is LGPL-2.1-or-later and GPL-2.0-or-later, and libcamera's tuning files
are CC0-1.0. The recipes come from pmaports. Snapshot is GPL-3.0-or-later, and its recipe comes
from Alpine aports. Phosh is GPL-3.0-only. The sdm845 UCM configuration is BSD-3-Clause.
