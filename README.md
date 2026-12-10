# BatteryBar — Custom UI & Resource Monitor

A lightweight macOS menu bar battery and system resource monitor for Apple Silicon.

This is a customized fork of [isolson/BatteryBar](https://github.com/isolson/BatteryBar), based on upstream `v1.1.0`. The original battery sensing and power calculations are retained.

## Features

- Native battery symbol and percentage in the menu bar, with a bolt when external power is connected.
- Card-style popover with charger input and system power consumption.
- Circular CPU, GPU and memory utilization indicators.
- Top five apps ranked by memory footprint, with total-RAM percentage, MB/GB and grouped subprocess counts.
- Collapsible Battery Details: health, temperature, voltage, amperage, cycle count, charging advice and adapter information.
- Light/dark appearance and 1×/2× menu bar image representations.
- Resource sampling every five seconds while the popover is open; sampling stops when it closes.
- Original battery history, sleep/wake handling and bounded crash recovery.

No administrator privileges, privileged helper or third-party runtime packages are required for resource sampling.

## Build and run

Tested on macOS 26 with Apple Silicon. The build retains the upstream macOS 13 deployment target; older macOS versions have not been validated for this fork.

Install Xcode or its Command Line Tools, then:

```sh
git clone https://github.com/zyunkai127-oss/BatteryBar.git
cd BatteryBar
make build
open BatteryBar.app
```

Quit an existing BatteryBar instance before installing a replacement. Preserve a backup of the existing app. `make install` installs into `/Applications`; review [the installer](scripts/install.sh) first.

Local builds use ad hoc signing with Hardened Runtime. This fork does not currently provide a Developer ID-signed, notarized custom release. Keep macOS security protections enabled. Upstream release downloads contain the upstream UI, not these customizations.

## Measurements and limitations

- **Battery power:** upstream IOKit `AppleSmartBattery` readings and existing calculations are unchanged. Readings depend on hardware and macOS support.
- **CPU:** changes in `host_statistics(HOST_CPU_LOAD_INFO)` ticks, normalized across all CPU cores to 0–100%.
- **GPU:** utilization reported by `IOAccelerator` driver statistics. Driver keys are not a stable cross-version interface; unsupported readings display a dash.
- **System memory:** active, inactive, speculative, wired and compressed pages, less purgeable and file-backed pages, divided by physical memory. This is a usage indicator, not Memory Pressure. It has not been established as an exact match for Activity Monitor's Memory Used on every macOS release.
- **App memory:** macOS `ri_phys_footprint`, summed across readable processes attributed to the same outermost app bundle. Percentages use total physical RAM as the denominator. The five listed apps do not account for all system memory, and these grouped footprint values are not directly additive with the system memory indicator. Unreadable or unattributable processes are omitted.

The app table displays memory usage, not per-app power estimates. Missing measurements are shown as unavailable rather than fabricated zeroes.

The inherited update link still checks upstream BatteryBar releases; installing an upstream release replaces this fork's UI.

## Verification

```sh
make test       # Original tests plus resource sampling/grouping tests
make ui-test    # Light/dark snapshots, live hardware checks and sampler lifecycle checks
make verify    # App bundle and signature checks after building
```

`make ui-test` is a machine-dependent smoke test for supported Apple Silicon Macs. It briefly allocates 64 MiB to check process footprint reporting, samples live counters, and writes previews under `.build/ui-previews/`. Unsupported hardware measurements can cause its assertions to fail. Those previews are local artifacts and are not published in this repository.

The native Details interface was also checked interactively. Physical AC switching, logout/reboot and hardware power-meter calibration have not been tested.

## Attribution and license

- Original BatteryBar: [isolson/BatteryBar](https://github.com/isolson/BatteryBar), MIT. See [LICENSE](LICENSE).
- Resource sampling approaches reference [Stats](https://github.com/exelban/stats) and [wtop](https://github.com/abizer/wtop), both MIT. Pinned revisions and complete notices are in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md), which is also bundled with local builds.
