#!/bin/sh
# Rebuilds aeropuerto and refreshes the aeropuerto.app bundle wrapper.
#
# The bundle wrapper (rather than the bare .build/debug/aeropuerto executable) is what's
# actually required: Location Services' consent prompt only resolves for a properly signed
# Application bundle with a real Team ID, not a bare ad-hoc-signed Mach-O binary.
#
# This script only builds the dev .app bundle. To build the signed, notarized, distributable
# .pkg (for a GitHub release), run /Users/Shared/scripty-legacy/build.pkg.sh --distribution
# against this project's distribution.xml/payload/Resources/Scripts/component-plist.plist,
# with notarization-profile "com.nonpunctual.aeropuerto" (the keychain profile stored via
# `xcrun notarytool store-credentials com.nonpunctual.aeropuerto --apple-id ... --team-id ...`).

cd "$(dirname "$0")" || exit 1

signing_identity="0CD92A821C2612EB2C41B8619E8FA9B59B36DBD6"
bundle_plist="aeropuerto.app/Contents/Info.plist"

# Universal (arm64 + x86_64) release build. This needs Xcode's toolchain: the Command
# Line Tools' Swift has no x86_64 slice of libswiftCompatibility56.a, so the x86_64
# link fails there.
export DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer"
if [ ! -d "$DEVELOPER_DIR" ]
then
    echo "build.sh: Xcode not found at $DEVELOPER_DIR" >&2; exit 1
fi

if ! swift build -c release --arch arm64 --arch x86_64
then
    echo "build.sh: swift build failed" >&2; exit 1
fi

bin_path="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)"

rm -rf aeropuerto.app
mkdir -p aeropuerto.app/Contents/MacOS

if ! cp "$bin_path/aeropuerto" aeropuerto.app/Contents/MacOS/aeropuerto
then
    echo "build.sh: failed to copy binary into bundle" >&2; exit 1
fi

plist_add() {
    key="$1"; type="$2"; value="$3"
    if ! /usr/libexec/PlistBuddy -c "Add :$key $type $value" "$bundle_plist"
    then
        echo "build.sh: failed to set $key in $bundle_plist" >&2; exit 1
    fi
}

cat > "$bundle_plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict/>
</plist>
EOF

plist_add CFBundleExecutable string aeropuerto
plist_add CFBundleName string aeropuerto
plist_add CFBundlePackageType string APPL
plist_add LSMinimumSystemVersion string 12.0
plist_add LSUIElement bool true

# Everything identity/version/usage-description related is sourced from
# Sources/aeropuerto/Info.plist, the one tracked source of truth, so the bundle
# Info.plist (what TCC/Launch Services actually read) can never drift from it -
# it's fully regenerated here on every build instead of hand-patched.
for key in CFBundleIdentifier CFBundleVersion CFBundleShortVersionString NSLocationUsageDescription NSLocationWhenInUseUsageDescription
do
    value="$(/usr/libexec/PlistBuddy -c "Print :$key" Sources/aeropuerto/Info.plist)"
    if [ $? -ne 0 ]
    then
        echo "build.sh: failed to read $key from Sources/aeropuerto/Info.plist" >&2; exit 1
    fi
    plist_add "$key" string "$value"
done

# com.apple.security.personal-information.location is required alongside
# --options runtime: without it, locationd silently refuses to forward the
# Location Services auth prompt to CoreLocationAgent (confirmed via its own
# log: "Client has supported the hardened runtime but doesn't have the
# entitlement, not sending #AuthPrompt message to #CoreLocationAgent").
# No crash, no visible error, the prompt just never appears. See aeropuerto.md's
# "build log" section for how this was found.
if ! codesign --force --options runtime --entitlements Sources/aeropuerto/aeropuerto.entitlements --timestamp --sign "$signing_identity" aeropuerto.app
then
    echo "build.sh: codesign failed" >&2; exit 1
fi

/System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/LaunchServices.framework/Versions/A/Support/lsregister -f "$(pwd)/aeropuerto.app"

echo "build.sh: syncing payload copy for packaging..."
rm -rf payload/Applications/Utilities/aeropuerto.app
mkdir -p payload/Applications/Utilities
cp -R aeropuerto.app payload/Applications/Utilities/aeropuerto.app

echo "build.sh: done. Run with:"
echo "  $(pwd)/aeropuerto.app/Contents/MacOS/aeropuerto"