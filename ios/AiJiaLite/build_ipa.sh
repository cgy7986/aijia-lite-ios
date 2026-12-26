#!/bin/bash
# macOS 本地一键出包：生成工程 -> 编译 -> 未签名 IPA
set -e
cd "$(dirname "$0")"
if ! command -v xcodegen >/dev/null 2>&1; then
  echo "未找到 xcodegen，请先执行: brew install xcodegen"
  exit 1
fi
bash ci_build.sh
echo "成品: $(pwd)/AiJiaLite-unsigned.ipa"
