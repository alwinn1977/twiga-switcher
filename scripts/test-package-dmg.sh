#!/bin/zsh
set -euo pipefail

script_dir=${0:A:h}
project_dir=${script_dir:h}
version=$(plutil -extract CFBundleShortVersionString raw -o - "$script_dir/Info.plist")
build_dir="$project_dir/build"
fixture_dir=$(mktemp -d)
mountpoint="$fixture_dir/mount"
mounted=false
cleanup() {
  if [[ "$mounted" == true ]]; then
    hdiutil detach "$mountpoint" >/dev/null || return
  fi
  rm -rf "$fixture_dir"
}
trap cleanup EXIT
mkdir "$mountpoint"

"$script_dir/package-dmg.sh"
"$script_dir/package-dmg.sh" --experimental-universal

cd "$build_dir"
for variant in arm64 experimental-universal; do
  app_name="Twiga Switcher"
  app_dir="$build_dir/public"
  if [[ "$variant" == experimental-universal ]]; then
    app_name="Twiga Switcher (Experimental Universal)"
    app_dir="$app_dir/experimental-universal"
  fi
  dmg_name="TwigaSwitcher-$version-$variant.dmg"
  shasum -a 256 -c "$dmg_name.sha256"
  hdiutil verify "$dmg_name"
  hdiutil attach "$dmg_name" -readonly -nobrowse -mountpoint "$mountpoint" >/dev/null
  mounted=true

  mounted_app="$mountpoint/$app_name.app"
  binary="$mounted_app/Contents/MacOS/TwigaSwitcher"
  info="$mounted_app/Contents/Info.plist"
  [[ $(plutil -extract CFBundleShortVersionString raw -o - "$info") == "$version" ]]
  [[ $(plutil -extract CFBundleVersion raw -o - "$info") == $(plutil -extract CFBundleVersion raw -o - "$script_dir/Info.plist") ]]
  [[ $(diskutil info -plist "$mountpoint" | plutil -extract VolumeName raw -o - -) == "$app_name" ]]
  [[ $(plutil -extract CFBundleDisplayName raw -o - "$info") == "$app_name" ]]
  [[ -L "$mountpoint/Applications" && $(readlink "$mountpoint/Applications") == /Applications ]]
  [[ -s "$mounted_app/Contents/Resources/LICENSE.txt" && -s "$mounted_app/Contents/Resources/NOTICE.txt" ]]
  instructions="$mountpoint/Installation.txt"
  grep -Fq "$app_name.app" "$instructions"
  grep -Fq 'Для Mac с M1 и новее рекомендуется основная сборка для Apple Silicon (arm64)' "$instructions"
  grep -Fq 'For Macs with M1 or newer chips, the Apple Silicon (arm64) build is recommended' "$instructions"
  if [[ "$variant" == arm64 ]]; then
    [[ $(lipo -archs "$binary") == arm64 ]]
    if plutil -extract TwigaExperimentalUniversalBuild raw -o - "$info" >/dev/null 2>&1 || grep -iq experimental "$instructions"; then
      print -u2 -- "Unexpected experimental label on the Apple Silicon build"
      exit 1
    fi
  else
    lipo -verify_arch arm64 "$binary"
    lipo -verify_arch x86_64 "$binary"
    [[ $(plutil -extract TwigaExperimentalUniversalBuild raw -o - "$info") == true ]]
    grep -Fq 'Экспериментальная универсальная сборка' "$instructions"
    grep -Fq 'Experimental universal build' "$instructions"
    grep -Fq 'На Mac с Intel вручную проверьте' "$instructions"
    grep -Fq 'On an Intel Mac, manually check' "$instructions"
  fi
  codesign --verify --all-architectures --deep --strict "$mounted_app"
  cmp "$app_dir/$app_name.app/Contents/MacOS/TwigaSwitcher" "$binary"
  hdiutil detach "$mountpoint" >/dev/null
  mounted=false
  print -r -- "$dmg_name: architecture, labels, signature and checksum verified."
done
