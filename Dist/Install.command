#!/bin/zsh
# Fan Genius installer: copies the app to /Applications, installs the fan service, starts both.
# Run with no arguments from the unzipped download, or pass the folder holding the build.
set -e
SRC="${1:-${0:A:h}}"
SRC="${SRC:A}"
APP="Fan Genius.app"
echo "Installing Fan Genius. Enter your Mac password when asked (nothing shows as you type)."

# Downloaded files are quarantined by macOS; clear that so the app and service can run.
xattr -dr com.apple.quarantine "$SRC/$APP" "$SRC/fangeniusd" 2>/dev/null || true

# Replace the app's earlier name (FanForge), keeping its presets.
if [[ -e /Library/LaunchDaemons/com.fanforge.daemon.plist || -d /Applications/FanForge.app ]]; then
  echo "Removing the old FanForge version…"
  sudo launchctl bootout system/com.fanforge.daemon 2>/dev/null || true
  sudo rm -f /Library/LaunchDaemons/com.fanforge.daemon.plist /Library/PrivilegedHelperTools/fanforged
  launchctl bootout gui/$(id -u)/com.fanforge.app 2>/dev/null || true
  rm -f ~/Library/LaunchAgents/com.fanforge.app.plist
  pkill -x FanForge 2>/dev/null || true
  rm -rf /Applications/FanForge.app
fi
if [[ -d /Users/Shared/FanForge && ! -d /Users/Shared/FanGenius ]]; then
  mv /Users/Shared/FanForge /Users/Shared/FanGenius
fi

# Swap in a new file rather than overwriting a running one (macOS kills it otherwise).
sudo install -d /Library/PrivilegedHelperTools
sudo install -m 755 -o root -g wheel "$SRC/fangeniusd" /Library/PrivilegedHelperTools/fangeniusd.new
sudo mv -f /Library/PrivilegedHelperTools/fangeniusd.new /Library/PrivilegedHelperTools/fangeniusd
sudo tee /Library/LaunchDaemons/com.fangenius.daemon.plist >/dev/null <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>com.fangenius.daemon</string>
  <key>ProgramArguments</key><array><string>/Library/PrivilegedHelperTools/fangeniusd</string></array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>StandardOutPath</key><string>/var/log/fangeniusd.log</string>
  <key>StandardErrorPath</key><string>/var/log/fangeniusd.log</string>
</dict></plist>
PLIST
sudo launchctl bootout system/com.fangenius.daemon 2>/dev/null || true
sudo launchctl bootstrap system /Library/LaunchDaemons/com.fangenius.daemon.plist

pkill -x FanGenius 2>/dev/null || true
rm -rf "/Applications/$APP" && cp -R "$SRC/$APP" /Applications/
open "/Applications/$APP"
echo
echo "Done! Fan Genius is in your menu bar (fan icon). Service log: /var/log/fangeniusd.log"
echo "To start it at login: System Settings > General > Login Items > + > Fan Genius."
