#!/bin/zsh
set -e

cd "${0:A:h}/.."

SDK=$(xcrun --sdk macosx --show-sdk-path)
KH="$SDK/System/Library/Frameworks/Kernel.framework/Headers"

[[ -d "$KH" ]] || {
    echo "Kernel headers missing"
    exit 1
}

OUT=build
mkdir -p "$OUT/obj"

ARCH=(-arch x86_64 -mmacosx-version-min=11.0)

WIFI_VERSION=$(plutil -extract CFBundleVersion raw -o - kext/Info.plist)
AIRPORT_VERSION=$(plutil -extract CFBundleVersion raw -o - airport/Info.plist)

COMMON=($ARCH -mkernel -fno-builtin -fno-common -O2 -Wall
        -isysroot "$SDK" -I"$KH"
        -DKERNEL -DKERNEL_PRIVATE -DDRIVER_PRIVATE -DAPPLE -DNeXT
        "-DQWZ_VERSION=\"$WIFI_VERSION\""
        "-DQWZ_AIRPORT_VERSION=\"$AIRPORT_VERSION\"")

CXXFLAGS=(-std=gnu++17 -fapple-kext -fno-rtti -fno-exceptions
          -Wno-deprecated-declarations)

AIRFLAGS=(-Iairport/abi -DQWZAIRPORT -D__PRIVATE_SPI__ -DAIRPORT_WCL
          -D__IO80211_TARGET=__MAC_26_0 -DIO80211FAMILY_V2
          -Wno-inconsistent-missing-override
          -Wno-overloaded-virtual -Wno-unused-private-field
          -Wno-invalid-offsetof)

python3 scripts/airport-stubs.py

AOBJS=()

for src in airport/*.cpp; do
    o=$OUT/obj/air_${src:t:r}.o

    clang++ "${COMMON[@]}" "${CXXFLAGS[@]}" \
        "${AIRFLAGS[@]}" -c "$src" -o "$o"

    AOBJS+=$o
done

clang "${COMMON[@]}" -c airport/kmod_info.c \
    -o "$OUT/obj/air_kmod_info.o"

AOBJS+=$OUT/obj/air_kmod_info.o

clang++ $ARCH -isysroot "$SDK" -nostdlib -Xlinker -kext \
    "${AOBJS[@]}" -L"$SDK/usr/lib" \
    -lkmodc++ -lkmod -o "$OUT/QwzAirport.bin"

KEXT="$OUT/QwzAirport.kext"

mkdir -p "$KEXT/Contents/MacOS"

cp airport/Info.plist "$KEXT/Contents/"
cp "$OUT/QwzAirport.bin" "$KEXT/Contents/MacOS/QwzAirport"

plutil -lint "$KEXT/Contents/Info.plist"

codesign -s - -f "$KEXT"
codesign --verify --verbose=2 "$KEXT"

file "$KEXT/Contents/MacOS/QwzAirport"
shasum -a 256 "$KEXT/Contents/MacOS/QwzAirport"

echo "QWZAIRPORT BUILD SUCCESS"
