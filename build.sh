#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build
out=$(mktemp -d "$PWD/build/mac-XXXXXX")
app="$out/Paper-Aid.app"
resources="$app/Contents/Resources"
mkdir -p "$app/Contents/MacOS" "$resources"
xcrun swiftc -swift-version 5 -O -parse-as-library Sources/*.swift \
  -o "$app/Contents/MacOS/Paper-Aid" \
  -framework WebKit -framework SwiftUI -framework AppKit -framework PDFKit \
  -framework NaturalLanguage -framework Security -framework CryptoKit
cp Tools/Info.plist "$app/Contents/Info.plist"
cp -R Sources/Web "$resources/"
xcrun swift Tools/Icon.swift "$out/AppIcon.iconset"
iconutil -c icns "$out/AppIcon.iconset" -o "$resources/AppIcon.icns"
assets="${PAPERAID_RESOURCES:-$PWD/assets}"
for component in E5 Local; do
  if [[ -d "$assets/$component" ]]; then
    ditto "$assets/$component" "$resources/$component"
  else
    echo "Missing optional $component. See README.md for setup." >&2
  fi
done
if [[ -d "$resources/E5" ]]; then
  cp Tools/embed.py "$resources/E5/"
  encoder="$resources/E5/runtime/encoder"
  if [[ ! -x "$encoder" ]]; then encoder=/usr/bin/python3; fi
  echo '["query: multilingual retrieval","passage: 跨语言检索"]' | "$encoder" -I -B "$resources/E5/embed.py" \
    | /usr/bin/python3 -c 'import json,sys; v=json.load(sys.stdin); assert len(v)==2 and all(len(x)==384 for x in v)'
fi
if [[ -d "$resources/Local" ]]; then
  test -s "$resources/Local/model.gguf" && test -x "$resources/Local/bin/llama-completion" || exit 1
fi
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
printf '%s\n' "$app" >build/latest.txt
printf 'Built %s\n' "$app"
