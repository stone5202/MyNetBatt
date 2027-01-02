# Changelog

[繁體中文](CHANGELOG.md) · [**English**](CHANGELOG.en.md)

This document summarizes the major changes in each MyNetBatt release. Versions before 3.0 were uploaded by replacing earlier copies, so their original per-version Git history can no longer be fully recovered. Changes from 1.0 through 2.x are therefore consolidated from the source code that can still be verified, without attributing uncertain details to individual releases.

## [5.3] - 2027-01-02

Adds manual network speed testing, macOS thermal state, cached memory reporting, quick actions for ranked apps, and per-widget/per-group Standard vs. Bars menu bar styles.

### New features

- Manual network speed test: Run macOS's built-in `networkQuality` on demand from the network popover details (`⋯`) or Network dashboard page to measure download/upload speeds and responsiveness (RPM). Saves the last result and timestamp, supports canceling mid-test, and never runs automatically in the background.
- System thermal state: Shows macOS thermal state (Normal / Fair / Serious / Critical) in the CPU popover (combined with fan speed) and System page, including on fanless Macs.
- Quick actions for top apps & Activity Monitor shortcut: CPU, Memory, and Network rankings (active traffic and data usage) now offer Show App, Reveal in Finder, and gentle Quit App actions for user-facing apps, plus a permission-free Open Activity Monitor button.
- Memory cached files: Displays reclaimable cached file memory in the Memory popover and System page without double-counting used memory.
- Storage Settings shortcut: Added a quick button in the Storage popover and Storage page to open macOS System Settings › Storage.
- Granular network status: The network popover and Network page now distinguish Connected, Sign-In Required, Connected (No Internet), and Disconnected in real time.

### Improvements

- Per-widget and per-group menu bar styles: Choose Standard or Bars style individually for each widget or per merged group in Settings › Menu Bar › Style or via the preview bar context menu. Separate mixed configurations are preserved across external display / power auto-switching, and the style description is tucked into the top-right `?` help button.

## [5.2.1] - 2027-01-01

- Fixed a spurious 4,295 W charger reading and cable warning that could appear when both a powered display and a charger were connected.
- Fixed an issue where a widget reappearing in the menu bar could change the saved order.
- Pressing several popover shortcuts in quick succession now opens only the last widget. Press the same shortcut again while the widget is appearing to cancel.
- If macOS cannot display a popover, MyNetBatt opens the corresponding page in the monitor window and releases the temporary menu bar item.
- Fixed an issue where the network widget could remain visible after signing in to a network with the Wi‑Fi icon disabled or the network page open.

## [5.2] - 2027-01-01

Menu bar widgets can now tuck behind an arrow, appear only when something needs your attention, and switch to a second setup with an external display or power. All of these are off by default, so your menu bar looks the same after updating.

### New features

- Collapse: Tuck away widgets you don't check often. An arrow appears in the menu bar; click it to show them and click again to hide them.
- When to Show: Widgets can appear only when needed, such as when you're offline, CPU or memory use is high, storage is almost full, the battery is low, or a port has a warning. The battery can also appear only while you're on battery power.
- Switch Layouts: Change to a second set of widgets when an external display or power is connected. Each setup keeps its own layout, style, and when-to-show settings. While you edit the other setup in Settings, the menu bar previews it.
- Bars style: The bar to the left of each widget shows usage. Numbers stay monochrome and turn orange or red only when usage is high.
- Wi‑Fi signal icon: The network widget can show signal strength, and also tells you when you're on a personal hotspot or wired network, need to sign in, or have no internet.
- Popover shortcuts: Set a keyboard shortcut for each of the network, CPU, memory, storage, battery, and ports popovers. If a widget isn't in the menu bar, its page in the monitor window opens instead.

## [5.1.3] - 2027-01-01

### Security

- Wi‑Fi Auto Login now agrees automatically only on login pages you've allowed. When it meets a new one (for example, in another part of a hospital), it asks you first and remembers your choice.
- Login pages with an invalid security certificate are no longer accepted automatically. If a login page uses a self-signed certificate, click "Continue Anyway" once in the login window. You'll be asked again if the certificate changes.
- While signing in from the background, the page can't move to websites you haven't allowed.

### Fixes

- Two Wi‑Fi networks with different names but the same login page were treated as one, so the second couldn't be added to the list.
- Teaching Wi‑Fi Auto Login could save the steps to the wrong network. You can now teach only the network you're connected to, and switching Wi‑Fi partway cancels it.
- In a combined menu bar item, the network, battery, and port widgets were larger than CPU and memory.
- CPU and storage colors didn't always match the number shown, such as 60% without the color change.
- Longer network speeds were cut off with "…".

