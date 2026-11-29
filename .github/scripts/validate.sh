#!/usr/bin/env bash
# 墨引书法 — 离线合规与工程完整性静态校验。
# 从仓库根目录运行：bash .github/scripts/validate.sh
set -u

SRC="Chirography"
PLIST="$SRC/Info.plist"
PRIVACY="$SRC/PrivacyInfo.xcprivacy"
FAIL=0

check() {
  if [ "$2" -eq 0 ]; then echo "  [PASS] $1"; else echo "  [FAIL] $1"; FAIL=1; fi
}

echo "=== 工程配置 ==="
if grep -q "PRODUCT_BUNDLE_IDENTIFIER: app.chirography" project.yml; then
  echo "  [PASS] Bundle ID = app.chirography"
else
  echo "  [FAIL] Bundle ID 不是 app.chirography"; FAIL=1
fi
if [ -f "$SRC/ChirographyApp.swift" ] && [ -f "$SRC/Resources/StrokeData/stroke_data.json" ]; then
  echo "  [PASS] App 入口与笔顺数据存在"
else
  echo "  [FAIL] 缺少 App 入口或笔顺数据"; FAIL=1
fi

echo
echo "=== 禁用 API / SDK 扫描 ==="
FORBIDDEN=(
  "URLSession" "Alamofire" "AFNetworking" "Firebase" "Crashlytics"
  "AppTrackingTransparency" "ASIdentifierManager" "AdSupport"
  "PKPushRegistry" "PushKit" "registerForRemoteNotifications"
  "BGTaskScheduler" "beginBackgroundTask" "MKNetworkKit"
  "WKWebView" "SFSafariViewController"
)
for pattern in "${FORBIDDEN[@]}"; do
  hits=$(grep -rF --include="*.swift" -l "$pattern" "$SRC" 2>/dev/null || true)
  if [ -n "$hits" ]; then
    echo "  [FAIL] 发现禁用标记 '$pattern':"; echo "$hits" | sed 's/^/        /'
    FAIL=1
  fi
done
if [ "$FAIL" -eq 0 ]; then echo "  [PASS] 无网络/追踪/推送/后台 SDK"; fi

echo
echo "=== Info.plist 敏感权限扫描 ==="
strip_comments() {
  python3 -c "import re,sys; print(re.sub(r'<!--.*?-->','',open(sys.argv[1],encoding='utf-8').read(),flags=re.S))" "$1"
}
PLIST_C=$(strip_comments "$PLIST")
for key in NSAppTransportSecurity NSLocationWhenInUseUsageDescription NSLocationAlwaysAndWhenInUseUsageDescription UIBackgroundModes NSCameraUsageDescription NSMicrophoneUsageDescription NSPhotoLibraryUsageDescription NSContactsUsageDescription NSCalendarsUsageDescription NSBluetoothAlwaysUsageDescription NSUserTrackingUsageDescription LSApplicationQueriesSchemes; do
  if echo "$PLIST_C" | grep -qF "$key"; then
    echo "  [FAIL] Info.plist 含敏感键 $key"; FAIL=1
  fi
done
if echo "$PLIST_C" | grep -qF "ITSAppUsesNonExemptEncryption"; then
  echo "  [PASS] 已声明非加密导出合规"
else
  echo "  [FAIL] 缺少 ITSAppUsesNonExemptEncryption"; FAIL=1
fi

echo
echo "=== 隐私清单 ==="
if grep -q "<false/>" "$PRIVACY"; then echo "  [PASS] NSPrivacyTracking = false"; else echo "  [FAIL] NSPrivacyTracking 非 false"; FAIL=1; fi
if grep -q "NSPrivacyCollectedDataTypes" "$PRIVACY"; then echo "  [PASS] 未收集数据"; else echo "  [FAIL] 缺少 NSPrivacyCollectedDataTypes"; FAIL=1; fi
if grep -q "NSPrivacyAccessedAPICategoryUserDefaults" "$PRIVACY"; then echo "  [PASS] 已声明 UserDefaults 访问原因"; else echo "  [FAIL] 缺少 UserDefaults 访问声明"; FAIL=1; fi

echo
echo "=== 资源与本地化 ==="
python3 - <<'PY' || FAIL=1
import json, os, re, sys
base = 'Chirography/Resources'
data = json.load(open(os.path.join(base, 'StrokeData/stroke_data.json'), encoding='utf-8'))
print(f'  [INFO] 笔顺字数: {len(data)}')
if len(data) < 3500:
    print('  [FAIL] 笔顺数据不足 3500 字'); sys.exit(1)
if len(data['永']) < 5:
    print('  [FAIL] 示例字「永」笔顺异常'); sys.exit(1)
langs = ['en', 'zh-Hans', 'zh-Hant']
keysets = {}
for lang in langs:
    path = os.path.join(base, lang + '.lproj/Localizable.strings')
    keys = set(re.findall(r'^"([^"]+)"\s*=', open(path, encoding='utf-8').read(), re.M))
    keysets[lang] = keys
    print(f'  [INFO] {lang}: {len(keys)} keys')
reference = keysets['en']
for lang in langs[1:]:
    missing = reference - keysets[lang]
    extra = keysets[lang] - reference
    if missing or extra:
        print(f'  [FAIL] {lang} 键不一致 missing={sorted(missing)[:8]} extra={sorted(extra)[:8]}')
        sys.exit(1)
print('  [PASS] 三语本地化键一致')
PY

echo
if [ "$FAIL" -eq 0 ]; then
  echo "RESULT: PASS — 源码与离线声明一致，可提交 GitHub Actions 打包。"
  exit 0
else
  echo "RESULT: FAIL — 请按上述项目修复。"
  exit 1
fi
