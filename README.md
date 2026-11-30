# sense-explorer-v2

Qt 6 / QML demo that shows Sense HAT V2 sensors on a Raspberry Pi 4 running Zephyr.

Sense Explorer shows the temperature, humidity, pressure, motion and light readings of a Sense HAT V2, and drives its 8x8 LED matrix and joystick, from a Qt Quick UI (800x480, touch) running on Zephyr RTOS. The UI is plain QML on top of a small backend interface, so it also runs on a desktop with simulated values.

> **Status (2026-11-30): a demo, run on one board.** Every result below comes from one Raspberry Pi 4 Model B with an 800x480 touch display and one Sense HAT V2, from runs of a few minutes to about an hour. Long-run stability, memory use and other boards were not checked. See "What was checked".

## Screens

| Page | Shows |
|---|---|
| Environment | Temperature, humidity and pressure cards, and a 60-second history of the selected one |
| Motion | Roll and pitch (from the accelerometer only), a 10-second acceleration history, angular velocity and magnetic field as numbers |
| Light & LED | Colour sensor readings (uncalibrated), and an 8x8 LED editor: pick a colour, touch a cell, fill all, clear |
| System | Zephyr and Qt versions, CPU load (average of all cores), the use of the `malloc` heap and, in a build with the network, the network interfaces (name, link, addresses, MAC), updated once per second |

A joystick left or right press (the left and right keys on a desktop) switches pages; the four pages are a cycle. When a sensor cannot be read, its values show `--` and the error counter in the footer goes up.

## How it works

```text
Sense HAT (I2C) <-> Zephyr thread <-> shared memory (mutex) <-> SensorBackend (QObject) <-> QML
```

- One Zephyr thread owns all I2C traffic: sensors, LED matrix and joystick. Qt objects are never touched from that thread.
- `SensorBackend` copies the latest values with a 50 ms `QTimer` in the Qt thread and exposes them as properties and signals. `MockBackend.qml` has the same property names, so the UI runs without hardware.
- The Zephyr side (`zephyrsensors.h`) is five functions: `sensorsStart`, `sensorsGet`, `sensorsTakeJoystick`, `ledSet` and `systemStatsGet` (the System page). Another platform only has to implement those; `systemStatsGet` may report that nothing is available.

| Device | How it is read |
|---|---|
| Temperature and humidity (HTS221), pressure (LPS25HB), accelerometer, gyroscope and magnetometer (LSM9DS1) | Zephyr's standard sensor drivers (`zephyr/sensehat.conf`, `zephyr/sensehat.overlay`) |
| Colour (TCS3400 family, presumed) | Registers read directly at I2C address 0x39, because Zephyr's `tcs3400` driver waits for an interrupt pin that may not be wired |
| Joystick | Register 0xF2 of the microcontroller at 0x46, polled at 20 Hz; a press is kept until the UI takes it |
| LED matrix | One 192-byte burst write to register 0 of the microcontroller at 0x46 (5-bit values) |

## Requirements

