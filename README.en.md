# MyNetBatt

<p align="center">
  <a href="README.md">繁體中文</a> · <strong>English</strong>
</p>

<p align="center">
  <img src="docs/icon.png" width="128" alt="MyNetBatt app icon">
</p>

MyNetBatt is a native macOS menu bar system monitor that brings battery, network, system performance, storage, and accessories together in one interface.

> **5.3** Adds manual network speed testing (`networkQuality`), macOS thermal state, cached memory, quick actions for ranked apps with Activity Monitor and Storage Settings shortcuts, granular network status, and per-widget/per-group Standard vs. Bars menu bar styles.
>
> 5.2 added collapsible menu bar widgets, when-to-show rules, automatic layout and style switching for external displays or power, Bars style, Wi‑Fi signal icon, and popover shortcuts; 5.2.1 fixed charger readings and menu bar behavior.
>
> 5.1 redesigned the floating window and Settings. The floating window now shows GPU and comes in four styles. Settings has been reorganized, with a live preview while you adjust menu bar widgets, and the sidebar in the monitor window can be hidden.
>
> 5.0 added display details, cable checks and names, and charging power and sleep history. Menu bar widgets can be combined and arranged by dragging, each with its own popover. It also added Shortcuts app support and a new icon.
>
> 4.3 added Wi‑Fi Auto Login: when a hospital, café, or other public Wi‑Fi network drops you and asks you to tap "Agree" again, MyNetBatt does it in the background and restores the connection. You can also teach it once where to click, and it turns Wi‑Fi off and on when the connection gets stuck.
>
> 4.2 lets you see every power level your charger offers and the voltage and current your Mac actually negotiated, estimate the charging path's resistance, and check whether your display is running at its best resolution and refresh rate.
>
> 4.1 added the Ports tab and port status in the menu bar, showing what each port is carrying, how fast it's running, and what's holding it back.
>
> 4.0 was the full redesign: a completely new monitor window with an Overview page, six desktop widgets, accessory battery levels, folder sizes and large files, an English interface, and a welcome tour.
>
> Current version: 5.3 · Interface languages: Traditional Chinese, English

