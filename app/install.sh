#!/bin/zsh
# Builds MiMeow, puts it in /Applications and lets the browser extension talk to it
set -e
cd "${0:A:h}"
./build.sh
pkill -if 'Applications/MiMeow.app/Contents/MacOS/MiMeow$' || true
sleep 0.5
rm -rf /Applications/MiMeow.app
cp -R build/MiMeow.app /Applications/
ID=$(cat ../brave-extension/id.txt)
# Brave reads Chrome's folder too
HOSTS="$HOME/Library/Application Support/Google/Chrome/NativeMessagingHosts"
mkdir -p "$HOSTS"
cat > "$HOSTS/com.roylim.mimeow.json" <<JSON
{
  "name": "com.roylim.mimeow",
  "description": "MiMeow cat",
  "path": "/Applications/MiMeow.app/Contents/MacOS/MiMeow",
  "type": "stdio",
  "allowed_origins": ["chrome-extension://$ID/"]
}
JSON
open /Applications/MiMeow.app
echo "MiMeow is running. Look for the cat in the menu bar."