- A Raspberry Pi 4 Model B (`rpi_4b/bcm2711`) with a Sense HAT V2 and a display.
- A Zephyr workspace (v4.5.0 was used), the Zephyr SDK and `west`.
- The `zephyr-module` of [signal-slot/qt6-for-zephyr](https://github.com/signal-slot/qt6-for-zephyr), and a static Qt 6.12 cross build for Zephyr with Qt Quick, Quick Layouts and Qt Graphs, plus a host Qt of the same version.
- [signal-slot/yakogl](https://github.com/signal-slot/yakogl) for OpenGL ES (see below).

## YakoGL: a change is needed for the graphs

Qt Graphs draws its line series through Qt Quick Shapes' curve renderer, which builds 32-bit index geometry without asking for `GL_OES_element_index_uint` (read in the Qt sources). YakoGL's ES 2.0 surface refuses `GL_UNSIGNED_INT` indices, so on the board the line series are not drawn (the axes and labels are).

The runs described here used a local YakoGL change that accepts `GL_UNSIGNED_INT` and advertises the extension. It is **not** in YakoGL's `main`; the problem is reported in [signal-slot/yakogl#6808](https://github.com/signal-slot/yakogl/issues/6808). Until that is resolved, point `YAKOGL_DIR` (the Qt build) and `YAKOGL` (`build-board.sh`) at a tree with such a change, or expect no lines in the graphs. The branch `demo/sense-explorer-zenn` of signal-slot/yakogl (`e6f001e8`) has the change and the `gl_FragData[0]` fix below, on the `main` commit that the runs used (`0239b287`); it is not a pull request.

Grid lines also depend on the `gl_FragData[0]` read fix ([signal-slot/yakogl#6479](https://github.com/signal-slot/yakogl/pull/6479)). Whether the grid is drawn on the board was not checked.

## Building the dependencies

The image needs three things that are not in this repository. The steps follow the scripts of `qt6-for-zephyr`. They were run once from scratch on 2026-11-30 in a Docker container, starting from a plain `ubuntu:24.04` image with only `sudo` added (not on an installed Ubuntu or Kubuntu), with `qt6-for-zephyr` at `7919b3e7` (the same tree as `1322833c`), YakoGL at `e6f001e8` and this repository at `2b6e2df0`; the image built there ran on the board (see "What was checked").

1. **Zephyr and its SDK.** A west workspace at Zephyr v4.5.0 (the commit pinned in `zephyr-module/tools/rpi4-pins.sh` of `qt6-for-zephyr`), and Zephyr SDK 1.0.1.
2. **YakoGL.** Clone [signal-slot/yakogl](https://github.com/signal-slot/yakogl) and check out a tree with the change for `GL_UNSIGNED_INT` described above, such as the branch `demo/sense-explorer-zenn` (`e6f001e8`, on `main` at `0239b287`, not on the commit pinned in `rpi4-pins.sh`). It needs a Rust nightly toolchain; the run from scratch also installed the `rust-src` component. The Qt build below takes this tree as `YAKOGL_DIR`, and `build-board.sh` takes it as `YAKOGL` and adds it as a Zephyr module with `ZEPHYR_EXTRA_MODULES`.
3. **Qt 6.12 for Zephyr.** Use the Qt 6.12 port of `qt6-for-zephyr` (the `zephyr-qt6.12` branch at the time of writing). Build a host Qt of the same version first (`QT_HOST_PATH`), then cross-build Qt with OpenGL ES and Qt Graphs:

   ```sh
   WITH_GL=1 QT_SUBMODULES="qtbase;qtdeclarative;qtsvg;qtgraphs" \
   QT_HOST_PATH=/path/to/host-qt PREFIX=$HOME/qt-zephyr-rpi4-graphs-gl \
   YAKOGL_DIR=/path/to/yakogl RPI4_ALLOW_UNPINNED=1 \
   ./build-qt-zephyr-rpi4.sh
   ```

   With `WITH_GL=1` the script checks that YakoGL is at the pinned commit and stops otherwise; `RPI4_ALLOW_UNPINNED=1` turns that into a warning, which a tree with the change above needs.

   `PREFIX` is what `build-board.sh` takes as `QT_ZEPHYR_PREFIX`. The GL build needs the qtbase change for a 32-bit screen depth that the `qt6-for-zephyr` branch carries (see the header of the script).

   For the network information on the System page, add `WITH_NETWORK=1` to the command (QtNetwork) and use another `PREFIX`. This needs the `qt6-for-zephyr` changes that add `WITH_NETWORK` and the Zephyr backend of `QNetworkInterface` (signal-slot/qt6-for-zephyr#50, signal-slot/qt6-for-zephyr#52 and signal-slot/qtbase-for-zephyr#5), which are in its `zephyr-qt6.12` branch since 2026-11-30 (`1322833c`).

The sensor thread uses floating point at the same time as Qt, so the image needs `CONFIG_FPU_SHARING=y`. This repository does not set it: it comes from `qt-app/boards/rpi_4b_bcm2711_gl.conf` of `qt6-for-zephyr`, which `build-board.sh` always passes.

`qt6-for-zephyr` also has `zephyr-module/tools/west-build-rpi4.sh`, which builds any Qt application directory for the same board with the pins checked. `build-board.sh` is the same build with this application's own Kconfig fragment and overlay added, without the pin check.

## Build

### On a desktop

```sh
cmake -S . -B build -DCMAKE_PREFIX_PATH=/path/to/Qt/6.12.0/gcc_64 -GNinja
ninja -C build
```

The binary starts the UI with no sensors, so every value shows `--`. To see simulated values, run the QML file directly:

```sh
/path/to/Qt/6.12.0/gcc_64/bin/qml qml/Main.qml
```

`tools/shot.sh <page> <out.png>` renders a page offscreen to a PNG, with the simulated values. `<page>` is the page number: 0 Environment, 1 Motion, 2 Light & LED, 3 System. Set `QT_HOST_DIR` if Qt is not under `~/Qt/6.12.0/gcc_64`.

### For the Raspberry Pi 4

`build-board.sh` runs `west build` with the right configuration files. The header of the script lists the environment variables it needs (Zephyr workspace, SDK, `qt6-for-zephyr`, the Qt prefixes and YakoGL):

```sh
./build-board.sh            # output: build-board/zephyr/zephyr.bin
```

With a Qt built with QtNetwork as `QT_ZEPHYR_PREFIX`, `WITH_NETWORK=1` adds the board's Ethernet with DHCP (`zephyr/network.conf`), and the System page lists the network interfaces from Qt's `QNetworkInterface`. The application has no Zephyr network code of its own:

```sh
WITH_NETWORK=1 ./build-board.sh   # output: build-board-net/zephyr/zephyr.bin
```

The network build has its own default build directory, since the Qt prefix is kept in the CMake cache. The script stops if a build directory was configured with another `QT_ZEPHYR_PREFIX`.

Writing the image to an SD card is not part of the script.

### Why the layout is not a typical Zephyr application

This is a Qt application, not a Zephyr application with `prj.conf`, `boards/` and `src/`. `CMakeLists.txt` is an ordinary Qt project (`qt_add_executable`, `qt6_add_qml_module`) and does not call `find_package(Zephyr)`.

The Zephyr application is the `qt-app` of `qt6-for-zephyr`, which owns the Zephyr side of the build. It takes any existing Qt application directory through `-DQT_APP_DIR` without changing it, so the same sources also build on a desktop. That is why the board-specific files here (`zephyr/sensehat.conf` and `zephyr/sensehat.overlay`) are not picked up automatically: `build-board.sh` passes them to `west build` with `-DEXTRA_CONF_FILE` and `-DEXTRA_DTC_OVERLAY_FILE`, next to the GL settings of `qt-app`.

(This follows how `qt-app` is described in its `CMakeLists.txt`. Making the application a standard Zephyr one, with its own `find_package(Zephyr)`, was not tried.)

## What was checked

On one board, 2026-11-16, from runs of about 220 to 240 seconds:

| Item | Result | Basis |
|---|---|---|
| UI | No broken text; graph lines drawn; smooth motion | Observation |
| Sensor values | Values change on screen | Observation (the numbers were not checked for plausibility) |
| LED matrix | Off at start; lit and cleared as intended | Observation, and `[led] write ok` in the serial log |
| Joystick | 4 presses (right, left, right, press), all recorded | Serial log |
| Errors | No `GL error`, no exception | Serial log |

The System page, on the same board, 2026-11-18, from runs of 300 to 420 seconds:

| Item | Result | Basis |
|---|---|---|
| Page switching | Left and right go round the four pages (24 presses in the serial log of one run) | Observation, serial log |
| Up and down | The page did not change, also on the System page (15 presses in the serial log of one 300 s run) | Observation, serial log |
| Press | Does nothing in the page logic; pressed once in each of two runs, and whether the page changed was not observed | QtTest on the host; serial log |
| CPU load | 2 to 5 % and steady while the page was open; after start-up it went from `--` to a value (the first reading is not shown) | Observation |
| Memory and versions | Shown on the page; the numbers were not compared with another source | Observation |
| Errors | No `<err>`, no `GL error`, no exception | Serial log |

The `[hb] cpu busy` line that the `qt6-for-zephyr` module prints to the serial log is a different calculation. In the 420 s run it printed values from 0 to 102 % and left out 16 of 40 beats, while the page stayed at 2 to 5 %; the cause of that line's values is not known.

The network build (`WITH_NETWORK=1`), on the same board, 2026-11-30, one run of about 64 minutes, with the module of signal-slot/qt6-for-zephyr#52 at `7919b3e7` (on top of signal-slot/qt6-for-zephyr#50):

| Item | Result | Basis |
|---|---|---|
| Address | DHCP gave an address 8.7 s after boot, and the Network card showed it | Observation, serial log |
| Network card | With only `eth0` listed, no position bar was shown | Observation |
| Other pages | Graphs and touch kept working | Observation |
| Errors | No exception; no `<err>` or `<wrn>` other than "fs: mount point not found" at boot | Serial log |

An earlier run of about 14.7 minutes, with the `qt6-for-zephyr` changes before their review and the card before it could scroll, gave the same results for the other pages and the errors; the address came 12.7 s after boot.

The image built from scratch in the Docker container (see "Building the dependencies"), on the same board, 2026-11-30, was checked only briefly. It worked as expected when checked by eye (which pages and items were looked at was not recorded). Its serial log of about the first 250 seconds had no exception and no `<err>` or `<wrn>` other than "fs: mount point not found". The log has many `--- N messages dropped ---` lines, as the 64-minute run's log does, so the dropped lines could not be checked.

Not checked for the network build: Wi-Fi, IPv6, scrolling the card, a cable pulled while running, booting without a cable, and runs longer than about an hour.

Not checked: long runs, memory growth, grid lines, the Motion page by eye, repeated or long joystick presses, LED brightness limits and current, and the colour sensor against the colours on screen.

## Known limits

- The UI text is English only: the board image carries only the Roboto font.
- The colour values are uncalibrated references. The temperature reads above room temperature (board heat; not investigated).
- LED brightness is fixed at a default of 0.25 and cannot be changed from the screen.
- Joystick up, down and press are read but not used by the UI.
- The CPU load comes from a measurement window that Zephyr keeps once per CPU: anything else that calls `cpu_load_get_cpu()` with reset (the periodic log `CONFIG_CPU_LOAD_LOG_PERIODICALLY`, the `cpu_freq` on-demand policy) would shorten it. Neither is enabled in this build. If no time has passed between two readings, the function returns 0 and the page shows 0 %.
- The CPU load of the System page is the average of all cores (one core at 100 % shows about 25 % on the 4-core board) and counts time waiting on the GPU as idle. It comes from Zephyr's `cpu_load_get_cpu()` (`CONFIG_CPU_LOAD`, set in `zephyr/sensehat.conf`), which is documented as not counting time in interrupts. The memory figures are for the `malloc` heap only (not the kernel heap, thread stacks or GPU memory); they need `CONFIG_SYS_HEAP_RUNTIME_STATS` (set in `zephyr/sensehat.conf`) and use a function that is declared only in a private header of Zephyr's libc. Without them the page shows `--`.
- If the sensor thread stops (for example an I2C call that never returns), nothing on screen says so: the status stays "Ready" and only the "N s ago" ages in the footer grow. There is no watchdog.
- The LED matrix is written only when the picture changes. If the Sense HAT loses power and comes back, the matrix is not refreshed and may differ from the picture on screen.
- The IMU is one group: if the magnetometer cannot be read, roll, pitch and the acceleration graph become unavailable too, and only the first failure is counted as an error.
- A joystick press shorter than one 50 ms read period can be missed. A button already held at boot counts as a press.
- The 16 KiB stack of the sensor thread was not measured.
- In the network build, the application starts only when the Ethernet link is up or after `CONFIG_NET_CONFIG_INIT_TIMEOUT` (30 s), because Zephyr's network configuration library waits for the link before the application (`subsys/net/lib/config/init.c` in v4.5.0, read from the source; booting without a cable was not tried).
- The Network card scrolls (drag; not tried yet) when the interfaces and addresses do not fit, and long lines are cut with "…".

## Layout

| Path | Role |
|---|---|
| `main.cpp` | Creates the backend and shows `qrc:/SenseExplorer/App.qml` |
| `sensorbackend.h/.cpp` | The `QObject` backend used on the board |
| `zephyrsensors.h/.cpp` | The Zephyr thread (I2C); a stub on other platforms |
| `qml/` | The UI, `MockBackend.qml` and `Theme.qml` |
| `zephyr/` | Kconfig fragment and devicetree overlay for the Sense HAT, and `network.conf` (Ethernet with DHCP, `WITH_NETWORK=1`) |
| `build-board.sh` | Builds the Zephyr image |
| `tools/shot.sh` | Offscreen screenshot of a page |

## License

BSD-3-Clause, the same as the sample code of `qt6-for-zephyr`. See `LICENSE`. Each source file carries an `SPDX-License-Identifier` line.
