#!/usr/bin/env bash
# =============================================================
# MiniMax-H3 on NVIDIA 一键部署脚本（原生 ComfyUI，不打昇腾补丁）
# 适用: RTX 4090 / 5090 等 N 卡（CUDA）
# 用法: bash scripts/setup_nvidia.sh [--comfy-home DIR] [--gh-proxy URL] [--cuda cu124|cu128|...] [--nodes LIST] [--no-install-uv]
#   --comfy-home DIR ComfyUI 安装目录（默认 ~/ComfyUI，也可用环境变量 COMFY_HOME）；
#                   会记到仓库里的 .comfy_home，之后下载模型/装节点/启动脚本自动沿用
#   --gh-proxy URL  GitHub 加速代理（前缀式，如 https://gp.1314510.xyz），
#                   拉取时用 URL/https://github.com/...；也可用环境变量 GH_PROXY
#   --cuda cu124    PyTorch 的 CUDA 轮子通道（默认 cu124；50 系 Blackwell 用 cu128），也可用环境变量 CUDA_CHANNEL
#                   已装 torch 时不重装；TORCH_VERSION 可指定 torch 版本
#   --nodes LIST    顺带安装额外自定义节点（逗号分隔，也可用环境变量 CUSTOM_NODES），如
#                   qwen21 / qwen21-full / goohai,rgthree；详见 bash scripts/install_nodes.sh --list
#   --no-install-uv 没有 uv 时不自动安装、直接用 pip（默认自动装 uv 加速；也可用 UV_AUTO_INSTALL=0，USE_UV=0 则完全不用 uv）
# 之后: bash scripts/download_models_nvidia.sh
# =============================================================
set -euo pipefail

usage() { sed -n '3,/^# =====/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; }
while [ $# -gt 0 ]; do
    case "$1" in
        --gh-proxy)   GH_PROXY="${2:?--gh-proxy 需要一个地址}"; shift 2 ;;
        --gh-proxy=*) GH_PROXY="${1#*=}"; shift ;;
        --comfy-home)   COMFY_HOME="${2:?--comfy-home 需要一个目录}"; shift 2 ;;
        --comfy-home=*) COMFY_HOME="${1#*=}"; shift ;;
        --cuda)       CUDA_CHANNEL="${2:?--cuda 需要通道，如 cu124 或 cu128}"; shift 2 ;;
        --cuda=*)     CUDA_CHANNEL="${1#*=}"; shift ;;
        --torch)      TORCH_VERSION="${2:?--torch 需要版本，如 2.7.1}"; shift 2 ;;
        --torch=*)    TORCH_VERSION="${1#*=}"; shift ;;
        --nodes)      CUSTOM_NODES="${2:?--nodes 需要节点列表}"; shift 2 ;;
        --nodes=*)    CUSTOM_NODES="${1#*=}"; shift ;;
        --no-install-uv) UV_AUTO_INSTALL=0; shift ;;
        --install-uv)    UV_AUTO_INSTALL=1; shift ;;
        -h|--help)    usage; exit 0 ;;
        *) echo "!! 未知参数: $1"; usage; exit 1 ;;
    esac