## [5.1.2] - 2026-12-30

### Fixes

- The green level in the menu bar battery icon sat slightly too high instead of being centered in the outline.
- With "Use System-Sized Battery Icon" turned off, the outline turned green and the inside turned black. The large icon on the Battery page had the same problem.
- At very low charge, the icon showed more battery than was actually left.

### Improvements

- The smaller battery icon now shows the exact percentage instead of moving in steps.
- VoiceOver reads the battery level and power status even when only the battery icon is shown.

## [5.1.1] - 2026-12-30

### Fixes

- Clicking any widget in a combined menu bar item always opened the same popover. Each widget now opens its own, and clicking another one while a popover is open switches to it.

### Improvements

- The CPU, memory, and storage widgets take up less room in the menu bar when shown on their own, with less empty space on each side.

## [5.1] - 2026-12-24

The floating window gains GPU and four styles, and Settings has been redesigned.

### New features

- The floating window now shows GPU and comes in four styles: Strip, Rings, List, and Graphs. Pick one from the thumbnails in Settings, and choose individually whether to show network speed, battery, CPU, GPU, and memory.
- The sidebar in the monitor window can be hidden with the button at the top left, giving the content more room.

### Improvements

- Settings has been redesigned. Its categories are now listed in the sidebar in three groups: App, Where It Shows, and Features. Click Back to Monitor to return to the page you were on.
- Everything about menu bar widgets, from arrangement to style, is now in Settings › Menu Bar, with a preview at the top that updates as you make changes.
- Help text has moved behind the question mark button next to each title, leaving only status and warnings on the page.
- Items from the old Advanced section have moved: export and reset are under Data, and keyboard shortcuts are under General. Your existing settings are kept.

## [5.0.1] - 2026-12-24

### Improvements

- The network, battery, CPU, memory, and storage popovers have a simpler footer. The On switch and the gear button are gone, leaving Quit and Open in Dashboard. To hide a widget, go to Settings › Menu Bar Widgets and drag it to Hidden.

## [5.0] - 2026-12-23

Know your displays and cables. This release adds display details, cable checks and names, and charging power and sleep history. Menu bar widgets can be combined any way you like, each with its own popover, and there is a new icon.

### New features

- Displays: a new Displays section on the Ports page shows one card per display with its current mode, required and available bandwidth, lanes and link rate, DSC compression, selectable refresh rates, HDR, variable refresh range, manufacturer, and year. It also tells you when a higher refresh rate is available.
- Cables: compare the speeds of the Mac port, the cable, the device, and the actual connection to see which one is the limit. The new My Cables section lets you name cables and keeps first and last use, connection count, specs, vendor, and estimated length. Cables without an identification chip can't be recorded, and cables of the same model count as one.
- Menu bar widgets: network, CPU, memory, storage, battery, and ports. Combine them into as many groups as you like or keep them separate, and drag to arrange them in Settings. Click a widget to open its popover; for combined widgets, you can also switch between them at the top of the popover.
- CPU, memory, and storage now have their own popovers, with a CPU graph, memory breakdown and pressure, the apps using the most, external volumes you can eject, and folder sizes.
- External devices now show their connection speed and power.
- Liquid warning: MyNetBatt shows a warning and sends a notification when liquid is detected in a USB‑C port.
- While charging, see roughly when the battery will be full. The Battery page adds a charging power chart for the last 3 or 24 hours.
- Sleep battery use now keeps the last 60 records instead of only the most recent one.
- The System page shows fan speed on Macs with fans.
- The Shortcuts app can get battery status and today's data usage, open a specific page of the monitor window, and show or hide the floating window.
- Settings › Advanced can export CSV files and a diagnostic report. The report leaves out IP and MAC addresses, serial numbers, your user name, and your computer name.
- A new app icon with light and dark versions that follow your system icon style.

### Improvements

- The menu bar popovers have been redesigned with one shared layout. They size themselves to their content, keep the main buttons at the bottom, and open the matching page of the monitor window.
- The battery popover adds charging status, charger wattage, power in, and system power. Menu bar icon settings moved to the button next to the title.
- The network popover shows upload and download side by side and storage on a single line, so it fits on a MacBook's built-in display without scrolling.
- The "speed with CPU" and "speed with memory" network styles are replaced by combined widgets. If you used one, it is converted to the same combination when you upgrade.
- The Ports page is split into Ports, Displays, and My Cables. Ports that aren't in use are collapsed into one line.

