#!/bin/zsh
set -eu
cd "$(dirname "$0")"
app=build/DeskPet.app
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
swiftc Cat.swift Friends.swift Life.swift Roaming.swift Signals.swift Play.swift Check.swift -o build/check
build/check
for arch in arm64 x86_64; do
    swiftc -target "${arch}-apple-macosx14.0" -O Cat.swift Friends.swift Life.swift Roaming.swift Signals.swift Play.swift main.swift -o "build/DeskPet-$arch"
done
lipo -create build/DeskPet-arm64 build/DeskPet-x86_64 -output "$app/Contents/MacOS/DeskPet"
swiftc Cat.swift Friends.swift Icon.swift -o build/icon
build/icon
swiftc Cat.swift Friends.swift Preview.swift -o build/preview
build/preview
plutil -lint Info.plist
cp Info.plist "$app/Contents/"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
lipo "$app/Contents/MacOS/DeskPet" -verify_arch arm64 x86_64
ditto -c -k --norsrc --noextattr --keepParent "$app" "build/DeskPet-macOS-$(plutil -extract CFBundleShortVersionString raw Info.plist).zip"
