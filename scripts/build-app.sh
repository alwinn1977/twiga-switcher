#!/bin/zsh
set -euo pipefail

script_dir=${0:A:h}
project_dir=${script_dir:h}
build_directory="$project_dir/build"
build_arguments=(-c release)
app_name="Twiga Switcher"
mode=${1:-local}
case "$#:$mode" in
  0:local) ;;
  1:--public)
    build_directory="$build_directory/public"
    build_arguments+=(--arch arm64 --scratch-path "$project_dir/.build/public-arm64")
    ;;
  1:--experimental-universal)
    app_name="Twiga Switcher (Experimental Universal)"
    build_directory="$build_directory/public/experimental-universal"
    build_arguments+=(--arch arm64 --arch x86_64 --scratch-path "$project_dir/.build/experimental-universal")
    ;;
  *)
    print -u2 -- "Usage: $0 [--public | --experimental-universal]"
    exit 2
    ;;
esac
app_path="$build_directory/$app_name.app"

cd "$project_dir"
swift build "${build_arguments[@]}" --product TwigaSwitcherApp >&2
bin_dir=$(swift build "${build_arguments[@]}" --show-bin-path)
if [[ "$mode" == --experimental-universal ]]; then
  for architecture in arm64 x86_64; do
    lipo -verify_arch "$architecture" "$bin_dir/TwigaSwitcherApp"
  done
elif [[ "$mode" == --public && $(lipo -archs "$bin_dir/TwigaSwitcherApp") != arm64 ]]; then
  print -u2 -- "The Apple Silicon build must contain only arm64."
  exit 1
fi

rm -rf "$app_path"
mkdir -p "$app_path/Contents/MacOS" "$app_path/Contents/Resources"
cp "$bin_dir/TwigaSwitcherApp" "$app_path/Contents/MacOS/TwigaSwitcher"
cp "$script_dir/Info.plist" "$app_path/Contents/Info.plist"
if [[ "$mode" == --experimental-universal ]]; then
  plutil -replace CFBundleName -string "$app_name" "$app_path/Contents/Info.plist"
  plutil -replace CFBundleDisplayName -string "$app_name" "$app_path/Contents/Info.plist"
  plutil -insert TwigaExperimentalUniversalBuild -bool YES "$app_path/Contents/Info.plist"
fi
cp "$project_dir/LICENSE" "$app_path/Contents/Resources/LICENSE.txt"
cp "$project_dir/NOTICE" "$app_path/Contents/Resources/NOTICE.txt"

icon_source="$project_dir/Resources/AppIcon.png"
iconset="$build_directory/AppIcon.iconset"
rm -rf "$iconset"
mkdir -p "$iconset"
for icon_size in 16 32 128 256 512; do
  sips -z "$icon_size" "$icon_size" "$icon_source" --out "$iconset/icon_${icon_size}x${icon_size}.png" >/dev/null
  double_size=$((icon_size * 2))
  sips -z "$double_size" "$double_size" "$icon_source" --out "$iconset/icon_${icon_size}x${icon_size}@2x.png" >/dev/null
done
iconutil -c icns "$iconset" -o "$app_path/Contents/Resources/AppIcon.icns" >&2
rm -rf "$iconset"

for bundle_name in TwigaSwitcher_TwigaSwitcherApp.bundle TwigaSwitcher_TwigaSwitcherLexicon.bundle; do
  resource_bundle="$bin_dir/$bundle_name"
  if [[ ! -d "$resource_bundle" ]]; then
      print -u2 -- "Missing required SwiftPM resource bundle: $resource_bundle"
      exit 1
  fi
  cp -R "$resource_bundle" "$app_path/Contents/Resources/"
done

plutil -lint "$app_path/Contents/Info.plist" >&2
signing_arguments=(--force --deep --sign -)
if [[ "$mode" == local ]]; then
  signing_arguments+=(--requirements '=designated => identifier "dev.twigaswitcher.prototype"')
fi
codesign "${signing_arguments[@]}" "$app_path" >&2
codesign --verify --all-architectures --deep --strict "$app_path" >&2

# Finder may have cached the bundle while its executable and icon were being
# replaced. Register the completed bundle and notify it after all files exist.
if [[ "$mode" == local ]]; then
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$app_path" >&2
fi
touch "$app_path"
print -r -- "$app_path"