### Fixes

- The list of external USB devices was empty on macOS 27.3.
- External volumes formatted as ExFAT were always shown as full.
- Eject All reported a failure even though it worked when one disk had several partitions, and a disk that was in use showed only an error code.
- An invisible gap was left in the menu bar when both the traffic graph and speed, or both the battery icon and percentage, were turned off.
- Displays connected through Thunderbolt could be described as having enough bandwidth when they didn't.
- The cable was blamed for limiting the speed when the cable and the device had the same maximum.
- The Battery page warned that charging may be slower even when the battery was full or charging was on hold.
- After moving the charger to another port, its power levels and the negotiated voltage and current could disappear.
- After moving to a new Mac, battery health notifications still used the old computer's lowest value as the baseline.
- High temperature and unusual power use that began while those notifications were turned off were not reported after turning them back on.
- The ports popover and the Wi‑Fi login window ignored the appearance setting.
- Some messages from the Low Power Mode helper were still in Chinese in the English interface.
- Icon colors in the battery popover can now be selected with the keyboard, and icon buttons have accessibility names.

## [4.3.2] - 2026-12-03

### Fixes

- More accurate display resolution and refresh rate on the Ports page: some displays (such as the LG UltraFine 5K2K) report a first mode that isn't their native resolution, so a 5120×2160 · 120 Hz display used to appear as 3440×1440 · 60 Hz. MyNetBatt now uses the native resolution macOS identifies.

### Improvements

- The Wi‑Fi Auto Login network list and log on the Network page of the Monitor Center now use the same card style as the rest of the window: one row per network with the on/off switch, teaching, and more options on the right; the log can be collapsed, and successes and items needing attention have their own icons.

## [4.3.1] - 2026-11-26

### Fixes

- Auto Login now works when a public Wi‑Fi network kicks you off and macOS opens its own login window. Previously MyNetBatt could not reach the login page in this situation, so it never tapped "Agree". It now reads the login page directly over Wi‑Fi and submits the agreement, falling back to the web page only when it can't understand the page, so you are usually back online within a second or two.
- Networks that use a proxy server are no longer mistaken for having no internet.
- Auto Login only presses "Agree" or "OK" buttons and never presses "Decline" or paid-plan options.

### New features

- After signing in, MyNetBatt closes the login window macOS opened. You can turn this off in Settings.
- When the same Wi‑Fi network sends you to different login pages in different areas, all of them are remembered under one network; you can see them in the network list and forget any of them.

### Improvements

- Auto Login in the network popover header is now a shield button whose symbol and color show the current status. Click it for details and the on/off switch; when something needs your attention, a one-line notice with an action button appears at the top of the popover.

## [4.3] - 2026-11-25

Kicked off public Wi‑Fi? MyNetBatt signs you back in. New Wi‑Fi Auto Login: when a hospital, café, or other public Wi‑Fi network drops you and asks you to tap "Agree" again, MyNetBatt does it in the background and restores the connection.

### New features

- Wi‑Fi Auto Login: add the public Wi‑Fi networks you use to the list. When one of them kicks you off and shows its login page asking you to tap "Agree" or "OK" again, MyNetBatt presses it in the background and gets you back online, with an optional notification. Only networks on your list are handled; if a login page asks for a username or password, MyNetBatt never fills it in and notifies you to sign in yourself.
- Teaching mode: if a login page is unusual and the button can't be found automatically, show MyNetBatt once where to click on the login page, and it will repeat those steps next time.
- Automatic reconnect: when you are connected to a Wi‑Fi network on your list but there is still no internet, MyNetBatt turns Wi‑Fi off and on again.
- The network popover header now has an Auto Login switch next to the Wi‑Fi name. Click it to see the current status, open the login page, or add the current network to the list; a small red dot appears when something needs your attention. The network list, teaching mode, and log are on the Network page of the monitor window; check frequency and notifications are in Settings › General. When the list is empty, MyNetBatt does not check the network on a timer.

### Fixes

- Displays used in portrait orientation (rotated 90° or 270°) are no longer reported as not running at their native resolution.
- Two accessories with the same name (such as two mice of the same model) now get their own low-battery notifications instead of overriding each other, and the desktop widget shows them separately.
- Charge path resistance: the first reading taken right after MyNetBatt launches is no longer counted towards the charge path; collection starts with the next update.

## [4.2.1] - 2026-10-25