done
export UV_AUTO_INSTALL="${UV_AUTO_INSTALL:-1}" USE_UV="${USE_UV:-1}"
GH_PROXY="${GH_PROXY:-}"
GH_PROXY="${GH_PROXY%/}"
if [ -n "$GH_PROXY" ] && [[ "$GH_PROXY" != http://* && "$GH_PROXY" != https://* ]]; then
    GH_PROXY="https://$GH_PROXY"
fi

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# ComfyUI 目录：--comfy-home / COMFY_HOME > 上次记下的 .comfy_home > 默认 ~/ComfyUI
COMFY_HOME="${COMFY_HOME:-$(cat "$REPO_DIR/.comfy_home" 2>/dev/null || true)}"
COMFY_HOME="${COMFY_HOME:-$HOME/ComfyUI}"
COMFY_HOME="${COMFY_HOME/#\~/$HOME}"
mkdir -p "$(dirname "$COMFY_HOME")"
COMFY_HOME="$(cd "$(dirname "$COMFY_HOME")" && pwd)/$(basename "$COMFY_HOME")"
echo "$COMFY_HOME" > "$REPO_DIR/.comfy_home"
echo "ComfyUI 目录: $COMFY_HOME"

# N 卡走原生 ComfyUI（不打补丁）；锁定 commit 保证可复现，可用 COMFY_REPO / COMFY_COMMIT 覆盖
COMFY_REPO="${COMFY_REPO:-https://github.com/Comfy-Org/ComfyUI.git}"
COMFY_COMMIT="${COMFY_COMMIT:-4fcb66254e833ef1f22a81f8bcdd033b57579618}"  # v0.46.4
CUDA_CHANNEL="${CUDA_CHANNEL:-cu124}"
if [ -n "${PIP_MIRROR:-}" ]; then PIP_MIRROR_FROM="环境变量 PIP_MIRROR"; else PIP_MIRROR_FROM="默认"; fi
PIP_MIRROR="${PIP_MIRROR:-https://repo.huaweicloud.com/repository/pypi/simple}"
# 实际拉取地址：设置了 GH_PROXY 且仓库在 github.com 时走代理
COMFY_FETCH_URL="$COMFY_REPO"
if [ -n "$GH_PROXY" ] && [[ "$COMFY_REPO" == https://github.com/* ]]; then
    COMFY_FETCH_URL="$GH_PROXY/$COMFY_REPO"
fi

echo "=== [1/6] 环境检查 ==="
echo "Python 包源: $PIP_MIRROR（$PIP_MIRROR_FROM；pip 和 uv 都用它，改用 PIP_MIRROR=... 覆盖）"

# pip_install：优先 uv（快很多），失败自动回退 pip；USE_UV=0 关闭
source "$REPO_DIR/scripts/pip_fast.sh"
py_site_writable() {
    python3 -c 'import os,sys,sysconfig; sys.exit(0 if (sys.prefix != sys.base_prefix or os.access(sysconfig.get_paths()["purelib"], os.W_OK)) else 1)' >/dev/null 2>&1
}
pip_boot() {  # 系统 Python 只读时自动加 --user（此时走 pip，uv 不支持 --user）
    local extra=()
    py_site_writable || extra=(--user)
    pip_install --prefer-binary --timeout 60 --retries 3 ${extra[@]+"${extra[@]}"} "$@"
}

# --- 检查 torch，缺了就装 CUDA 版（N 卡）---
HAVE_TORCH=0
python3 -c "import torch" >/dev/null 2>&1 && HAVE_TORCH=1
if [ "$HAVE_TORCH" = 0 ]; then
    TV="${TORCH_VERSION:-}"
    TSPEC=(torch torchvision)
    [ -n "$TV" ] && TSPEC=("torch==${TV}" torchvision)
    echo "未检测到 torch，安装 CUDA 版（通道 $CUDA_CHANNEL；50 系 Blackwell 可用 --cuda cu128）"
    pip_boot --index-url "https://download.pytorch.org/whl/${CUDA_CHANNEL}" "${TSPEC[@]}" \
        || pip_boot -i "$PIP_MIRROR" "${TSPEC[@]}" \
        || { echo "!! torch 安装失败"; exit 1; }
else
    echo "已检测到 torch，跳过安装（如需切 CUDA 版本请自行重装）"
fi

python3 - <<'PY'
import torch
print(f"torch {torch.__version__} | CUDA available: {torch.cuda.is_available()}")
if torch.cuda.is_available():
    print("GPU:", torch.cuda.get_device_name(0),
          f"| 显存 {torch.cuda.get_device_properties(0).total_memory/1e9:.1f} GB")
else:
    print("!! 未检测到 CUDA，请检查 NVIDIA 驱动与 torch 是否为 CUDA 版")
PY

echo "=== [2/6] 获取 ComfyUI (原生 commit ${COMFY_COMMIT:0:8}) ==="
echo "仓库: $COMFY_REPO"
[ "$COMFY_FETCH_URL" != "$COMFY_REPO" ] && echo "经 GitHub 代理: $COMFY_FETCH_URL"
if [ -d "$COMFY_HOME/.git" ]; then
    COMFY_EXISTING=1
    echo "检测到已有 ComfyUI 仓库: $COMFY_HOME —— 跳过克隆，只取指定 commit 并切换"
elif [ -d "$COMFY_HOME" ] && [ -n "$(ls -A "$COMFY_HOME" 2>/dev/null)" ]; then
    echo "!! $COMFY_HOME 已存在且非空，但不是 git 仓库；请移走该目录或用 COMFY_HOME 指定其他位置"
    exit 1
else
    COMFY_EXISTING=0
    echo "克隆到: $COMFY_HOME"
    mkdir -p "$COMFY_HOME"
    git -C "$COMFY_HOME" init -q
fi
cd "$COMFY_HOME"
# 已有目录（例如之前克隆的）统一把 origin 指向本次的拉取地址
set_origin() {
    if git remote get-url origin >/dev/null 2>&1; then
        local cur; cur=$(git remote get-url origin)
        if [ "$cur" != "$1" ]; then
            echo "origin 原为 $cur，改为 $1"
            git remote set-url origin "$1"
        fi
    else
        git remote add origin "$1"
    fi
}
set_origin "$COMFY_FETCH_URL"
# 本地若有未提交改动（例如手动改过），先收起来，避免 checkout 冲突
if [ -n "$(git status --porcelain 2>/dev/null)" ]; then
    git stash push -q -u -m "setup_nvidia.sh auto-stash $(date +%Y%m%d-%H%M%S)" && \
        echo "本地有未提交改动，已 git stash 保存，可用 git stash list 查看"
fi

retry() { "$@" || { echo "网络问题，重试..."; sleep 3; "$@"; }; }
if ! retry git fetch --depth 1 origin "$COMFY_COMMIT"; then
    if [ "$COMFY_FETCH_URL" != "$COMFY_REPO" ]; then
        echo "!! 代理 $GH_PROXY 不可用，改为直连 $COMFY_REPO"
        COMFY_FETCH_URL="$COMFY_REPO"; set_origin "$COMFY_FETCH_URL"
        retry git fetch --depth 1 origin "$COMFY_COMMIT" \
            || { echo "!! 无法访问 $COMFY_FETCH_URL；国内网络可加 --gh-proxy https://gp.1314510.xyz 之类的 GitHub 代理"; exit 1; }
    else
        echo "!! 无法访问 $COMFY_FETCH_URL；国内网络可加 --gh-proxy https://gp.1314510.xyz 之类的 GitHub 代理"; exit 1
    fi
fi
git checkout -q --detach FETCH_HEAD
git log --oneline -1

echo "=== [3/6] 安装 Python 依赖 ==="
echo "pip 源: $PIP_MIRROR"
PIP=(pip_install --prefer-binary --timeout 60 --retries 3 -i "$PIP_MIRROR")
# 新版 ComfyUI 的 av>=17、comfy-angle 只提供 manylinux_2_28 轮子，pip<20.3 识别不了会转去源码编译（看起来像卡住）
PIP_VER=$(python3 -m pip --version | awk '{print $2}')
if ! python3 - "$PIP_VER" <<'PY'
import sys
v = [int(x) for x in sys.argv[1].split(".")[:2] if x.isdigit()]
sys.exit(0 if v >= [20, 3] else 1)
PY
then
    echo "pip $PIP_VER 过旧，先升级 pip"
    "${PIP[@]}" -U "pip>=23"
fi
# 锁住预装的 torch / torchvision，防止 requirements 里的 torch、torchvision、spandrel、kornia 把 torch 升级/换成非 CUDA 版
# （升级既要下载数 GB 的轮子，也可能把 CUDA 版 torch 换掉）
PIP_CONSTRAINTS=/tmp/minimax_h3_nvidia_constraints.txt
# torchaudio 不锁：它必须跟 torch 同版本，锁住一个不匹配的旧装版本会让后面的 torchaudio==<torch 版本> 无解
python3 -m pip list --format=freeze 2>/dev/null | grep -i -E '^(torch|torchvision)==' > "$PIP_CONSTRAINTS" || true
echo "锁定已安装版本: $(tr '\n' ' ' < "$PIP_CONSTRAINTS")"
# ComfyUI 核心依赖（跳过需要 py3.12 的模板包）
grep -v -E 'comfyui-workflow-templates|comfyui-embedded-docs' requirements.txt > /tmp/req_core.txt
"${PIP[@]}" -c "$PIP_CONSTRAINTS" -r /tmp/req_core.txt
# 模板/文档包按 requirements.txt 的版本装；模板元包用 --no-deps 跳过约 1.1GB 的示例图片/视频包，
# 但必须补上它 import 时依赖的 core + json 小包（只装元包时 ComfyUI 会报 comfyui-workflow-templates is not installed）
mapfile -t TPL_SPECS < <(grep -E '^(comfyui-workflow-templates|comfyui-embedded-docs)' requirements.txt)
[ ${#TPL_SPECS[@]} -gt 0 ] || TPL_SPECS=(comfyui-workflow-templates comfyui-embedded-docs)
"${PIP[@]}" --no-deps "${TPL_SPECS[@]}"
TPL_DEPS=$(python3 - <<'PY'
from importlib.metadata import requires
try:
    reqs = requires("comfyui-workflow-templates") or []
except Exception:
    reqs = []
print(" ".join(r.split(";")[0].replace(" ", "") for r in reqs
               if "extra" not in r and ("templates-core" in r or "templates-json" in r)))
PY
)
if [ -n "$TPL_DEPS" ]; then
    # shellcheck disable=SC2086
    "${PIP[@]}" --no-deps $TPL_DEPS || echo "  (模板 core/json 包没装上，只影响 ComfyUI 的「模板」浏览，不影响工作流)"
fi
# torchaudio：ComfyUI 与 H3 都不需要，但一个装着却 import 崩的 torchaudio（与 torch ABI 不匹配）
# 会静默弄挂所有 import transformers 的自定义节点（LayerStyle 等）。以“能否真正 import”为准，崩的直接卸掉。
TORCH_VER=$(python3 -c "import torch; print(torch.__version__.split('+')[0])")
TA_VER=$(python3 -m pip list --format=freeze 2>/dev/null | grep -i '^torchaudio==' | cut -d= -f3 | cut -d+ -f1)
if [ -n "$TA_VER" ] && ! python3 -c "import torchaudio" >/dev/null 2>&1; then
    echo "检测到 torchaudio ${TA_VER} 无法 import（与 torch ${TORCH_VER} ABI 不匹配），卸载以免弄挂依赖 transformers 的节点"
    python3 -m pip uninstall -y torchaudio >/dev/null 2>&1 \
        || echo "  (卸载失败，可能装在只读系统目录；可在 venv 里运行或 sudo pip uninstall -y torchaudio)"
fi
# comfy-kitchen / comfy-aimdo 版本由 ComfyUI requirements.txt 锁定
"${PIP[@]}" -c "$PIP_CONSTRAINTS" imageio-ffmpeg hf_transfer
# 可选加速（失败不影响主流程）：SageAttention 在 N 卡上能提速
"${PIP[@]}" sageattention 2>/dev/null && echo "SageAttention 已安装" || echo "SageAttention 跳过（可选）"
python3 -c "import torch; print('依赖安装完成: torch', torch.__version__, '/ CUDA', torch.cuda.is_available())"

echo "=== [4/6] 安装 Turbo 节点（官方版）==="
mkdir -p "$COMFY_HOME/custom_nodes"
TURBO_URL="https://github.com/Larryvrh/ComfyUI-MiniMax-H3-Turbo.git"
[ -n "$GH_PROXY" ] && TURBO_URL="$GH_PROXY/$TURBO_URL"
if [ ! -d "$COMFY_HOME/custom_nodes/ComfyUI-MiniMax-H3-Turbo" ]; then
    retry git clone --depth 1 "$TURBO_URL" "$COMFY_HOME/custom_nodes/ComfyUI-MiniMax-H3-Turbo" \
        || echo "  !! Turbo 节点克隆失败，可稍后手动 git clone $TURBO_URL"
fi

echo "=== [5/6] 安装工作流 ==="
mkdir -p "$COMFY_HOME/user/default/workflows/minimax-h3"
cp "$REPO_DIR"/workflows/*.json "$COMFY_HOME/user/default/workflows/minimax-h3/"
# i2v 工作流需要的图占位
mkdir -p "$COMFY_HOME/input"

echo "=== [6/6] 额外自定义节点 ==="
if [ -n "${CUSTOM_NODES:-}" ]; then
    echo "安装额外自定义节点: $CUSTOM_NODES"
    COMFY_HOME="$COMFY_HOME" PIP_MIRROR="$PIP_MIRROR" GH_PROXY="$GH_PROXY" \
        bash "$REPO_DIR/scripts/install_nodes.sh" "$CUSTOM_NODES" || \
        echo "!! 部分自定义节点没装好（见上方输出）；可稍后单独重跑: bash scripts/install_nodes.sh $CUSTOM_NODES"
else
    echo "（未指定 --nodes，跳过。需要可加 --nodes qwen21 等，或稍后 bash scripts/install_nodes.sh --list 查看）"
fi

cat <<EOF

============================================================
✅ N 卡环境部署完成

下一步：
  1) 下载 N 卡专用权重（清单 model_lists/nvidia.txt）:
       bash scripts/download_models_nvidia.sh
       # 50 系 Blackwell:  bash scripts/download_models_nvidia.sh --with nvfp4
       # 显存吃紧:         bash scripts/download_models_nvidia.sh --with w6a8
  2) 启动服务（24GB 卡建议带 --lowvram）:
       cd $COMFY_HOME && python main.py --listen --lowvram
     或用本仓库脚本: COMFY_HOME=$COMFY_HOME bash scripts/start_comfyui.sh
  3) 浏览器打开: http://127.0.0.1:8188
     从 Workflows → minimax-h3 选择工作流出片

提示: ComfyUI 装在 $COMFY_HOME（已记到 .comfy_home，其它脚本自动沿用；
      临时换目录可在命令前加 COMFY_HOME=/其它/路径）
详细说明见 docs/NVIDIA显卡部署指南.md
============================================================
EOF
