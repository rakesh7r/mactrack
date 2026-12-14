#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build
swiftc Sources/Gestures.swift Sources/Trackpad.swift Tests/main.swift -o build/gesture-tests
build/gesture-tests
