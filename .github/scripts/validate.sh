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
# XcodeGen 的 target 没有 `resources:` 字段。写在 resources: 下的资源会被当作
# 未知 key 静默忽略，导致 Assets.xcassets 不编译为 Assets.car、stroke_data.json
# 与 *.lproj 不进 bundle。资源必须放在 sources: 中，由 XcodeGen 按扩展名分配 build phase。
if grep -qE '^[[:space:]]+resources:' project.yml; then
  echo "  [FAIL] project.yml 含 target 级 resources: 字段（XcodeGen 会忽略，资源不进 bundle）"; FAIL=1
else
  echo "  [PASS] project.yml 无 target 级 resources: 字段"
fi
if grep -qE '^[[:space:]]*-[[:space:]]*path: Chirography[[:space:]]*$' project.yml; then
  echo "  [PASS] project.yml 以单一 sources: Chirography 递归纳入全部资源"
else
  echo "  [FAIL] project.yml 未以单一 sources: Chirography 纳入资源（资源可能不进 bundle）"; FAIL=1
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
for key in NSAppTransportSecurity NSLocationWhenInUseUsageDescription NSLocationAlwaysAndWhenInUseUsageDescription UIBackgroundModes NSMicrophoneUsageDescription NSContactsUsageDescription NSCalendarsUsageDescription NSBluetoothAlwaysUsageDescription NSUserTrackingUsageDescription LSApplicationQueriesSchemes; do
  if echo "$PLIST_C" | grep -qF "$key"; then
    echo "  [FAIL] Info.plist 含敏感键 $key"; FAIL=1
  fi
done
# 相机权限为「拍照临摹」所用，允许存在，但必须有用途说明且描述不能为空。
if echo "$PLIST_C" | grep -qF "NSCameraUsageDescription"; then
  python3 - "$PLIST" <<'PY'
import re, sys, plistlib
try:
    with open(sys.argv[1], 'rb') as f:
        plist = plistlib.load(f)
    usage = plist.get('NSCameraUsageDescription', '')
    if not isinstance(usage, str) or len(usage.strip()) < 8:
        print('  [FAIL] NSCameraUsageDescription 用途说明为空或过短')
        sys.exit(1)
    print('  [PASS] 相机权限已声明且含用途说明（拍照临摹，本地处理）')
except Exception as e:
    print(f'  [FAIL] 无法解析 Info.plist 相机用途说明: {e}')
    sys.exit(1)
PY
  if [ $? -ne 0 ]; then FAIL=1; fi
else
  echo "  [INFO] Info.plist 未声明相机权限（拍照临摹不可用，相册导入仍可用）"
fi
# 相册权限为「从相册选照片临摹」所用，必须声明用途；缺失会在选择照片时触发系统隐私崩溃。
if echo "$PLIST_C" | grep -qF "NSPhotoLibraryUsageDescription"; then
  python3 - "$PLIST" <<'PY'
import re, sys, plistlib
try:
    with open(sys.argv[1], 'rb') as f:
        plist = plistlib.load(f)
    usage = plist.get('NSPhotoLibraryUsageDescription', '')
    if not isinstance(usage, str) or len(usage.strip()) < 8:
        print('  [FAIL] NSPhotoLibraryUsageDescription 用途说明为空或过短')
        sys.exit(1)
    print('  [PASS] 相册权限已声明且含用途说明（照片临摹，本地处理）')
except Exception as e:
    print(f'  [FAIL] 无法解析 Info.plist 相册用途说明: {e}')
    sys.exit(1)
PY
  if [ $? -ne 0 ]; then FAIL=1; fi
else
  echo "  [FAIL] Info.plist 缺少 NSPhotoLibraryUsageDescription（相册临摹无法安全使用）"; FAIL=1
