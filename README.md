<p align="center">
  <img src="Icon/icon_1024.png" width="160" alt="Fan Genius icon">
</p>

<h1 align="center">Fan Genius</h1>

<p align="center">Free, open-source fan control for Apple Silicon Macs, in your menu bar.</p>

---

Fan Genius shows your GPU temperature in the menu bar and lets you choose how your Mac's fans respond: leave them to macOS, pin them at a fixed speed, or run a temperature curve you design yourself.

## Features

- **Menu bar readout:** live GPU temperature in °F, with fan RPM and CPU, GPU and hottest-sensor temperatures one click away.
- **Presets:** Auto, Quiet, Balanced, Cool, Gaming, Gaming Max and Full blast. Switch between them with one click.
- **Custom curves:** set a low and a high temperature and the fan speed at each; Fan Genius scales smoothly in between.
- **Gradual changes:** fan speed ramps up and down gently instead of jumping, and brief temperature spikes are smoothed out.
- **Sleep aware:** fans go back to macOS control while the Mac sleeps.
- **Safety net:** if the hottest sensor stays above 221 °F (105 °C), the fans ramp to full speed whatever the preset.

## Requirements

- An Apple Silicon Mac with a fan (MacBook Pro, Mac mini, Mac Studio, iMac with fan, etc.)
- macOS 14 Sonoma or later

Tested on an M4 Pro Mac mini. Other Apple Silicon Macs use the same fan controls and should work, but haven't been tested yet. Reports welcome.

## Install

### From a release

1. Download `FanGenius.zip` from [Releases](../../releases) and unzip it.
2. Double-click **Install.command** and enter your Mac password when asked.
   - If macOS blocks it, open **System Settings → Privacy & Security**, click **Open Anyway**, and try again. Fan Genius isn't signed with an Apple developer certificate, so macOS warns once.
3. Fan Genius appears in your menu bar. Click the fan icon to choose a preset.

To start it at login: **System Settings → General → Login Items → +** and choose Fan Genius.

### From source

Needs the Xcode Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/LouieShearon/Fan-Genius.git
cd Fan-Genius
./install.sh
```

Run `./install.sh` again after pulling changes to update.

## Uninstall

Double-click **Uninstall.command** (or run `./uninstall.sh`). The fan goes straight back to normal macOS control.

## How it works

macOS only lets root change fan speeds, so Fan Genius has two parts:

| Part | What it does |
|---|---|
| `Fan Genius.app` | Menu bar app. Reads sensors, edits presets. Runs as you. |
| `fangeniusd` | Small background service (a LaunchDaemon) that runs as root and sets fan speeds from the active preset. |

They share presets through `/Users/Shared/FanGenius/config.json`. Both talk to the Mac's System Management Controller (SMC) through IOKit. The service logs to `/var/log/fangeniusd.log`.

When the preset is **Auto**, the service eases the fan down to idle and then hands control back to macOS entirely.

## Project layout

```
Sources/Shared   SMC access, sensors, presets (used by both parts)
Sources/App      Menu bar app (SwiftUI)
Sources/Daemon   Root fan service
Icon             App icon and the script that renders it
Dist             Installer, uninstaller and readme for the release zip
build.sh         Build the app and service into build/
install.sh       Build and install on this Mac
package.sh       Build FanGenius.zip for sharing
```

## Disclaimer

Fan Genius writes directly to your Mac's fan controller. It's designed to fail safe (sleep hand-off, high-temperature override, full release on Auto or uninstall), but you use it at your own risk. Running fans harder than macOS would uses a little more power and battery.

## License

[MIT](LICENSE)
