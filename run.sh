#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
TOOLS="$ROOT/tools/dos"
CONF="$ROOT/dosbox.conf"

need_dosbox() {
    echo "未找到 DOSBox。请先安装：" >&2
    echo "  sudo apt install dosbox" >&2
    exit 1
}

run_dosbox() {
    local -a cmd=("$@")
    if command -v dosbox >/dev/null 2>&1; then
        dosbox "${cmd[@]}"
    elif flatpak list --app 2>/dev/null | grep -q com.dosbox.DOSBox; then
        flatpak run --filesystem="$ROOT" com.dosbox.DOSBox "${cmd[@]}"
    else
        need_dosbox
    fi
}

if [[ ! -f "$TOOLS/MASM.EXE" || ! -f "$TOOLS/LINK.EXE" ]]; then
    echo "缺少 MASM 工具链，正在下载到 tools/dos/ ..." >&2
    mkdir -p "$TOOLS"
    for f in MASM.EXE LINK.EXE DEBUG.EXE; do
        curl -fsSL -o "$TOOLS/$f" "https://raw.githubusercontent.com/mingzhe0302/8086/main/$f"
    done
fi

# -noautoexec: 跳过 config 里的 autoexec，避免卡在命令行提示符
# 单窗口：先编译，再直接启动 firework.exe
echo "==> 编译并启动烟花（Esc 退出）"
run_dosbox -conf "$CONF" -noautoexec \
    -c "mount c $ROOT" \
    -c "c:" \
    -c "set PATH=c:\\tools\\dos;%PATH%" \
    -c "masm firework.asm;" \
    -c "link firework.obj;" \
    -c "firework.exe"