See the [changelog](CHANGELOG.en.md) or [GitHub Releases](https://github.com/stone5202/MyNetBatt/releases) for the changes in each version. The changelog is also available in [Traditional Chinese](CHANGELOG.md).

## Screenshots

<p align="center">
  <img src="docs/screenshots/en/overview.webp" width="90%" alt="MyNetBatt monitor window Overview page">
</p>

<p align="center">
  Monitor window: Overview
</p>

<p align="center">
  <img src="docs/screenshots/en/widget.webp" width="90%" alt="The six MyNetBatt desktop widgets">
</p>

<p align="center">
  Desktop widgets: Battery, Data Usage, App Data Usage, Storage, Wi‑Fi, Accessory Battery
</p>

<p align="center">
  <img src="docs/screenshots/en/network.webp" width="40%" alt="MyNetBatt network popover">
  &nbsp;
  <img src="docs/screenshots/en/battery.webp" width="38%" alt="MyNetBatt battery popover">
</p>

<p align="center">
  Network popover · Battery popover
</p>

<p align="center">
  <img src="docs/screenshots/en/monitor.webp" width="90%" alt="MyNetBatt Battery page with power details and the Charger & Cable card">
</p>

<p align="center">
  <img src="docs/screenshots/en/settings.webp" width="90%" alt="MyNetBatt Settings">
</p>

<p align="center">
  Battery page · Settings
</p>

<p align="center">
  <img src="docs/screenshots/en/ports.webp" width="62%" alt="MyNetBatt Ports page">
  &nbsp;
  <img src="docs/screenshots/en/ports-popover.webp" width="30%" alt="MyNetBatt Ports menu bar window">
</p>

<p align="center">
  Ports page · Ports menu bar window
</p>

<p align="center">
  <img src="docs/screenshots/en/displays.webp" width="90%" alt="MyNetBatt Ports page, Displays section">
</p>

<p align="center">
  Ports page: Displays
</p>

<p align="center">
  <img src="docs/screenshots/menubar.webp" width="45%" alt="MyNetBatt menu bar widgets: network, combined CPU, memory and storage, and battery">
</p>

<p align="center">
  <img src="docs/screenshots/en/menu-widgets.webp" width="90%" alt="MyNetBatt Settings, showing the layout, style, and when-to-show options for menu bar widgets">
</p>

<p align="center">
  Menu bar widgets: combine them freely, drag to arrange, and choose when they appear
</p>

<p align="center">
  <img src="docs/screenshots/en/cpu.webp" width="31%" alt="MyNetBatt CPU popover">
  &nbsp;
  <img src="docs/screenshots/en/memory.webp" width="31%" alt="MyNetBatt memory popover">
  &nbsp;
  <img src="docs/screenshots/en/storage.webp" width="31%" alt="MyNetBatt storage popover">
</p>

<p align="center">
  CPU popover · Memory popover · Storage popover
</p>

<p align="center">
  <img src="docs/screenshots/en/float.webp" width="90%" alt="MyNetBatt Settings showing the four floating window styles">
</p>

<p align="center">
  Floating window: four styles, and you choose what it shows
</p>

## Project status

MyNetBatt is under active development and maintenance. Its complete source code is available under the MIT License, and community bug reports, feature suggestions, and pull requests are welcome.

- Native Swift and SwiftUI macOS application
- Primarily developed and tested on Apple Silicon
- Includes an Xcode project for local builds
- Includes a Privileged Helper designed around signature validation and least privilege
- Processes and stores most monitoring data locally, with no analytics, advertising, or user-tracking SDKs

## Features

- An Overview page in the monitor window shows battery, network, system, storage, connection, and accessories at a glance
- Battery icon, percentage, real-time network speed, and traffic chart in the menu bar; six network speed styles (two lines, single line, upload only, download only, combined, speed with today's usage) and an area, mirrored, or bar traffic chart that can be widened, picked from live previews in Settings
- Six menu bar widgets (network, CPU, memory, storage, battery, and ports) that you can combine into several groups or keep separate, and drag to arrange in Settings
- Widgets can tuck behind an arrow in the menu bar or appear only when needed (offline, high CPU or memory use, storage almost full, low battery, or a port warning); the battery can also appear only on battery power
- Two widget setups that switch automatically with an external display or power, each with its own layout, style, and when-to-show settings
- Bars style: a bar shows usage, and numbers stay monochrome until usage is high; the network widget can show Wi‑Fi signal, personal hotspot, wired network, sign-in needed, or no internet
- A global keyboard shortcut for each of the six popovers
- A popover for every widget: CPU graph and top apps by CPU, memory breakdown and top apps by memory, external volumes and folder sizes; combined widgets can be switched at the top of the popover
- Battery level, charging state, health, cycle count, temperature, power, and charge duration; the 48-hour chart is coloured by power source and marks charging and on-battery periods
- While plugged in: adapter wattage, actual input power, system load, adapter voltage and current, and conversion loss
- Charger and cable diagnosis: lists every power level the charger offers (including PPS and high-power EPR levels) and the voltage and current your Mac actually negotiated, reads the cable's e-marker for its power rating and speed, and tells you when the cable is limiting charging
- Charging path resistance: estimates the resistance of the cable, connectors and charger from load changes, and how much power is lost along the path at full load
- Shows roughly when charging will finish and charts charging power over the last 3 or 24 hours
- Records the duration and battery drain of each sleep on battery (the last 60 are kept)
- Daily log of battery health and cycle count, viewable over 30 days, 90 days, 1 year, or all time with a day-by-day list
- Notifications for low battery (at several levels you choose), full charge, high battery temperature, health drop, power surge (naming the app using the most CPU), high drain during sleep, and low accessory battery, with a choice of system alert sounds
- Accessory battery for Magic Keyboard, Mouse, and Trackpad, plus AirPods (each bud and the case) and other Bluetooth devices
- macOS Low Power Mode control through a signed Privileged Helper; it can turn on automatically when the battery falls to a threshold and off again when power is connected
- Upload and download speeds, average speed, cumulative traffic, today's hourly usage, interface, local IP, gateway, DNS, and public IP details
- Wi-Fi channel, signal strength, transmit rate, and security
- Daily, weekly, monthly, and yearly network usage per app (helpers and other child processes count towards the app that owns them, and other processes can optionally be listed separately), with upload and download counted separately and a history chart; tracking can be paused
- Live list of apps currently using the network
- Wi‑Fi Auto Login: when a hospital, café, or other public Wi‑Fi network kicks you off and asks you to tap "Agree" or "OK" again, MyNetBatt presses it and restores the connection; teaching mode lets you show it once where to click, and it turns Wi‑Fi off and on when you are connected but offline. Only networks on your list and login pages you've allowed are handled, and usernames and passwords are never filled in
- Six desktop and Notification Center widgets: Battery, Data Usage, App Data Usage, Storage, Wi-Fi, and Accessory Battery, with selectable theme colors
- An always-on-top floating window in four styles (Strip, Rings, List, and Graphs) that shows any mix of network speed, battery, CPU, GPU, and memory, with a global keyboard shortcut and adjustable background opacity
- Configurable sections in the network and battery popovers
- CPU, GPU, memory (including memory pressure), swap, fan speed, and storage monitoring, with buttons to eject one or all external volumes
- Folder sizes and files of 100 MB or larger, which can be shown in Finder or moved to the Trash
- Hide the notch with a generated wallpaper that has a black top edge; the original can be restored at any time
- Ports: the transports each USB-C, MagSafe, and HDMI port is using, its actual link speed and maximum, and whether your Mac, the cable, or the device is the bottleneck; connected displays and Thunderbolt/USB4 devices, and each cable's type, speed, power rating, and manufacturer; optional technical details such as plug count, PD hard resets and short-circuit detections
- Displays: required and available bandwidth, lanes and link rate, DSC compression, selectable refresh rates, HDR, and variable refresh range for each display; when it isn't running at its best, explains whether a setting, link bandwidth, or USB data using the video lanes is holding it back
- My Cables: name your cables, keep usage dates and connection counts, and see specs, vendor, and estimated length
- Connection speed and power of external devices, and a warning when liquid is detected in a USB-C port
- Port status in the menu bar (five icon styles, optional charger input power) with an orange dot when a cable is limiting speed; notifications when ports connect or disconnect
- When plugged in, explains why the Mac isn't charging: full, on hold (charge limit or Optimized Battery Charging), or draining while on the charger
- Theme (auto, light, dark), glass style, and accent color
- Traditional Chinese and English interface, switchable in Settings, and a welcome tour on first launch
- Shortcuts app actions: get battery status and today's data usage, open the monitor window, and show or hide the floating window
- CSV and diagnostic report export
- Automatic monitoring refresh after waking from sleep
- Launch-at-login support

## Requirements

- macOS 26.5 or later
- Apple Silicon Mac (the project is currently developed and tested on `arm64`)
- Xcode 26 or later

## Building from source

1. Clone the repository:

   ```bash
   git clone https://github.com/stone5202/MyNetBatt.git
   cd MyNetBatt
   ```

2. Open the project in Xcode:

   ```bash
   open MyNetBatt/MyNetBatt.xcodeproj
   ```

3. Select your Development Team for the `MyNetBatt`, `MyNetBattPrivilegedHelper`, and `MyNetBattWidget` targets.
4. If you use your own signing identity and bundle identifier, update all of the following together:

   - `PRODUCT_BUNDLE_IDENTIFIER` and `DEVELOPMENT_TEAM` in the Xcode project
   - `MyNetBatt/MyNetBatt/PrivilegedHelperProtocol.swift`
   - `MyNetBatt/PrivilegedHelper/HelperProtocol.swift`
   - The App Group (`<Team ID>.com.stone5202.MyNetBatt`) in both `WidgetSnapshot.swift` files and both `.entitlements` files

5. Select the `MyNetBatt` scheme, then build and run.

You can also build from the command line:

```bash
xcodebuild \
  -project MyNetBatt/MyNetBatt.xcodeproj \
  -scheme MyNetBatt \
  -configuration Debug \
  -destination 'platform=macOS,arch=arm64' \
  build
```

## Privileged Helper

Changing macOS Low Power Mode requires administrator privileges. MyNetBatt uses `SMAppService` so macOS manages the helper bundled inside the app: when enabling it for the first time, allow MyNetBatt in System Settings › General › Login Items & Extensions. After that, changing Low Power Mode does not require a password. The helper is updated together with the app and leaves no extra files on the system.

When upgrading from 3.2 or earlier, the app shows an "Update Helper" button and asks for an administrator password once to remove the old installation.

The helper exposes only methods for reading and changing Low Power Mode. It does not accept arbitrary shell commands, paths, or arguments. The main app and helper mutually verify their signing identifiers and Team ID. See the [Privileged Helper documentation](docs/PRIVILEGED_HELPER_SETUP.md) for the complete design.

## Privacy and network access

- Battery history, per-app network usage, and interface preferences are stored locally in `UserDefaults`.
- MyNetBatt contains no analytics, advertising, or user-tracking SDKs.
- To display the public IP address, the app sends a request to [`https://api.ipify.org`](https://api.ipify.org); that service will naturally receive the source IP address of the request.
- Wi‑Fi Auto Login checks for internet access by contacting `http://captive.apple.com` on a timer (only when you switch networks or wake from sleep while the list is empty) and reads the public Wi‑Fi login page to submit "Agree" (opening the page locally to tap it when it can't understand the page). It never reads or fills in usernames or passwords, and its activity log stays on your Mac.
- Clicking Start Test manually runs macOS's built-in `/usr/bin/networkQuality` speed test, which generates real network traffic; it never runs automatically in the background.
- Showing the Wi-Fi network name requires Location access (a macOS requirement) and is requested only when you ask for it; MyNetBatt does not record or transmit your location.
- Storage scans read file sizes only, never file contents. The first scan of Desktop, Documents, and Downloads triggers the standard macOS access prompt.
- Other hardware and system information comes from built-in macOS APIs and command-line tools.

## Project structure

```text
MyNetBatt/
├── MyNetBatt/                 # Main SwiftUI views and system monitoring
├── PrivilegedHelper/          # Low Power Mode XPC helper
├── MyNetBattWidget/           # Desktop widget (WidgetKit extension)
└── MyNetBatt.xcodeproj/       # Xcode project
docs/
├── PRIVILEGED_HELPER_SETUP.md
└── screenshots/               # README application screenshots
```

## Roadmap

Current areas planned for continued improvement include:

- Expanding system and hardware information and improving compatibility across Apple Silicon models
- Improving network traffic and per-app/process statistics and history presentation
- Adding automated tests and build validation to make releases more reliable
- Continuing to review Privileged Helper security boundaries, signature validation, and least-privilege design
- Improving documentation, debugging information, and issue and pull-request workflows
- Evaluating open-source development workflows that use AI to assist code analysis, testing, documentation, and maintenance

The roadmap may change based on macOS updates, user feedback, and development progress. Feature suggestions are welcome through GitHub issues.

## Contributing

Issues and pull requests are welcome. Before submitting a change, please make sure that:

- The project builds successfully with the current `MyNetBatt` scheme
- `xcuserdata`, `.DS_Store`, DerivedData, and other local artifacts are not committed
- Changes to helper identifiers or signing requirements are applied consistently to the main app, helper, and documentation

## License

This project is available under the [MIT License](LICENSE).
