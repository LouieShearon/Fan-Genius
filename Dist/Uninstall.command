#!/bin/zsh
# Removes Fan Genius. The fan goes back to normal macOS control.
echo "Removing Fan Genius. Enter your Mac password when asked."
sudo launchctl bootout system/com.fangenius.daemon 2>/dev/null || true
sudo rm -f /Library/LaunchDaemons/com.fangenius.daemon.plist /Library/PrivilegedHelperTools/fangeniusd
pkill -x FanGenius 2>/dev/null; rm -rf "/Applications/Fan Genius.app"
rm -rf /Users/Shared/FanGenius
echo "Fan Genius removed. If you added it to Login Items, remove it there too."
