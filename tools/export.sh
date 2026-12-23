#!/bin/bash
# Збірки гри для Windows, macOS і Linux: bash tools/export.sh <шлях до Godot 4.4.x>. Потрібні шаблони експорту тієї ж версії.
set -e
cd "$(dirname "$0")/.."; G=${1:-godot}
cp project.godot /tmp/project.godot.bak; trap 'cp /tmp/project.godot.bak project.godot' EXIT
sed -i.tmp 's/^config\/name=.*/config\/name="Italian Wars"/' project.godot; rm -f project.godot.tmp      # латиницею, щоб програму було легко знайти й запустити
rm -rf build; mkdir -p build/{windows,macos,linux}; touch build/.gdignore
for p in Windows macOS Linux; do "$G" --headless --path . --export-release $p; done
cp docs/PLAY.txt build/windows/; cp docs/PLAY.txt build/linux/
(cd build && mv windows ItalianWars && zip -qr ItalianWars-Windows.zip ItalianWars && mv ItalianWars windows && mv linux ItalianWars && zip -qr ItalianWars-Linux.zip ItalianWars && mv ItalianWars linux && mv macos/ItalianWars.zip ItalianWars-macOS.zip)
ls -la build/*.zip
