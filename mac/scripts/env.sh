# Sourced by build.sh and test.sh.
MAC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CLT=/Library/Developer/CommandLineTools

# Some Command Line Tools installs keep old private interface files that break
# every Package.swift. Build against a cleaned copy instead of touching the system.
PM="$CLT/usr/lib/swift/pm"
if ls "$PM"/ManifestAPI/PackageDescription.swiftmodule/*.private.swiftinterface >/dev/null 2>&1 \
  && [ "$PM/ManifestAPI/libPackageDescription.dylib" -nt "$(ls "$PM"/ManifestAPI/PackageDescription.swiftmodule/*.private.swiftinterface | head -1)" ]; then
  FIXED="$MAC_DIR/.build/pmlibs"
  rm -rf "$FIXED" && mkdir -p "$FIXED"
  cp -R "$PM/ManifestAPI" "$PM/PluginAPI" "$FIXED/"
  rm "$FIXED"/ManifestAPI/PackageDescription.swiftmodule/*.private.swiftinterface
  export SWIFTPM_CUSTOM_LIBS_DIR="$FIXED"
fi

# Without Xcode, Swift Testing needs to be pointed at.
TEST_FLAGS=()
if [ "$(xcode-select -p)" = "$CLT" ]; then
  F="$CLT/Library/Developer/Frameworks"
  L="$CLT/Library/Developer/usr/lib"
  TEST_FLAGS=(-Xswiftc -F"$F" -Xlinker -F"$F" -Xlinker -rpath -Xlinker "$F" -Xlinker -rpath -Xlinker "$L")
fi
