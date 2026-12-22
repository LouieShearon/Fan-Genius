#!/bin/zsh
# Builds Fan Genius from source and installs it (also use this to update). Needs your admin password.
set -e
cd "${0:A:h}"
./build.sh
Dist/Install.command build
