#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build
out=$(mktemp -d "$PWD/build/tests-XXXXXX")
mkdir -p "$out/home" "$out/tmp"
sed '/^@main struct PaperAidApp:/,/^}/d' Sources/App.swift >"$out/Views.swift"
for suite in CheckRC Reasons; do
  db="$out/$suite-library"
  mkdir "$db"
  xcrun swiftc -swift-version 5 -parse-as-library \
    Sources/{Engine,Automation,Routing,Folder,Store,Experience,Semantic,Prototype}.swift \
    "$out/Views.swift" Tests/Mock.swift "Tests/$suite.swift" -o "$out/$suite" \
    -framework WebKit -framework SwiftUI -framework AppKit -framework PDFKit \
    -framework NaturalLanguage -framework Security -framework CryptoKit
  HOME="$out/home" CFFIXED_USER_HOME="$out/home" TMPDIR="$out/tmp" \
    PAPERAID_LIBRARY_PATH="$db" PAPERAID_DEEPSEEK_KEY=isolated-fixture \
    DEEPSEEK_API_KEY="" PAPERAID_FOLDER_TEST_OFFLINE=1 \
    "$out/$suite" "$db" "$PWD/Sources/Web"
done