### Fixes

- Bluetooth accessory battery levels are back: starting with macOS 27, the system no longer reports the battery of third-party Bluetooth mice and keyboards (such as Logitech) through the channels MyNetBatt used, so the Devices page could be empty. MyNetBatt now reads the system's accessory power sources, and AirPods show left, right and case levels directly.
- Earbud levels are no longer hidden behind an outdated overall level, which could also suppress the low-battery notification.
- Two accessories with the same name (for example two identical mice) are now listed separately, with "(2)" added to the second one, instead of being merged so that one of them disappears.
- Charging path resistance: when the charger renegotiates or is replaced, a reading the system took just before the change is no longer counted toward the new charging path. Collection now starts about a minute later after switching chargers.

## [4.2] - 2026-10-19

A closer look at charging and displays. See every power level your charger offers and what your Mac actually negotiated, estimate the charging path's resistance, and check whether your display is running at its best.

### New

- Full charger power levels: Charger Profiles on the Battery page now lists every USB‑PD level the charger offers, including adjustable PPS and high-power EPR levels at 28 V and above, and marks the voltage and current your Mac actually negotiated (for example 20 V × 4.7 A, 94 W). You're told when the charger can't supply as much as your Mac wants. The Ports menu bar window and technical details also show the negotiated power.
- Display diagnosis: on the Ports tab and in the Ports menu bar window, each display shows whether it's running at its best resolution and refresh rate. If not, it explains whether you can switch in System Settings, the link lacks bandwidth, or USB 3 data is using the video lanes. Technical details show the bandwidth the best mode needs and what the link provides.
- Charging path resistance: estimates the resistance of the cable, both connectors and the charger from load changes, and how much power is lost along the path at full load. macOS updates input voltage and current about once a minute, so a figure appears after a few minutes with varying load.
- PD health counters: technical details on the Ports tab now include PD hard resets, short-circuit detections, controller communication errors and role swap failures.

### Changes

- When several ports are in use, the powering port is identified from the actual negotiation; when that can't be determined, MyNetBatt no longer guesses.
- Charger information updates right away when the charger renegotiates or changes what it can supply without being unplugged (for example, when a phone is plugged into another port of a multi-port charger).
- Text in the Ports menu bar window now wraps whole phrases instead of breaking numbers or labels in the middle.

## [4.1] - 2026-10-19

Ports and cables at a glance. A new Ports tab and port status in the menu bar show what each port is carrying, how fast it's running, and what's holding it back.

### New

- Ports tab: the monitor window has a new Ports tab listing the transports each port is using (Thunderbolt / USB4, USB 3, USB 2, video), its actual link speed and the port's maximum, and whether your Mac, the cable or the device is the bottleneck. It also shows the displays driven through each port and their link rate. The Thunderbolt / USB4 Devices and Ports & Cables cards have moved here from the System page.
- Port status in the menu bar: add a port icon to the menu bar (five styles). One click shows the ports in use, cable ratings and charging status; it can show the charger's input power next to the icon, and an orange dot appears when a cable is limiting speed. Turn it on in Settings › Menu Bar › Ports.
- Why it's not charging: when plugged in, the Battery page tells you whether it's charging, full, on hold (charge limit reached or Optimized Battery Charging holding off on 100%), or still draining while on the charger.
- Port notifications: when you plug in a device or cable you're told its link speed and cable rating, with an alert if the cable is limiting speed; unplugging is reported too. Turn it on in Settings › Notifications › Ports.
- Technical details: the Ports tab can show supported transports, plug count, connection count, overcurrent count and the cable's ID, and can hide unused ports.

### Changes

- The System page no longer lists Thunderbolt devices and ports; find them in the Ports tab.
- Port information updates right away when a display (including HDMI) is connected or removed.

## [4.0] - 2026-10-18

A new look, redesigned from the ground up. Every part of the monitor window, from the sidebar to each page, has been redesigned, with a new Overview page, six desktop widgets and an English interface, while keeping the glass look.

### Redesign

- A brand-new monitor window: the new Overview page brings battery, network, system, storage, connection and accessories together, and each tile jumps to its page. The sidebar uses System Settings–style colored icons, every page has a consistent header, panels and value cards, and the window can be resized.
- Settings are now grouped into General, Menu Bar, Windows, Notifications and Advanced.
- Welcome tour on first launch: introduces the main features, lets you pick menu bar items, and sets up notifications, the Wi‑Fi name and Open at Login in one place. Updating from an earlier version shows What’s New instead.
- About page: version, privacy notes (data stays on this Mac; the only outgoing connection is the public IP lookup) and support links.
- English interface: the whole app and its widgets are available in English. Choose System, Traditional Chinese or English in Settings › General › Language.
- New app icon: it keeps the white plate, green battery and red line, now at the standard macOS icon size.

