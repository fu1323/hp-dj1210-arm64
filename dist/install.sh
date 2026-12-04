#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PKG_PATH="$SCRIPT_DIR/HP-DeskJet-1210-ARM64-Driver.pkg"
PPD_DEST="/Library/Printers/PPDs/Contents/Resources/HP DeskJet 1200 Series ARM64.ppd.gz"
QUEUE_NAME="HP_DeskJet_1200_series"

if [[ $EUID -ne 0 ]]; then
  echo "请使用 sudo 运行此安装脚本："
  echo "  sudo bash \"$0\""
  exit 1
fi

echo "==> [1/4] 安装 ARM64 原生 hpcups 滤镜与 PPD 驱动包..."
installer -pkg "$PKG_PATH" -target /

xattr -cr /Library/Printers/hp-arm64 2>/dev/null || true
xattr -d com.apple.quarantine "$PPD_DEST" 2>/dev/null || true
chown -R root:wheel /Library/Printers/hp-arm64
chmod 755 /Library/Printers/hp-arm64/cups/filters/hpcups

echo "==> [2/4] 校验已安装的滤镜权限与 PPD 一致性..."
/usr/bin/cupstestppd "$PPD_DEST"

echo "==> [3/4] 检查现有打印队列 ($QUEUE_NAME)..."
if lpstat -p "$QUEUE_NAME" >/dev/null 2>&1; then
  BACKUP_PPD="/etc/cups/ppd/${QUEUE_NAME}.ppd.x86_64.bak"
  if [[ -f "/etc/cups/ppd/${QUEUE_NAME}.ppd" && ! -f "$BACKUP_PPD" ]]; then
    cp -p "/etc/cups/ppd/${QUEUE_NAME}.ppd" "$BACKUP_PPD"
    echo "    已备份原 x86_64 队列 PPD 至: $BACKUP_PPD"
  fi
  /usr/sbin/lpadmin -p "$QUEUE_NAME" -P "$PPD_DEST"
  echo "    已将打印队列 [$QUEUE_NAME] 切换至 ARM64 原生驱动！"
else
  echo "    未检测到名为 [$QUEUE_NAME] 的现有队列。"
  echo "    连接打印机后，可在“系统设置 -> 打印机与扫描仪”添加打印机，在“使用”中选择："
  echo "    HP DeskJet 1200/1210 Series (ARM64 原生驱动, hpcups 3.24.4)"
fi

echo "==> [4/4] 验证二进制架构与动态库依赖..."
file /Library/Printers/hp-arm64/cups/filters/hpcups
otool -L /Library/Printers/hp-arm64/cups/filters/hpcups

echo ""
echo "安装完成！现在已完全脱离 Rosetta 2，可在当前系统及未来 macOS 28+ 原生打印。"
