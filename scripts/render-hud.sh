#!/bin/bash
# Renders every HUD surface to PNGs via the HUDRenderTests harness and opens
# the output folder. The render directory is opt-in inside the test, and
# xcodebuild cannot pass environment variables to hosted tests, so this
# patches the generated .xctestrun plist instead of relying on a scheme.
set -euo pipefail

RENDER_DIR="${1:-/tmp/hud-render}"
PROJECT="AppleWispr.xcodeproj"
SCHEME="AppleWispr"

rm -rf "$RENDER_DIR"
mkdir -p "$RENDER_DIR"

xcodebuild build-for-testing -project "$PROJECT" -scheme "$SCHEME" \
  -destination 'platform=macOS' > /dev/null

XCTESTRUN=$(find ~/Library/Developer/Xcode/DerivedData/AppleWispr-*/Build/Products \
  -name "*.xctestrun" -print | head -1)

python3 - "$XCTESTRUN" "$RENDER_DIR" << 'PYEOF'
import plistlib, sys
path, render_dir = sys.argv[1], sys.argv[2]
data = plistlib.load(open(path, 'rb'))
for target, config in data.items():
    if 'Tests' in target and isinstance(config, dict):
        env = config.get('EnvironmentVariables', {})
        env['APPLEWISPR_RENDER_DIR'] = render_dir
        config['EnvironmentVariables'] = env
plistlib.dump(data, open(path, 'wb'))
PYEOF

xcodebuild test-without-building -xctestrun "$XCTESTRUN" \
  -destination 'platform=macOS' -only-testing:AppleWisprTests/HUDRenderTests \
  | grep -E "\*\* TEST" || true

ls -la "$RENDER_DIR"
open "$RENDER_DIR"
