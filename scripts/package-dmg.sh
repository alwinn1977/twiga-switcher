#!/bin/zsh
set -euo pipefail

script_dir=${0:A:h}
project_dir=${script_dir:h}
variant=arm64
build_flag=--public
if [[ $# == 1 && "$1" == --experimental-universal ]]; then
  variant=experimental-universal
  build_flag=--experimental-universal
elif (( $# != 0 )); then
  print -u2 -- "Usage: $0 [--experimental-universal]"
  exit 2
fi

app_path=$("$script_dir/build-app.sh" "$build_flag")
app_name=${app_path:t:r}
version=$(plutil -extract CFBundleShortVersionString raw -o - "$app_path/Contents/Info.plist")
dmg_name="TwigaSwitcher-$version-$variant.dmg"
dmg_path="$project_dir/build/$dmg_name"

staging_directory=$(mktemp -d)
trap 'rm -rf "$staging_directory"' EXIT
ditto "$app_path" "$staging_directory/$app_name.app"
ln -s /Applications "$staging_directory/Applications"
{
  if [[ "$variant" == experimental-universal ]]; then
    strings_dir="$app_path/Contents/Resources/TwigaSwitcher_TwigaSwitcherApp.bundle/Contents/Resources"
    print -r -- "Экспериментальная универсальная сборка для Apple Silicon и Intel."
    plutil -extract 'interface\.intelInputMonitoringWarning' raw -o - "$strings_dir/ru.lproj/Localizable.strings"
    print
    print -r -- "Experimental universal build for Apple Silicon and Intel."
    plutil -extract 'interface\.intelInputMonitoringWarning' raw -o - "$strings_dir/en.lproj/Localizable.strings"
    print
  fi
  sed "s/Twiga Switcher/$app_name/g" "$script_dir/DMG-Installation.txt"
} > "$staging_directory/Installation.txt"

hdiutil create \
  -volname "$app_name" \
  -srcfolder "$staging_directory" \
  -format UDZO \
  -fs HFS+ \
  -ov "$dmg_path"
hdiutil verify "$dmg_path"

cd "$project_dir/build"
shasum -a 256 "$dmg_name" > "$dmg_name.sha256"
print -r -- "$dmg_path"
print -r -- "$dmg_path.sha256"
