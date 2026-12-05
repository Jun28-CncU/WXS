#!/bin/bash
# 在 Linux 上交叉编译 iOS tweak（不依赖 Theos）
set -euo pipefail

echo "== 1. 准备 iOS SDK =="
if [ ! -d /tmp/sdks-master ]; then
  curl -sL https://github.com/theos/sdks/archive/master.tar.gz | tar xz -C /tmp
fi
SDK=$(ls -d /tmp/sdks-master/iPhoneOS*.sdk | sort -V | tail -1)
echo "SDK = $SDK"

echo "== 2. 准备 ldid =="
if [ ! -x /tmp/ldid ]; then
  curl -sL -o /tmp/ldid https://github.com/ProcursusTeam/ldid/releases/latest/download/ldid_linux_x86_64
  chmod +x /tmp/ldid
fi
/tmp/ldid -h 2>&1 | head -2 || true

mkdir -p build out

CFLAGS=(-target arm64-apple-ios15.0 -isysroot "$SDK" -fobjc-arc -fblocks -O2
        -I. -IHooks -Iinclude
        -Wno-unused-variable -Wno-unused-function -Wno-objc-method-access
        -Wno-deprecated-declarations -Wno-nullability-completeness)

echo "== 3. 编译 tweak dylib（分级）=="
SRCS="AFNBoot.m AFNConfig.m AFNHookKit.m Hooks/AFNHookBatch1.m Hooks/AFNHookBatch2.m Hooks/AFNHookBatch3.m Hooks/AFNHookBatch4.m"
build_stage () {
  local st=$1 out=$2
  clang "${CFLAGS[@]}" -DAFN_STAGE=$st -dynamiclib -fuse-ld=lld -Wl,-undefined,dynamic_lookup \
    -framework Foundation -framework UIKit -framework AVFoundation -framework UserNotifications \
    -o "$out" $SRCS
  /tmp/ldid -S "$out"
}
build_b1 () {
  local mask=$1 out=$2
  clang "${CFLAGS[@]}" -DAFN_STAGE=1 -DAFN_B1=$mask -dynamiclib -fuse-ld=lld -Wl,-undefined,dynamic_lookup \
    -framework Foundation -framework UIKit -framework AVFoundation -framework UserNotifications \
    -o "$out" $SRCS
  /tmp/ldid -S "$out"
}
build_b1 1  build/b1_revoke.dylib
build_b1 2  build/b1_typing.dylib
build_b1 4  build/b1_sep.dylib
build_b1 8  build/b1_photo.dylib
build_b1 16 build/b1_ads.dylib
build_stage 0 build/AFNLite_s0.dylib
build_stage 1 build/AFNLite_s1.dylib
build_stage 2 build/AFNLite_s2.dylib
build_stage 3 build/AFNLite_s3.dylib
build_stage 4 build/AFNLite.dylib
clang "${CFLAGS[@]}" -DAFN_STAGE=4 -DAFN_DIAG=1 -dynamiclib -fuse-ld=lld -Wl,-undefined,dynamic_lookup \
  -framework Foundation -framework UIKit -framework AVFoundation -framework UserNotifications \
  -o build/AFNDiag.dylib $SRCS
/tmp/ldid -S build/AFNDiag.dylib
for f in build/AFNLite_s*.dylib build/AFNLite.dylib; do echo "  $(basename $f) $(stat -c%s $f) bytes"; done

echo "== 4. 编译设置界面 bundle =="
clang "${CFLAGS[@]}" -bundle -fuse-ld=lld -Wl,-undefined,dynamic_lookup \
  -framework Foundation -framework UIKit \
  -o build/AFNLitePrefs prefs/AFNRootListController.m
/tmp/ldid -S build/AFNLitePrefs

echo "== 4.5 编译空壳测试 dylib =="
clang "${CFLAGS[@]}" -dynamiclib -fuse-ld=lld -Wl,-undefined,dynamic_lookup \
  -framework Foundation -o build/AFNTest.dylib ci/AFNTest.m
/tmp/ldid -S build/AFNTest.dylib

echo "== 5. 打包 deb（rootless /var/jb）=="
rm -rf build/root
LIB=build/root/var/jb/Library/MobileSubstrate/DynamicLibraries
BUN=build/root/var/jb/Library/PreferenceBundles/AFNLitePrefs.bundle
mkdir -p "$LIB" "$BUN" build/root/DEBIAN

cp build/AFNLite.dylib AFNLite.plist "$LIB/"
cp build/AFNLitePrefs "$BUN/AFNLitePrefs"
cp prefs/Resources/Info.plist "$BUN/Info.plist"
cp prefs/Resources/Root.plist "$BUN/Root.plist"

cat > build/root/DEBIAN/control <<EOF
Package: com.afnlite.tweak
Name: AFNLite
Version: 0.1.0
Architecture: iphoneos-arm64
Description: 自用微信增强（防撤回 / 屏蔽输入 / 净屏 / 选图上限 / 去广告）
Maintainer: afnlite
Author: afnlite
Section: Tweaks
Depends: mobilesubstrate
EOF

dpkg-deb -Zgzip -b build/root "out/AFNLite_0.1.0_iphoneos-arm64.deb"
cp build/AFNLite.dylib out/AFNLite.dylib
cp build/AFNDiag.dylib out/AFNDiag.dylib
for i in 0 1 2 3; do cp build/AFNLite_s$i.dylib out/AFNLite_s$i.dylib; done
for f in build/b1_*.dylib; do cp $f out/; done
cp build/AFNTest.dylib out/AFNTest.dylib
echo "== 完成 =="
ls -lh out/
