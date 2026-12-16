#!/bin/bash
# Reject orphan sources, unreferenced images, and identifiers that would
# collide with the existing Lemon app. Linker dead-stripping is enabled
# on the Release configuration.
set -euo pipefail

root="$(cd "$(dirname "$0")/../.." && pwd)"
project="$root/Qingling/Qingling.xcodeproj/project.pbxproj"
cd "$root"

if [[ ! -f "$project" ]]; then
  echo "missing $project"
  exit 1
fi

fail=0
note() {
  echo "check: $1"
  fail=1
}

while IFS= read -r file; do
  rel="${file#Qingling/}"
  if ! grep -q "$rel" "$project"; then
    note "source is not in the Xcode project: $rel"
  fi
done < <(find Qingling -type f \( -name '*.swift' -o -name '*.c' -o -name '*.h' \) | sort)

if grep -R -n -E \
  --include='*.swift' --include='*.c' --include='*.h' --include='*.plist' \
  --include='*.entitlements' --include='*.pbxproj' \
  'com\.tencent|LemonDaemon|Tencent Lemon' Qingling; then
  note "found a Lemon/Tencent identifier"
fi

if grep -R -n -E --include='*.swift' '#available\(|import WebKit|WKWebView|UIWebView' Qingling; then
  note "found a compatibility shim or web view"
fi

if grep -R -n -E --include='*.swift' 'removeItem\(|unlink\(' Qingling; then
  note "found a direct delete"
fi

if [[ -e Qingling/Package.swift || -e Qingling/Podfile || -e Qingling/Cartfile ]]; then
  note "third-party package manifest is present"
fi

grep -q 'MARKETING_VERSION = "\{0,1\}1.0.0"\{0,1\};' "$project" || note "marketing version is not 1.0.0"
grep -q 'MACOSX_DEPLOYMENT_TARGET = "\{0,1\}27.0"\{0,1\};' "$project" || note "deployment target is not 27.0"
grep -q 'io.github.xiangruo2026.qingling' "$project" || note "app bundle id missing"
grep -q 'qingling' Qingling/Info.plist || note "url scheme missing"
if grep -q 'LSUIElement' Qingling/Info.plist; then
  note "menu bar agent flag is set"
fi
grep -q 'clean-rules.json' "$project" || note "clean rules are not in the project"

app_count="$(grep -c 'com.apple.product-type.application' "$project" || true)"
ext_count="$(grep -c 'com.apple.product-type.app-extension' "$project" || true)"
target_count="$(grep -c 'isa = PBXNativeTarget;' "$project" || true)"
if [[ "$app_count" != "1" || "$ext_count" != "0" || "$target_count" != "1" ]]; then
  note "expected one app target and no extension (app=$app_count ext=$ext_count targets=$target_count)"
fi

python3 - <<'PY' || note "asset catalog check failed"
import json, pathlib, sys
root = pathlib.Path("Qingling")
swift = "\n".join(path.read_text(errors="ignore") for path in root.rglob("*.swift"))
for contents in root.rglob("*.imageset/Contents.json"):
    name = contents.parent.name.removesuffix(".imageset")
    if name not in swift:
        print(f"imageset {name} is not referenced by Swift")
        sys.exit(1)
    data = json.loads(contents.read_text())
    named = {image.get("filename") for image in data.get("images", []) if image.get("filename")}
    for child in contents.parent.iterdir():
        if child.name == "Contents.json":
            continue
        if child.name not in named:
            print(f"{child} is not listed in Contents.json")
            sys.exit(1)
for contents in root.rglob("*.appiconset/Contents.json"):
    data = json.loads(contents.read_text())
    named = {image.get("filename") for image in data.get("images", []) if image.get("filename")}
    for child in contents.parent.iterdir():
        if child.name == "Contents.json":
            continue
        if child.name not in named:
            print(f"{child} is not listed in Contents.json")
            sys.exit(1)
rules = root / "Rules" / "clean-rules.json"
json.loads(rules.read_text())
PY

if [[ "$fail" != "0" ]]; then
  exit 1
fi
echo "unused-resource check passed"
