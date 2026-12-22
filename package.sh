#!/bin/zsh
# Builds a shareable FanGenius.zip: prebuilt app, service, installer and readme.
set -e
cd "${0:A:h}"
./build.sh
rm -rf package && mkdir -p package/FanGenius
cp -R "build/Fan Genius.app" build/fangeniusd Dist/Install.command Dist/Uninstall.command Dist/README.txt package/FanGenius/
rm -f FanGenius.zip
ditto -c -k --keepParent package/FanGenius FanGenius.zip
rm -rf package
echo "Created $(pwd)/FanGenius.zip"