### New features

- Six desktop widgets: Battery, Data Usage (today by hour and the last 7 days), App Data Usage, Storage (disks and the largest folders), Wi‑Fi (network name, signal and IP addresses) and Accessory Battery. Right-click a widget › Edit to change its theme color; the Data Usage widget can also show upload or download only. Widgets show when their data was last updated if it goes stale.
- Accessory battery: a new Accessories page shows the battery of Magic Keyboard, Mouse and Trackpad, AirPods (left, right and case) and other Bluetooth devices. The battery popover lists them too, and you can be notified when one drops below 10%.
- Folder sizes and large files: a new Storage page measures common folders (add your own), lists files of 100 MB or larger, and can show them in Finder or move them to the Trash. Folders that can’t be read are marked. Only file sizes are read, never contents.
- Eject all external disks with one click.
- Charger and cable diagnosis: while plugged in, the Battery page tells you whether the charger or the cable is the bottleneck, lists every voltage and current profile the charger offers with the one in use highlighted, and reads the cable’s e-marker for its power rating and speed.
- Ports and cables: the System page lists what is connected to each USB-C and MagSafe port, and each cable’s type, speed, power rating and manufacturer.
- Hide the notch: creates and applies a wallpaper with a black top edge so the notch blends into the menu bar. The original wallpaper is remembered and can be restored at any time.
- The menu bar traffic graph can be an area, mirrored or bar chart and can be widened to show a longer period. Two new speed styles: Speed + CPU and Speed + Memory.
- Low battery notifications can fire at several levels (50% to 5%), and the alert sound can be chosen from the system sounds with a preview.

### Improvements

- The network popover is now as tall as the battery popover.
- The System page shows CPU, GPU and memory load first; the disk list moved to the new Storage page.
- Charts: speed, CPU, GPU and health lines are smoothed and bars have a gradient; usage bars throughout the app share one capsule style.

## [3.9.1] - 2026-10-08

### Fixes

- The desktop and Notification Center widgets no longer go blank after updating the app: when the previous version's widget process was still running, the system refused to refresh the widget. MyNetBatt now makes the widget reload with the new version the first time it launches after an update.

## [3.9] - 2026-10-08

### New features

- Desktop widget: a Battery widget for the desktop or Notification Center, in small and medium sizes. The small widget shows battery level, charging state, time remaining, and health; the medium widget adds the last 24 hours of battery level plus cycle count, temperature, and power. Battery level and charging state keep updating even when MyNetBatt is not running.
- Low Power Mode automation: turns Low Power Mode on when running on battery and the level falls to a threshold (10–80%, 20% by default), and off again when power is connected. It only turns off Low Power Mode that it turned on itself; a mode you enabled manually is left alone. The helper must be enabled first.
- Power supply details: while plugged in, the battery tab of the monitor window shows the adapter wattage, actual input power, and system load, along with the adapter voltage, current, and conversion loss.
- Sleep drain record: after sleeping on battery for more than 10 minutes, the battery tab shows how long the last sleep lasted, the level before and after, and the drain per hour.
- Four new notifications: high battery temperature (40°C and above), battery health drop, power surge (discharge power above a threshold for a full minute on battery, naming the app using the most CPU; the threshold is adjustable, 15 W by default), and high drain during sleep.

### Improvements

- The battery level chart in the monitor window now uses the same chart as the battery popover: coloured by power source, with charging and on-battery periods and a time axis.
- The low battery threshold moves to the Notifications section of the settings, next to the low battery notification switch; threshold values are now right-aligned.
- Battery data is read less often when neither the battery popover nor the battery tab of the monitor window is open, to save power; plugging in or unplugging still shows in the menu bar right away.

## [3.8.1] - 2026-10-07

### Fixes

- In the dark theme, with the glass frost slider at its clearest, the monitor window no longer turns mid-grey over bright content: a darker tint is kept at the clear end so white text stays readable. The default position looks the same as before.

## [3.8] - 2026-10-07

### New features

- The glass style gains a frost slider: it adjusts how frosted the monitor window looks, clearer to the left and more frosted to the right. Content behind the window always stays blurred and never shows through sharply. The popovers also become more frosted as the slider goes up.
- The glass style setting now has a preview, so the effect of the switch and the slider is visible right away.

