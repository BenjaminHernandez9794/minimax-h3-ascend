#!/usr/bin/env bash
# 模型下载（hf-mirror 分片并行，实测 ~40MB/s，支持断点续传）
# 用法:
#   bash scripts/download_models.sh                       # 默认清单 model_lists/ascend.txt（约 121GB，含 Ref2VA 与无审查文本编码器）
#   bash scripts/download_models.sh --lowvram             # 低配档（约 61GB：精简版主模型+文本编码器+VAE+LoRA，32GB 单卡可用）
#   bash scripts/download_models.sh --lowvram --with ref2va,heretic   # 低配档再加 Ref2VA 主模型与无审查文本编码器
#   bash scripts/download_models.sh -l my_models.txt      # 指定模型清单（可多次 -l）
#   bash scripts/download_models.sh --with pruned --without heretic,ref2va
#   bash scripts/download_models.sh --dry-run             # 只列出要下载的文件
#   bash scripts/download_models.sh --help                # 全部参数
# 清单格式见 model_lists/README.md。其余参数原样传给 scripts/dl_models.py。
set -euo pipefail
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
COMFY_HOME="${COMFY_HOME:-$(cat "$REPO_DIR/.comfy_home" 2>/dev/null || true)}"
COMFY_HOME="${COMFY_HOME:-/mnt/workspace/ComfyUI}"
export COMFY_HOME

ARGS=()
DRY_RUN=0
for a in "$@"; do
    case "$a" in
        --lowvram)
            echo "=== 低配档：精简版主模型（21GB）替代完整版（34GB），不下载 Ref2VA（21GB）与无审查文本编码器（26GB）==="
            ARGS+=(--without full,ref2va,heretic --with pruned) ;;
        --dry-run|-n) DRY_RUN=1; ARGS+=("$a") ;;
        *) ARGS+=("$a") ;;
    esac
done

echo "模型将下载到: $COMFY_HOME/models"
python3 "$REPO_DIR/scripts/dl_models.py" ${ARGS[@]+"${ARGS[@]}"}

# 下载后把 VOSR2 的 DINOv2-L .pth 转成节点要的 safetensors（无则 no-op；缺 torch 时自动跳过）。
# 用能 import torch 的 python；优先 $PYTHON，其次当前 python3。
if [ "$DRY_RUN" = 0 ] && [ -f "$REPO_DIR/scripts/convert_vosr2_dinov2.py" ]; then
    PY="${PYTHON:-python3}"
    if "$PY" -c "import torch, safetensors" >/dev/null 2>&1; then
        "$PY" "$REPO_DIR/scripts/convert_vosr2_dinov2.py" || true
    elif [ -d "$COMFY_HOME/models/vosr2" ]; then
        echo "[提示] 当前 python 无 torch，跳过 DINOv2 预转换；用 ComfyUI 的 python 运行："
        echo "       COMFY_HOME=$COMFY_HOME <ComfyUI的python> $REPO_DIR/scripts/convert_vosr2_dinov2.py"
        echo "       （不转也行，VOSR2 节点首次运行会自己转，但要联网）"
    fi
fi
