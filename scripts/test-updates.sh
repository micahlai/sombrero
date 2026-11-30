#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Library/Developer/CommandLineTools}"
export CLANG_MODULE_CACHE_PATH="$PWD/.build/clang-module-cache"
export SWIFTPM_MODULECACHE_OVERRIDE="$PWD/.build/swift-module-cache"
mkdir -p .build/update-smoke
sources=(Sources/DesktopPet/UpdateController.swift Sources/DesktopPet/UpdateRestartScheduler.swift Tests/UpdateSmoke/main.swift)
swiftc -parse-as-library "${sources[@]}" -o .build/update-smoke/offline
.build/update-smoke/offline
# Also compile the real delegate against the project's pinned Sparkle SDK.
sparkle_root="$(./scripts/prepare-sparkle.sh)"
framework_dir="$sparkle_root/Sparkle.xcframework/macos-arm64_x86_64"
swiftc -parse-as-library -DSOMBRERO_SPARKLE -F "$framework_dir" -framework Sparkle \
    -Xlinker -rpath -Xlinker "$framework_dir" "${sources[@]}" -o .build/update-smoke/sparkle
.build/update-smoke/sparkle
python3 -B -m unittest discover -s Tests/ReleaseTools -p 'test_*.py' -v