### Improvements

- The appearance settings follow the layout of macOS System Settings: the three appearance thumbnails are redrawn and aligned to the right, the accent colour moves to a new Theme section where the selected colour gets a ring and shows its name, and the battery icon colour uses the same swatches.
- Switches on the Settings tab are now small, right-aligned switches, and the check mark for the network speed style is larger so it lines up with the other controls.
- Text in the six info cards of the battery popover is centred, with the icons kept on the left.

### Fixes

- With the temperature unit set to °F, the labels at both ends of the temperature bar in the battery popover are converted as well (77–113°F), and the bar keeps the same length in either unit.
- On Macs that support High Power Mode, toggling Low Power Mode no longer asks to repair the helper every time: the power setting has a different name on these Macs, so the helper changed the mode but could not read it back and reported a failure. Both names are now recognised and the state reported by the system is used.
- When the helper responds but the change fails, the Repair Helper button, which could not help in that case, is no longer shown.
- When the app is opened directly from the Downloads folder or a disk image, enabling the helper first asks you to move the app to the Applications folder, so the helper is not registered at a temporary path where it cannot be found later.

## [3.7.3] - 2026-10-05

### Fixes

- With the glass style on, content scrolled up in the monitor window no longer overlaps the window title.
- With the glass style on, the monitor window's background gets a tint so headings outside the cards and the text on the Settings tab are easier to read, most noticeably in the dark theme; all four tabs share the same background.
- Cards in the monitor window use a translucent fill, and glass cards are kept to the popovers: glass cards made the system brighten the whole page behind them, so tabs with cards looked paler than the Settings tab.
- The monitor window now opens centred on the screen every time: it used to be centred before its content was laid out, which pushed it towards the bottom right or partly off screen, and that position was then restored on every open.

## [3.7.2] - 2026-10-05

### Improvements

- The glass style now also applies to the monitor window: the window becomes translucent, the cards on the network and system pages and the info boxes on the battery page use the glass material, and the settings form sits directly on the glass. Toggling the option takes effect immediately.

## [3.7.1] - 2026-10-05

### New features

- New "glass style" appearance option: the network and battery popovers, their cards, and the float window use the system glass material. It works with the light, dark, and auto themes and is off by default.
- The theme is now picked from light, dark, and auto thumbnails in Settings.

### Improvements

- The float window's opacity now only affects its background, so text and icons stay fully opaque; the range is widened to 0%–100%.

## [3.7] - 2026-10-05

### New features

- The network popover shows today's upload and download usage per hour, and the live speed rows also show the average speed.
- The battery popover's 48-hour chart is now drawn in 30-minute bars coloured by power source, with a timeline of charging and on-battery periods and the duration and level change of the current one.
- Battery temperature is shown on a 25–45°C scale.
- The menu bar speed style is picked from live previews, with three new styles: combined upload and download, single-line upload and download, and speed with today's usage.
- The battery health log can be viewed over 30 days, 90 days, 1 year, or all time, with a day-by-day list of health, cycle count, and their changes.
- Data usage is attributed to apps: traffic from helpers and other child processes counts towards the app that owns them, and apps keep their icon when they are not running. Settings offers "apps only" (everything else is combined into "other processes") or "apps and processes".

### Fixes and improvements

- Switches and progress bars in the popovers are no longer drawn in grey until the popover is clicked.
- Two-line speeds in the narrow menu bar layout shrink to fit instead of being truncated.
- The cumulative totals in the network popover, which duplicated the live speed rows, are replaced by today's usage.

### Notes

- Hourly usage and power-source data are recorded from this version on: the hourly chart only has data from after the update on the first day, and older samples in the 48-hour chart are shown in grey.
- Usage recorded before the update is stored by process name, so most of it appears under "other processes" in the apps-only view.

## [3.6] - 2026-10-04

### New features

- Battery health log: health and cycle count are recorded once a day and charted on the battery page, kept for up to two years.
- Optional CPU, memory, and storage usage items in the menu bar (icon on the left, value on the right) that open the System page when clicked; off by default.
- Choose which sections the network and battery popovers show from the Settings tab.
- App data usage tracking can be paused; live network speeds are still shown while paused.
- Cumulative upload and download totals can be reset and count from zero until the next restart.

### Improvements

- The battery page now scrolls.
- The gear button in the popovers opens the Settings tab directly.
- The cancel button in reset confirmation dialogs is now shown in Chinese.

## [3.5.1] - 2026-10-04

