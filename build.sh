#!/bin/sh
# Builds both apps into build/. Needs Godot 4.5.2 in .tools/godot and a JDK 17 in .tools/jdk17.
# The signing key comes from GODOT_ANDROID_KEYSTORE_RELEASE_PATH, _USER and _PASSWORD, never from git.
set -e
cd "$(dirname "$0")"
GODOT=$(ls .tools/godot/*console*.exe | head -1)
export JAVA_HOME="$PWD/.tools/jdk17"
"$GODOT" --headless --path . --export-release "Windows Desktop" build/DnD_Tavolo_Master.exe
"$GODOT" --headless --path . --export-release "Android" build/DnD_Tavolo_Master.apk
