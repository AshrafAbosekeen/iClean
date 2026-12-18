# iClean

![iClean Promotional Banner](assets/iclean-banner.jpg)

**iClean** is a fast, native **Swift 6 + SwiftUI** macOS performance monitor and system optimizer built to keep your Mac running at peak efficiency without background bloat, ads, or subscriptions. Using direct Mach, `libproc`, and `IOKit` APIs, iClean tracks real-time CPU load, memory and swap pressure, SSD capacity, thermal throttling, and battery health—translating raw telemetry into a clear `0–100` Health Score and plain-English recommendations. From the lightweight Menu Bar popover or full Dashboard, you can spot runaway processes, reclaim gigabytes of regenerable app and developer caches, hunt down oversized files, audit startup agents, and uninstall apps along with their leftover files.

**[Download v1.1.0 (.dmg / .pkg)](https://github.com/AshrafAbosekeen/iClean/releases/tag/v1.1.0)**

## Features
- **Menu Bar Live Telemetry:** Real-time Health Score, CPU %, Memory & Swap pressure, Disk free space, Thermal & Battery state, and top 3 processes.
- **Smart Scan & Visual Storage Breakdown:** Animated `0–100` Health Score ring, one-click **Smart Optimize**, segmented SSD storage bar, and plain-English insights.
- **Dashboard Window (`Smart Scan`, `Performance`, `Processes`, `Safe Cleaner`, `Large Files`, `Apps & Startup`, `Settings`):**
  - Live CPU & Memory history chart (`SwiftUI Charts`).
  - Searchable user process inspector with **Quit / Force Quit** and a built-in protected-apps allowlist.
  - **Safe Disk Cleaner** for `~/.Trash`, `~/Library/Logs`, `~/Library/Caches` (excluding critical system caches), Xcode `DerivedData`, and Homebrew/npm/pip/CocoaPods caches.
  - **Large File Finder** (`50 MB+` / `100 MB+` / `500 MB+`) across `Downloads`, `Desktop`, `Documents`, and `Movies`.
  - **App Uninstaller & Startup Agents Viewer** to remove apps with their `~/Library` leftovers and inspect `LaunchAgents`.
  - **Smart Alerts & Safe Auto-Clean:** Native macOS notifications for sustained high CPU, critical memory pressure, low disk space, and thermal throttling, plus optional daily/low-disk safe auto-clean and **Launch at Login**.

## Build, Test & Run
```bash
# Run unit tests
swift test

# Build iClean.app bundle
chmod +x scripts/build_app.sh
./scripts/build_app.sh

# Launch the app
open build/iClean.app
```

## License
Copyright © 2026 Ashraf Abosekeen. All rights reserved. See [LICENSE](LICENSE).

