#!/bin/zsh
# 一条命令跑完整 UI 测试：创建/启动专属 iPhone Duo 模拟器 → ax 展开姿态 →
# 跑 TokenGaugeUITests 全量 → 关闭模拟器。
#
# 姿态依赖的 testOpenScreenshots 在闭合姿态下会 XCTSkip；本脚本会先尝试
# 用 ax pose open 展开。ax 需要 Mac 已解锁且 Device Hub 窗口可见。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEVICE_NAME="${TOKENGAUGE_SIM_NAME:-TokenGauge UI Duo}"
DEVICE_TYPE="${TOKENGAUGE_SIM_TYPE:-$(xcrun simctl list devicetypes | sed -nE 's/.*iPhone Duo \((com\.apple\.CoreSimulator\.SimDeviceType\.[^)]+)\).*/\1/p' | head -1)}"
RUNTIME="${TOKENGAUGE_SIM_RUNTIME:-$(xcrun simctl list runtimes | awk '/iOS/ {print $NF}' | tail -1)}"
DERIVED="${DERIVED_DATA_PATH:-$ROOT/DerivedData}"
RESULT="$ROOT/.verify/ui-full.xcresult"

if [[ -z "$DEVICE_TYPE" || -z "$RUNTIME" ]]; then
  echo "找不到 iPhone Duo 设备类型或 iOS 运行时。" >&2
  exit 1
fi

mkdir -p "$ROOT/.verify"
rm -rf "$RESULT"

UDID="$(xcrun simctl list devices available | sed -nE "s/^ *${DEVICE_NAME} \(([0-9A-F-]{36})\).*/\1/p" | head -1)"
if [[ -z "$UDID" ]]; then
  UDID="$(xcrun simctl create "$DEVICE_NAME" "$DEVICE_TYPE" "$RUNTIME")"
fi

cleanup() {
  xcrun simctl shutdown "$UDID" >/dev/null 2>&1 || true
}
trap cleanup EXIT INT TERM

xcrun simctl boot "$UDID" >/dev/null 2>&1 || true
xcrun simctl bootstatus "$UDID" -b

if command -v ax >/dev/null 2>&1; then
  open -a DeviceHub >/dev/null 2>&1 || true
  sleep 2
  ax select "$UDID" >/dev/null 2>&1 || true
  if ax pose open >/dev/null 2>&1; then
    echo "Duo 已展开，testOpenScreenshots 将正常执行。"
  else
    echo "警告：ax 无法切换到展开姿态（Mac 锁屏或 Device Hub 窗口不可见）；testOpenScreenshots 会跳过。" >&2
  fi
else
  echo "警告：未找到 ax；testOpenScreenshots 会按姿态跳过。" >&2
fi

cd "$ROOT"
xcodegen generate

exit_code=0
xcodebuild test \
  -project TokenGauge.xcodeproj \
  -scheme TokenGauge \
  -destination "platform=iOS Simulator,id=$UDID" \
  -derivedDataPath "$DERIVED" \
  -only-testing:TokenGaugeUITests \
  -resultBundlePath "$RESULT" || exit_code=$?

echo "结果包：$RESULT"
exit $exit_code
