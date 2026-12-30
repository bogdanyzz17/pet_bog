#!/bin/zsh
set -eu
cd "$(dirname "$0")"
app=build/DeskPet.app
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
swiftc Cat.swift Friends.swift Life.swift Signals.swift Play.swift Check.swift -o build/check
build/check
swiftc -O Cat.swift Friends.swift Life.swift Signals.swift Play.swift main.swift -o "$app/Contents/MacOS/DeskPet"
swiftc Cat.swift Friends.swift Icon.swift -o build/icon
build/icon
swiftc Cat.swift Friends.swift Preview.swift -o build/preview
build/preview
plutil -lint Info.plist
cp Info.plist "$app/Contents/"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