fi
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
echo "=== Localizable.strings 语法（模拟 Xcode plist 校验）==="
python3 - <<'PY' || FAIL=1
import os, re, sys
base = 'Chirography/Resources'
entry = re.compile(r'^\s*"(?:\\.|[^"\\])*"\s*=\s*"(?:\\.|[^"\\])*"\s*;\s*(?://.*)?$')
failed = False
total = 0
for lang in ['en', 'zh-Hans', 'zh-Hant']:
    path = os.path.join(base, lang + '.lproj/Localizable.strings')
    try:
        text = open(path, 'rb').read().decode('utf-8-sig')
    except UnicodeDecodeError as exc:
        print(f'  [FAIL] {path} 不是合法 UTF-8: {exc}'); failed = True; continue
    for no, line in enumerate(text.splitlines(), 1):
        s = line.strip()
        if not s or s.startswith('//') or s.startswith('/*') or s.startswith('*'):
            continue
        if not entry.match(line):
            print(f'  [FAIL] {path}:{no} 条目格式非法（缺少分号或转义错误）: {s[:100]}')
            failed = True
        else:
            total += 1
if failed:
    sys.exit(1)
print(f'  [PASS] 三语 .strings 共 {total} 条，语法全部合法')
PY
if command -v plutil >/dev/null 2>&1; then
  for f in Chirography/Resources/*.lproj/Localizable.strings; do
    if plutil -lint "$f" >/dev/null 2>&1; then
      echo "  [PASS] plutil -lint $f"
    else
      echo "  [FAIL] plutil -lint $f"; FAIL=1
    fi
  done
else
  echo "  [INFO] 本机无 plutil，已用 Python 严格解析替代"
fi

echo
echo "=== App 显示名本地化（InfoPlist.strings）==="
python3 - <<'PY' || FAIL=1
import os, re, sys
base = 'Chirography/Resources'
entry = re.compile(r'^\s*"(?:\\.|[^"\\])*"\s*=\s*"(?:\\.|[^"\\])*"\s*;\s*(?://.*)?$')
expected = {
    'en':      ('Chirography', 'Chirography'),
    'zh-Hans': ('墨引书法',    '墨引书法'),
    'zh-Hant': ('墨引書法',    '墨引書法'),
}
issues = []
for lang, (want_display, want_appname) in expected.items():
    ip = os.path.join(base, lang + '.lproj/InfoPlist.strings')
    if not os.path.isfile(ip):
        issues.append(f'缺少 {ip}（该语言下桌面名会回退为 Info.plist 的中文名）')
        continue
    try:
        text = open(ip, 'rb').read().decode('utf-8-sig')
    except UnicodeDecodeError as exc:
        issues.append(f'{ip} 不是合法 UTF-8: {exc}')
        continue
    values = {}
    for no, line in enumerate(text.splitlines(), 1):
        s = line.strip()
        if not s or s.startswith('//') or s.startswith('/*') or s.startswith('*'):
            continue
        if not entry.match(line):
            issues.append(f'{ip}:{no} 条目格式非法: {s[:80]}')
            continue
        m = re.match(r'^\s*"([^"]+)"\s*=\s*"([^"]*)"\s*;', line)
        if m:
            values[m.group(1)] = m.group(2)
    got = values.get('CFBundleDisplayName')
    if got != want_display:
        issues.append(f'{ip} CFBundleDisplayName={got!r}，应为 {want_display!r}')
    # 与 App 内部名称保持一致，避免桌面名与界面标题不一致。
    loc = os.path.join(base, lang + '.lproj/Localizable.strings')
    lm = re.search(r'^"app\.name"\s*=\s*"([^"]+)"', open(loc, encoding='utf-8').read(), re.M)
    if not lm or lm.group(1) != want_appname:
        issues.append(f'{lang} app.name 与桌面显示名不一致')
for issue in issues:
    print('  [FAIL]', issue)
if issues:
    sys.exit(1)
print('  [PASS] 三语桌面显示名齐全且与 App 内部名称一致')
PY
if command -v plutil >/dev/null 2>&1; then
  for f in Chirography/Resources/*.lproj/InfoPlist.strings; do
    if plutil -lint "$f" >/dev/null 2>&1; then
      echo "  [PASS] plutil -lint $f"
    else
      echo "  [FAIL] plutil -lint $f"; FAIL=1
    fi
  done
else
  echo "  [INFO] 本机无 plutil，已用 Python 严格解析替代"
fi

echo
echo "=== 启动页配置 ==="
python3 - <<'PY' || FAIL=1
import re, sys
info = open('Chirography/Info.plist', encoding='utf-8').read()
# 最低支持 iOS 16，直接用 UILaunchScreen，不再依赖 LaunchScreen.storyboard 是否进 bundle。
if '<key>UILaunchScreen</key>' not in info:
    print('  [FAIL] Info.plist 缺少 UILaunchScreen'); sys.exit(1)
if '<key>UILaunchStoryboardName</key>' in info:
    print('  [FAIL] Info.plist 仍有 UILaunchStoryboardName，可能触发 TestFlight 90476'); sys.exit(1)
print('  [PASS] 使用 UILaunchScreen，不依赖 storyboard 资源')
PY

echo
echo "=== AppIcon 资源集 ==="
python3 - <<'PY' || FAIL=1
import json, os, re, struct, sys
asset = 'Chirography/Resources/Assets.xcassets/AppIcon.appiconset'
contents = json.load(open(os.path.join(asset, 'Contents.json'), encoding='utf-8'))
entries = {item.get('filename'): item for item in contents.get('images', []) if item.get('filename')}
required = {
    'icon-120.png': (120, 120),
    'icon-180.png': (180, 180),
    'icon-76.png': (76, 76),
    'icon-152.png': (152, 152),
    'icon-167.png': (167, 167),
    'icon-1024.png': (1024, 1024),
}
issues = []
for name, expected in required.items():
    path = os.path.join(asset, name)
    if name not in entries:
        issues.append(f'Contents.json 缺少 {name} 条目'); continue
    if not os.path.isfile(path):
        issues.append(f'缺少图标文件 {name}'); continue
    with open(path, 'rb') as fh:
        header = fh.read(24)
    if len(header) < 24 or header[:8] != b'\x89PNG\r\n\x1a\n':
        issues.append(f'{name} 不是合法 PNG'); continue
    width, height = struct.unpack('>II', header[16:24])
    if (width, height) != expected:
        issues.append(f'{name} 尺寸为 {width}x{height}，应为 {expected[0]}x{expected[1]}')
info = open('Chirography/Info.plist', encoding='utf-8').read()
if not re.search(r'<key>CFBundleIconName</key>\s*<string>AppIcon</string>', info):
    issues.append('Info.plist 缺少 CFBundleIconName = AppIcon')
for issue in issues:
    print('  [FAIL]', issue)
if issues:
    sys.exit(1)
print('  [PASS] AppIcon 尺寸齐全，CFBundleIconName 正确')
PY

echo
echo "=== Swift 静态风险扫描 ==="
python3 - <<'PY' || FAIL=1
import os, re, sys
root = 'Chirography'
decl = re.compile(r'\blet\s+([A-Za-z_]\w*)\s*=')
issues = []
for dirpath, _, files in os.walk(root):
    for name in files:
        if not name.endswith('.swift'):
            continue
        path = os.path.join(dirpath, name)
        text = open(path, encoding='utf-8').read()
        for match in decl.finditer(text):
            var = match.group(1)
            pos = match.end()
            depth = 0
            end = pos
            # 只扫描「=」之后到本语句结束（括号闭合后的换行） between pos and end.
            while end < len(text):
                ch = text[end]
                if ch == '{' and depth == 0:
                    break
                if ch in '([{':
                    depth += 1
                elif ch in ')]}':
                    depth -= 1
                elif ch == '\n' and depth <= 0:
                    break
                end += 1
            initializer = text[pos:end]
            if re.search(r'(?<![\w.])' + re.escape(var) + r'\s*[\.\[]', initializer):
                line = text.count('\n', 0, match.start()) + 1
                issues.append(f'{path}:{line} 在 {var} 的初始化表达式中引用了自身（Swift 编译错误）')
for issue in issues:
    print('  [FAIL]', issue)
if issues:
    sys.exit(1)
print('  [PASS] 未发现变量初始化自引用')
PY

echo
echo "=== Shell 变量插值全角标点扫描 ==="
python3 - <<'PY' || FAIL=1
import re, os, sys
issues = []
# bash 在 UTF-8 locale 下会把 $VAR 后紧跟的多字节字符并入变量名，
# set -u 时报 "VAR：unbound variable"（本次 CI 故障根因）。必须用 ${VAR}。
paths = []
for dp, _, files in os.walk('.github'):
    for f in files:
        paths.append(os.path.join(dp, f))
for dp, _, files in os.walk('Scripts'):
    for f in files:
        paths.append(os.path.join(dp, f))
for p in paths:
    try:
        lines = open(p, encoding='utf-8').read().splitlines()
    except Exception:
        continue
    for i, line in enumerate(lines, 1):
        for m in re.finditer(r'\$([A-Za-z_][A-Za-z0-9_]*)([^\x00-\x7F])', line):
            issues.append(f'{p}:{i} ${m.group(1)} 后紧跟全角字符「{m.group(2)}」，应改为 ${{{m.group(1)}}}')
for issue in issues:
    print('  [FAIL]', issue)
if issues:
    sys.exit(1)
print('  [PASS] 无 $VAR 紧跟全角字符的写法')
PY

echo
echo "=== Swift UIKit / CoreGraphics 编译风险扫描 ==="
python3 - <<'PY' || FAIL=1
import os, re, sys
root = 'Chirography'
issues = []

def rel(line_no, path, msg):
    issues.append(f'{path}:{line_no} {msg}')

for dirpath, _, files in os.walk(root):
    for name in files:
        if not name.endswith('.swift'):
            continue
        path = os.path.join(dirpath, name)
        lines = open(path, encoding='utf-8').read().splitlines()
        for i, line in enumerate(lines):
            code = line.split('//', 1)[0]

            # 1) 自定义 InkColor 无 cgColor 成员，必须用 .uiColor.cgColor。
            #    先收集形如 `let color = stroke.inkColor` 或 `let color = <x>.inkColor` 的别名，
            #    再检查后续是否对其直接 .cgColor。
            m = re.search(r'\blet\s+(\w+)\s*=\s*[\w.]*\.inkColor\s*$', code)
            if m:
                alias = m.group(1)
                for j in range(i + 1, min(i + 8, len(lines))):
                    if re.search(r'\b' + re.escape(alias) + r'\.cgColor\b', lines[j].split('//', 1)[0]):
                        rel(i + 1, path, f'{alias} 是 InkColor（无 cgColor 成员），应改为 .uiColor.cgColor')
                        break

            # 2) 直接对 .inkColor 取 cgColor。
            if re.search(r'\.inkColor\.cgColor\b', code):
                rel(i + 1, path, 'InkColor 无 cgColor 成员，应改为 .uiColor.cgColor')

            # 3) CGContext 没有 stroke(CGPath) 重载；传 CGMutablePath/CGPath 会编译失败。
            #    允许 context.stroke(rect) / context.strokePath()。
            if re.search(r'\.stroke\(\s*\w*(path|Path)\b', code):
                rel(i + 1, path, 'CGContext 无 stroke(CGPath) 重载，应使用 addPath + strokePath')

            # 4) coalescedTouches(for:) 返回 [UITouch]?，必须解包后才能取 isEmpty / 下标。
            if 'coalescedTouches' in code:
                rhs = code.split('coalescedTouches', 1)[1]
                if '??' not in rhs and 'if let' not in code and 'guard let' not in code:
                    rel(i + 1, path, 'coalescedTouches(for:) 返回可选数组，需 ?? 或 if let 解包')

            # 5) Xcode 27 SDK 的 UIFontDescriptor.SymbolicTraits 没有 traitTight / traitLoose。
            #    字体回退只用 systemFont(weight:) 与 italicSystemFont。
            if re.search(r'\.trait(Tight|Loose)\b', code):
                rel(i + 1, path, 'UIFontDescriptor.SymbolicTraits 无 traitTight/traitLoose，改用 systemFont(weight:)')

            # 6) UIImage 没有 draw(in:alpha:) 重载；带 alpha 必须是 draw(in:blendMode:alpha:)。
            #    本次 CI 编译错误根因：PhotoGuideRenderer 误用 draw(in:alpha:)。
            if re.search(r'\.draw\(\s*in:\s*[^)]*,\s*alpha:', code) and 'blendMode' not in code:
                rel(i + 1, path, 'UIImage 无 draw(in:alpha:) 重载，须用 draw(in:blendMode:alpha:) 或 draw(in:)')

            # 7) SwiftUI 没有 frame(width:/height:) 与 min/max/ideal 混用的重载。
            #    本次 CI 编译错误根因：PhotoExportToggle 误用 frame(width:minHeight:)。
            if (re.search(r'\.frame\(\s*(width|height)\s*:', code)
                    and re.search(r',\s*(minWidth|minHeight|maxWidth|maxHeight|idealWidth|idealHeight)\s*:', code)):
                rel(i + 1, path, 'SwiftUI 不能混用 frame(width:/height:) 与 min/max/ideal，改用完整尺寸或只用一组')

for issue in issues:
    print('  [FAIL]', issue)
if issues:
    sys.exit(1)
print('  [PASS] 未发现 UIKit/CoreGraphics 已知编译风险模式')
PY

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
# 关键回归：原始 hanzi-writer-data 里 9 个字含浮点坐标（如 743.75）。
# Swift 解码模型若用 [[[Int]]]，任何一个浮点都会让整份 JSON 解码失败，
# 导致所有字的笔顺都查不到。必须确认 Swift 侧用 Double 解码。
store_src = open('Chirography/Services/StrokeOrderStore.swift', encoding='utf-8').read()
if '[[[Double]]]' not in store_src or 'decode([String: [[[Double]]]].self' not in store_src:
    print('  [FAIL] StrokeOrderStore 未按 Double 解码笔顺坐标（浮点字会导致整份解码失败）'); sys.exit(1)
float_chars = []
for ch, strokes in data.items():
    for stroke in strokes:
        for point in stroke:
            if any(isinstance(v, float) and not v.is_integer() for v in point[:2]):
                float_chars.append(ch); break
print(f'  [INFO] 含浮点坐标的字: {len(float_chars)} (需 Double 解码)')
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
echo "=== 新增资源与本地化完整性 ==="
python3 - <<'PY' || FAIL=1
import os, re, sys, json
issues = []
# 1) 新增资源文件必须存在且为空/合法。
required = [
    'Chirography/Resources/Copybooks/copybooks.json',
    'Chirography/Resources/Copybooks/westernCopybooks.json',
    'Chirography/Resources/Gallery/featuredWorks.json',
    'Chirography/Resources/Legal/privacy.txt',
    'Chirography/Resources/Legal/terms.txt',
    'Chirography/Resources/Legal/guide.txt',
    'Chirography/Resources/Legal/privacy_en.txt',
    'Chirography/Resources/Legal/terms_en.txt',
    'Chirography/Resources/Legal/guide_en.txt',
    # 内置书法字体：漏同步会导致真机所有书体回退系统字体（用户反馈「不同步」）。
    'Chirography/Resources/Fonts/ZhiMangXing.ttf',
    'Chirography/Resources/Fonts/MaShanZheng.ttf',
    'Chirography/Resources/Fonts/LiuJianMaoCao.ttf',
    'Chirography/Resources/Fonts/LongCang.ttf',
    'Chirography/Resources/Fonts/ZCOOLXiaoWei.ttf',
    'Chirography/Resources/Fonts/OFL.txt',
]
for p in required:
    if not os.path.isfile(p) or os.path.getsize(p) == 0:
        issues.append(f'缺少或空文件: {p}')
# 字帖库结构校验 + 六个重点分类的数量下限
try:
    lib = json.load(open(required[0], encoding='utf-8'))
    books = lib.get('books', [])
    if len(books) < 5:
        issues.append('字帖库条目不足 5 条')
    if len(set(b['id'] for b in books)) != len(books):
        issues.append('字帖库存在重复 id')
    if len(set(b['text'] for b in books)) != len(books):
        issues.append('字帖库存在重复 text')
    from collections import Counter
    counts = Counter(b.get('category') for b in books)
    thresholds = {
        '基础入门': 100, '常用汉字': 200, '经典法帖': 100,
        '宋词名篇': 100, '明清诗歌': 100, '对联佳句': 150,
    }
    for cat, minimum in thresholds.items():
        if counts.get(cat, 0) < minimum:
            issues.append(f'字帖库分类「{cat}」只有 {counts.get(cat, 0)} 条，应至少 {minimum} 条')
    if sum(1 for b in books if '春联' in b.get('title', '')) < 50:
        issues.append('对联佳句中的春联不足 50 条')
except Exception as e:
    issues.append(f'字帖库 JSON 非法: {e}')
# 书展内置作品：100+ 公有领域文本，id/uuid/text 均需唯一
try:
    featured = json.load(open(required[2], encoding='utf-8')).get('works', [])
    if len(featured) < 100:
        issues.append(f'书展内置作品只有 {len(featured)} 条，应至少 100 条')
    if len(set(w['id'] for w in featured)) != len(featured):
        issues.append('书展内置作品存在重复 id')
    if len(set(w['uuid'] for w in featured)) != len(featured):
        issues.append('书展内置作品存在重复 uuid')
    if len(set(w['text'] for w in featured)) != len(featured):
        issues.append('书展内置作品存在重复 text')
except Exception as e:
    issues.append(f'书展内置作品 JSON 非法: {e}')
# Latin 字帖库：结构、书体与动态本地化键必须完整。
try:
    wlib = json.load(open('Chirography/Resources/Copybooks/westernCopybooks.json', encoding='utf-8'))
    books = wlib.get('books', [])
    if len(books) < 12:
        issues.append('Latin 字帖库条目不足 12 条')
    valid_styles = {'roman', 'uncial', 'gothic', 'italic', 'copperplate', 'modern'}
    en_text = open('Chirography/Resources/en.lproj/Localizable.strings', encoding='utf-8').read()
    en_keys = set(re.findall(r'^"([^"]+)"\s*=', en_text, re.M))
    for book in books:
        for field in ['id', 'title', 'categoryKey', 'style', 'level', 'text', 'descKey']:
            if field not in book:
                issues.append(f"Latin 字帖条目缺少 {field}: {book.get('id', '?')}")
        if book.get('style') not in valid_styles:
            issues.append(f"Latin 字帖书体非法: {book.get('id')} -> {book.get('style')}")
        for key in [book.get('categoryKey'), book.get('descKey')]:
            if key and key not in en_keys:
                issues.append(f'Latin 字帖引用了未本地化的键: {key}')
except Exception as e:
    issues.append(f'Latin 字帖库 JSON 非法: {e}')
# 2) Face ID 用途说明必须与生物识别开关同时存在。
info = open('Chirography/Info.plist', encoding='utf-8').read()
if 'NSFaceIDUsageDescription' not in info:
    issues.append('Info.plist 缺少 NSFaceIDUsageDescription')
# 字体文件必须是有效 TTF，且全部在 Info.plist UIAppFonts 注册。
font_dir = 'Chirography/Resources/Fonts'
for ttf in ['ZhiMangXing.ttf', 'MaShanZheng.ttf', 'LiuJianMaoCao.ttf',
            'LongCang.ttf', 'ZCOOLXiaoWei.ttf']:
    fp = f'{font_dir}/{ttf}'
    if os.path.isfile(fp):
        with open(fp, 'rb') as fh:
            magic = fh.read(4)
        if magic not in (b'\x00\x01\x00\x00', b'OTTO', b'true'):
            issues.append(f'字体文件非有效 TTF: {ttf} (magic={magic.hex()})')
        if ttf not in info:
            issues.append(f'Info.plist UIAppFonts 未注册字体: {ttf}')
# 3) 代码中所有 L("key") 必须在三语中都有定义。
defined = {}
base = 'Chirography/Resources'
for lang in ['en', 'zh-Hans', 'zh-Hant']:
    text = open(f'{base}/{lang}.lproj/Localizable.strings', encoding='utf-8').read()
    defined[lang] = set(re.findall(r'^"([^"]+)"\s*=', text, re.M))
used = set()
for dp, _, fs in os.walk('Chirography'):
    for f in fs:
        if f.endswith('.swift'):
            s = open(os.path.join(dp, f), encoding='utf-8').read()
            used.update(re.findall(r'L\("([^"]+)"\)', s))
for lang, keys in defined.items():
    missing = used - keys
    if missing:
        issues.append(f'{lang} 缺少 {len(missing)} 个 key: {sorted(missing)[:6]}')
for issue in issues:
    print('  [FAIL]', issue)
if issues:
    sys.exit(1)
print(f'  [PASS] 新增资源齐全，三语覆盖代码全部 {len(used)} 个 key')
PY

echo
if [ "$FAIL" -eq 0 ]; then
  echo "RESULT: PASS — 源码与离线声明一致，可提交 GitHub Actions 打包。"
  exit 0
else
  echo "RESULT: FAIL — 请按上述项目修复。"
  exit 1
fi
