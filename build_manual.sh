#!/bin/bash
# Manual bundle build for QLRecipe — assembles and ad-hoc-signs the app,
# framework, and Quick Look appex using swiftc + codesign directly, so it works
# even when `xcodebuild` is unavailable (e.g. Xcode/CLT version skew).
set -euo pipefail
cd "$(dirname "$0")"

TARGET="arm64-apple-macos13.0"
SWIFTC=(xcrun -sdk macosx swiftc -target "$TARGET" -swift-version 5 -O)
OUT="build/manual"
APP="$OUT/QLRecipe.app"
FW="$APP/Contents/Frameworks/RecipeKit.framework"
APPEX="$APP/Contents/PlugIns/QLRecipeExtension.appex"

rm -rf "$OUT"
mkdir -p "$OUT"

# Values used to substitute $(...) variables in the hand-written Info.plists.
subst() {
  sed -e 's/$(DEVELOPMENT_LANGUAGE)/en/g' \
      -e 's/$(EXECUTABLE_NAME)/'"$1"'/g' \
      -e 's/$(PRODUCT_NAME)/'"$1"'/g' \
      -e 's/$(PRODUCT_MODULE_NAME)/'"$2"'/g' \
      -e 's/$(PRODUCT_BUNDLE_IDENTIFIER)/'"$3"'/g' \
      -e 's/$(MARKETING_VERSION)/1.0/g' \
      -e 's/$(CURRENT_PROJECT_VERSION)/1/g' \
      -e 's/$(MACOSX_DEPLOYMENT_TARGET)/13.0/g'
}

echo "==> 1/4  RecipeKit.framework"
mkdir -p "$FW/Versions/A/Resources" "$FW/Versions/A/Modules/RecipeKit.swiftmodule"
"${SWIFTC[@]}" \
  -emit-library -o "$FW/Versions/A/RecipeKit" \
  -emit-module -emit-module-path "$FW/Versions/A/Modules/RecipeKit.swiftmodule/arm64-apple-macos.swiftmodule" \
  -module-name RecipeKit \
  -Xlinker -install_name -Xlinker "@rpath/RecipeKit.framework/Versions/A/RecipeKit" \
  Sources/RecipeKit/*.swift \
  -framework Foundation
cp Sources/RecipeKit/Resources/sample.recipe "$FW/Versions/A/Resources/"
cat > "$FW/Versions/A/Resources/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>tv.dashing.RecipeKit</string>
<key>CFBundleName</key><string>RecipeKit</string>
<key>CFBundlePackageType</key><string>FMWK</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleExecutable</key><string>RecipeKit</string>
</dict></plist>
PLIST
( cd "$FW/Versions" && ln -sf A Current )
( cd "$FW" && ln -sf Versions/Current/RecipeKit RecipeKit \
            && ln -sf Versions/Current/Resources Resources \
            && ln -sf Versions/Current/Modules Modules )

echo "==> 2/4  QLRecipeExtension.appex"
mkdir -p "$APPEX/Contents/MacOS"
"${SWIFTC[@]}" \
  -parse-as-library \
  -F "$APP/Contents/Frameworks" \
  -o "$APPEX/Contents/MacOS/QLRecipeExtension" \
  -module-name QLRecipeExtension \
  Sources/QLRecipeExtension/PreviewViewController.swift \
  -framework RecipeKit -framework Cocoa -framework WebKit -framework Quartz \
  -Xlinker -e -Xlinker _NSExtensionMain \
  -Xlinker -rpath -Xlinker "@executable_path/../../../../Frameworks" \
  -Xlinker -rpath -Xlinker "@loader_path/../../../../Frameworks"
subst QLRecipeExtension QLRecipeExtension tv.dashing.QLRecipe.extension \
  < Sources/QLRecipeExtension/Info.plist > "$APPEX/Contents/Info.plist"

echo "==> 3/4  QLRecipe.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
"${SWIFTC[@]}" \
  -parse-as-library \
  -F "$APP/Contents/Frameworks" \
  -o "$APP/Contents/MacOS/QLRecipe" \
  -module-name QLRecipe \
  Sources/QLRecipe/QLRecipeApp.swift Sources/QLRecipe/ContentView.swift \
  -framework RecipeKit -framework SwiftUI -framework AppKit -framework WebKit \
  -Xlinker -rpath -Xlinker "@executable_path/../Frameworks"
subst QLRecipe QLRecipe tv.dashing.QLRecipe \
  < Sources/QLRecipe/Info.plist > "$APP/Contents/Info.plist"
cp Sources/RecipeKit/Resources/sample.recipe "$APP/Contents/Resources/"
# PkgInfo
printf 'APPL????' > "$APP/Contents/PkgInfo"

echo "==> 4/4  Code signing (ad-hoc)"
codesign --force --sign - --timestamp=none "$FW"
codesign --force --sign - --timestamp=none \
  --entitlements Sources/QLRecipeExtension/QLRecipeExtension.entitlements \
  "$APPEX"
codesign --force --sign - --timestamp=none \
  --entitlements Sources/QLRecipe/QLRecipe.entitlements \
  "$APP"

echo "==> Verifying signatures"
codesign --verify --deep --strict --verbose=2 "$APP" 2>&1 | tail -3
echo "BUILT: $APP"