### Fixes and improvements

- App names in the network popover's active network list are no longer truncated, and the empty space below the list is reduced.
- Updated the README screenshots.

## [3.5] - 2026-10-04

### New features

- Added a Settings tab to the main window for menu bar, float window, shortcut, notification, and data-reset options; the existing switches on each page and popover remain.
- Float window: always on top and draggable, showing network speed, battery level, CPU, and memory, with adjustable size, opacity, background blur, border, and shadow.
- Global shortcuts for showing or hiding the float window and opening the main window.
- Battery notifications for low battery and fully charged, with an optional sound.
- Wi-Fi details: channel, signal strength, transmit rate, security, and MAC address. Showing the network name requires Location access, which is requested only when you click "Show Wi-Fi name".
- Copy buttons next to the local IP, public IP, and MAC address.
- Live list of apps currently using the network, with their upload and download speeds.
- External volumes can be ejected from the storage list.
- The memory card now shows memory pressure.
- Shows the start and end level and the duration of the current or last charge.

### Menu bar and appearance

- Menu bar network speed can show upload and download, upload only, or download only, with optional arrows and a wide or compact width.
- The battery icon now matches the size of the system battery icon and fills continuously with the actual percentage; the previous smaller icon is still available in Settings.
- Added a theme option (auto, light, dark) and an accent color.

### Data usage

- Added month and year periods: daily detail is kept for 31 days, plus monthly totals for 12 months.
- Upload and download are recorded separately per app; records from before the upgrade only have a total and are shown as unclassified.
- A history chart is shown for the week, month, and year periods.
- Data usage and battery history can be reset from the Settings tab.

## [3.4] - 2026-10-02

### Performance and power usage

- Cut background CPU usage by about another 70% (90-second average on a fresh launch with no windows open: 4.22% to 1.24%).
- The network and battery popovers now build their views when opened and release them when closed, so charts no longer re-render in the background.
- Adopted Swift Observation: each view re-renders only when the data it uses changes, so the menu bar no longer redraws for unrelated updates, and unchanged samples no longer trigger redraws.
- CPU usage is now calculated from the previous sample instead of waiting 150 ms each time, and reflects the full 2-second interval.
- Disk capacity is refreshed every 30 seconds and immediately when a disk is mounted or ejected.
- Network details are refreshed when the network changes instead of running several system commands every 30 seconds.
- The 48-hour battery history is saved at most every 10 minutes and when the app quits.

## [3.3.1] - 2026-10-02

### Fixes and improvements

- The battery icon now always shows a bolt while external power is connected; it no longer disappears when the battery is full or macOS pauses charging.
- Per-app network usage is now sampled every 2 seconds only while the network popover or network page is open, and every 60 seconds otherwise, further reducing power usage. Daily and weekly totals continue to accumulate.
- Prevented duplicate instances: if MyNetBatt is already running, a newly launched copy quits automatically instead of adding a second set of menu bar items.

## [3.3] - 2026-10-02

### Privileged Helper and security

- The Low Power Mode helper is now managed by macOS ServiceManagement (`SMAppService`). The helper ships inside the app and updates with it; it is no longer copied to `/Library`, and the AppleScript installation flow is gone.
- When enabling it for the first time, allow MyNetBatt in System Settings › General › Login Items & Extensions. After that, changing Low Power Mode does not require a password.
- Hardened Runtime is now enabled for the main app, matching the helper's code signing design and meeting notarization requirements.
- Added a helper version check: if an older helper is still running after an app update, it is replaced automatically. The helper exits after 60 seconds of inactivity.

### Fixes and improvements

- If the helper cannot be started, the app now registers it again and retries automatically, showing progress while it works.
- Administrator authorization for removing the old helper now runs in the background, so the interface no longer freezes while waiting for the password.
- Low Power Mode state now follows system notifications instead of polling every second.
- Helper registration, repair, and toggle results are written to the unified log for easier troubleshooting.
- Removed iOS/visionOS settings left over from the Xcode template; the app and helper now both require macOS 26.5.

### Upgrade notes

- When upgrading from 3.2 or earlier, click "Update Helper" on the Battery page and enter an administrator password once to remove the old installation, then allow MyNetBatt in System Settings.

## [3.2] - 2026-10-02

### Performance and power usage

- Greatly reduced MyNetBatt's own power usage: background CPU usage dropped from about 24% to about 4%, and memory from about 82 MB to about 31 MB.
- The main window is now created when opened and released when closed, so the 48-hour battery chart no longer re-renders in the background.
- CPU model, memory, swap, GPU, battery, and network counters are now read directly through system APIs, cutting spawned helper processes from about 400 to about 45 per minute.
- Thunderbolt/USB devices now refresh when a device is connected or disconnected instead of being fully rescanned every 10 seconds.
- The public IP is now refreshed only when the network changes or on manual refresh; battery health is refreshed every 10 minutes.
- Slow sampling rounds no longer overlap, and per-app network usage history is written less often.

### Fixes and improvements

- Battery health now consistently uses the Maximum Capacity reported by macOS, matching System Settings.
- Per-app network usage history now always uses Gregorian date keys, so switching the system calendar no longer deletes or strands old records.
- A slow helper start on the first Low Power Mode toggle is no longer reported as "not responding".
- The Launch at Login switch now reverts to the actual state when registration fails.
- Fixed a command execution pattern in the Privileged Helper that could hang, and a system resource leak during long-running sessions.

## [3.1] - 2026-09-21

### Added

- Added a configurable low-battery warning threshold from 5% to 50% in 5% increments, with a default of 20%.
- The menu bar, battery popover, and battery details now turn red when the Mac is unplugged and the battery falls below the selected threshold.
- The warning threshold is stored locally and restored automatically on the next launch.

### Fixes and improvements

- Ignore incorrect 0% battery samples produced while macOS is waking or battery data is temporarily unavailable, preventing distorted history charts.
- Automatically remove invalid 0% samples previously saved by older builds.
- Refined the warning controls to keep the battery popover compact and easier to read.

## [3.0] - 2026-09-16

Version 3.0 is a major architecture and feature update that turns the monitoring features accumulated in earlier releases into a more complete and maintainable native macOS menu bar utility.

### Battery and power

- Expanded battery telemetry with charge level, charging state, health, cycle count, temperature, power, and historical trends in one place.
- Added storage and charting for up to 48 hours of battery history.
- Added support for reading and switching macOS Low Power Mode.
- Introduced a signed Privileged Helper and XPC communication flow. Administrator approval is required during installation or repair, but not for everyday Low Power Mode switching afterward.
- Added helper status checks, stale-installation detection, and a self-service repair interface, with signing identifier and Team ID validation between the app and helper.

### Network monitoring

- Added real-time upload and download speeds, traffic charts, active interface details, local IP address, gateway, DNS, and public IP address.
- Added daily and weekly network usage statistics and sorting for individual apps and processes.
- Improved traffic baseline calculations and data refreshes when network interfaces change.

### System and device information

- Added CPU, GPU, memory, swap, and storage monitoring.
- Added Mac model, processor, and graphics information.
- Added organized details for Thunderbolt, USB4, and USB devices.
- Monitoring baselines are now reset and system data is refreshed in stages after waking from sleep.

### Interface and architecture

- Redesigned the battery and network popovers and introduced a sidebar-based monitoring center.
- Added independent controls for the menu bar battery icon, percentage, network speed, and traffic chart.
- Added launch-at-login support and local persistence for display preferences and monitoring history.
- Split the original single-file implementation into separate views, models, collectors, and helper modules for easier maintenance and future expansion.

## [1.0–2.x] - Consolidated early release history

MyNetBatt established its core monitoring experience in version 1.0. Later 1.x and 2.x updates were uploaded by replacing earlier versions, so the verifiable changes from this period are consolidated below:

- Created a native SwiftUI macOS menu bar app with a Traditional Chinese interface.
- Added menu bar battery icon and percentage displays, real-time network speed, and a compact traffic graph.
- Added quick battery and network popovers, along with detailed pages for battery, network, and system performance.
- Added essential battery information and trends, network interface and traffic data, and system information including CPU, memory, swap, and storage usage.
- Added visibility controls for individual monitoring modules, persistent preferences, and launch-at-login support.

[3.4]: https://github.com/stone5202/MyNetBatt/releases/tag/v3.4
[3.3.1]: https://github.com/stone5202/MyNetBatt/releases/tag/v3.3.1
[3.3]: https://github.com/stone5202/MyNetBatt/releases/tag/v3.3
[3.2]: https://github.com/stone5202/MyNetBatt/releases/tag/v3.2
[3.1]: https://github.com/stone5202/MyNetBatt/releases/tag/v3.1
[3.0]: https://github.com/stone5202/MyNetBatt/releases/tag/v3.0
[1.0–2.x]: https://github.com/stone5202/MyNetBatt/releases/tag/v1.0
