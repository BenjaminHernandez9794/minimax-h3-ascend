#!/usr/bin/env bash
# =============================================================
# 安装额外的 ComfyUI 自定义节点（克隆/更新 + 装依赖，不会动预装的 torch / torch_npu）
# 用法: bash scripts/install_nodes.sh [--gh-proxy URL] [--no-install-uv] [--list] <名称|别名|GitHub 地址> ...
#   名称: goohai rgthree layerstyle easyuse comfyroll t8 t8cache derfuu ghil goohaipe qwenpe encpng fisherpose npumon gguf seedvr2 feihou feihoutools kjnodes ausboss kisr（可用逗号分隔）
#         t8     = T8 提示词增强（Qwen Image 2.1 / MiniMax-H3，可接 OpenAI 兼容 API）
#         t8cache = T8 Qwen-Image 2.1 加速（Block Cache / Spectrum / Sage；Sage 只在 CUDA 上生效，NPU 上自动走原生注意力）
#         derfuu = Derfuu ModdedNodes（DF_Text_Box 等文本/数值小节点）
#         ghil   = Goohai 加载图库（GoohaiImageLibrary，人像/服装/姿势/发型选图；随本仓库 nodes/ 分发，素材另放 models/GHIL）
#         goohaipe = 孤海 Qwen image 2.1 提示词优化的 OpenAI 兼容接口版（系统提示词同孤海，不要 llama-cpp；随本仓库 nodes/ 分发，需 goohai）
#         encpng = ComfyUI-EncryptedPNG（AES-GCM 加密保存 / 解密加载图片）
#         fisherpose = Fisher Pose（单/双人姿势编辑 + 换机位，配合 Qwen Image 2.1；照片识别姿势另需 controlnet_aux）
#         npumon = ComfyUI NPU Monitor（可拖动悬浮栏：NPU 显存 / AI Core / 温度 / RAM，四个别名都包含）
#         gguf   = ComfyUI-GGUF（city96，加载 GGUF 量化的 UNet / 文本编码器：Unet Loader (GGUF) 等）
#         qwenpe = Qwen Image 2.1 原生提示词优化（benjiyaya，QwenImage21_T2I/EditPromptRewrite，用 PE 文本编码器跑在 NPU 上，不要 llama-cpp）
#         feihou = FeiHou Easy H3（FX-FeiHou，MiniMax-H3 人物替换/长视频一键工作流节点；装 requirements，不跑 install.py）
#         feihoutools = FeiHou 工具箱（FX-FeiHou，VideoCombineV2 / RandomSeedNoise 等）
#         kjnodes = ComfyUI-KJNodes（kijai，提供 Set/Get 节点等；工作流用到 GetNode/SetNode）
#   别名: qwen21      = goohai,goohaipe,rgthree,layerstyle,t8,encpng,fisherpose,npumon （Qwen-Image 2.1 整合工作流 + 提示词增强 + 加密保存 + 姿势）
#         qwen21-full = qwen21 + easyuse,comfyroll,t8cache,derfuu,ghil,gguf （连旁路分组里的节点、换装/发型/姿势/捏人工作流一起装）
#         h3remix     = feihou,feihoutools,kjnodes       （MiniMax-H3 Remix 人物替换长视频工作流 workflows/MiniMax-H3-Remix_人物替换长视频_昇腾适配.json；模型: download_models.sh -l h3_remix.txt）
#         moss        = rgthree,easyuse,npumon,spectrummoss,essentials,layerstyle
#                       （MOSS-Image 整合 / Spectrum 加速 / 动漫转真实 / 边界框工作流；ResolutionSelector 是 ComfyUI 内置节点；
#                       SeedVR2 超分 / TE-Speed-MOSS 均为旁路可选，TE-Speed-MOSS、TE_MAN 只有 Windows .pyd，不装）
#         qwen21ext   = rgthree,easyuse,llamate,cnaux,npumon （千问2.1 自定义skill+姿态图 工作流；llamate 需配合 scripts/install_llama_cpp.sh；
#                       workflows/Qwen-Image-2.1_自定义skill+姿态+放大_昇腾适配.json。放大用 SeedVR2 替代 VOSR2）
#         spectrummoss = Rkkss/ComfyUI-Spectrum-MOSS（Spectrum MOSS-Image 加速，纯 PyTorch）
#         essentials  = cubiq/ComfyUI_essentials（ImageSmartSharpen+ 等）
#         llamate     = comfyUI-llama-TE（tl2012tl，纯 Python，本地 GGUF 多模态反推/Skill 提示词；依赖 llama-cpp-python）
#         cnaux       = comfyui_controlnet_aux（DWPreprocessor 等姿态/控制图预处理）
#         zzm         = comfyui-zzm（jimzzm，LoRA Loader 🆎 多 LoRA 分组栈等，纯 Python 无依赖）
#         wasns       = WAS Node Suite（WASasquatch，WASFreeMemory 释放显存等；走 ComfyUI 设备管理，NPU 可用）
#         pysssss     = ComfyUI-Custom-Scripts（pysssss，PlaySound 出图提示音等，纯前端）
#         mosst2i     = goohai,rgthree,easyuse,kjnodes,layerstyle,essentials,zzm,wasns,pysssss,npumon
#                       （MOSS 文生图工作流 workflows/MOSS-Image_文生图_昇腾适配.json；旁路的反推组另需 llamate）
#         vosr2       = ComfyUI-VOSR2（ylchen333，VOSR 2.0 一步超分，纯 PyTorch；模型 download_models.sh -l vosr2_seedvr2.txt）
#         vosr2sr     = goohai,easyuse,layerstyle,vosr2,npumon（VOSR2+SeedVR2 极速高清修复工作流；SeedVR2 用 ComfyUI 内置节点）
#         ausboss     = ComfyUI-AusBoss（ausboss，Workflow Note / Switches / Text / LoRA Loader / Save Image 等，纯 Python 无额外依赖）
#         kisr        = Comfyui-Kandinsky-ImageSR-2.0-T8（T8mars，Kandinsky ImageSR 2.0 ×1 修复 / ×2 ×4 超分；上游只认 CUDA，
#                       安装后自动打本仓库 assets/patches/nodes/kandinsky-imagesr-2.0-t8-npu.patch 让它跑在 NPU 上（eager SDPA，单卡）；
#                       依赖 diffusers>=0.41、transformers>=5.20，会升级环境里的 transformers；模型 download_models.sh --with kisr）
#         qwen21sheet = ausboss,npumon（Qwen-Image 2.1 角色设定图工作流 workflows/Qwen-Image-2.1*_角色设定图_昇腾适配.json；
#                       模型 download_models.sh -l qwen_image_2.1_charsheet.txt）
#   也可直接写 https://github.com/<作者>/<仓库>
#   --no-install-uv 没有 uv 时不自动安装、直接用 pip
#   环境变量: COMFY_HOME（默认取 setup.sh 记下的目录，否则 /mnt/workspace/ComfyUI）、PIP_MIRROR、GH_PROXY、UV_AUTO_INSTALL、USE_UV
# =============================================================
set -uo pipefail

usage() { sed -n '3,22p' "$0" | sed 's/^# \{0,1\}//'; }

declare -A NODE_URL=(
    [goohai]=https://github.com/goohai/Goohaitools-comfyui.git
    [rgthree]=https://github.com/rgthree/rgthree-comfy.git
    [layerstyle]=https://github.com/chflame163/ComfyUI_LayerStyle.git
    [easyuse]=https://github.com/yolain/ComfyUI-Easy-Use.git
    [comfyroll]=https://github.com/Suzie1/ComfyUI_Comfyroll_CustomNodes.git
    [seedvr2]=https://github.com/numz/ComfyUI-SeedVR2_VideoUpscaler.git
    [t8]=https://github.com/T8mars/comfyui-minimax-h3-prompt-enhancer-T8.git
    [t8cache]=https://github.com/T8mars/Comfyui-Qwen-Image-2.1-BlockCache-T8.git
    [derfuu]=https://github.com/Derfuu/Derfuu_ComfyUI_ModdedNodes.git
    [ghil]=local:nodes/Goohai-ImageLibrary-Comfyui      # 本仓库自带，不走 git
    [goohaipe]=local:nodes/Goohai-QwenPE-OpenAI         # 本仓库自带，依赖 goohai
    [encpng]=https://github.com/BenjaminHernandez9794/ComfyUI-EncryptedPNG.git
    [fisherpose]=https://github.com/Work-Fisher/ComfyUI-Fisher-Pose.git
    [npumon]=https://github.com/BenjaminHernandez9794/ComfyuUI_npu_monitor.git
    [gguf]=https://github.com/city96/ComfyUI-GGUF.git
    [qwenpe]=https://github.com/benjiyaya/ComfyUI-Qwen-Image-2.1-Prompt-Enhancer.git
    [feihou]=https://github.com/FX-FeiHou/ComfyUI-FeiHou-Easy-H3.git
    [feihoutools]=https://github.com/FX-FeiHou/ComfyUI-FeiHou-Toolbox.git
    [kjnodes]=https://github.com/kijai/ComfyUI-KJNodes.git
    [spectrummoss]=https://github.com/Rkkss/ComfyUI-Spectrum-MOSS.git
    [essentials]=https://github.com/cubiq/ComfyUI_essentials.git
    [llamate]=https://github.com/tl2012tl/comfyUI-llama-TE.git
    [cnaux]=https://github.com/Fannovel16/comfyui_controlnet_aux.git
    [zzm]=https://github.com/jimzzm/comfyui-zzm.git
    [wasns]=https://github.com/WASasquatch/was-node-suite-comfyui.git
    [pysssss]=https://github.com/pythongosssss/ComfyUI-Custom-Scripts.git
    [vosr2]=https://github.com/ylchen333/ComfyUI-VOSR2.git
    [ausboss]=https://github.com/ausboss/ComfyUI-AusBoss.git
    [kisr]=https://github.com/T8mars/Comfyui-Kandinsky-ImageSR-2.0-T8.git
)
declare -A NODE_ALIAS=(
    [qwen21]="goohai goohaipe rgthree layerstyle t8 encpng fisherpose npumon"
    [qwen21-full]="goohai goohaipe qwenpe rgthree layerstyle t8 encpng fisherpose npumon easyuse comfyroll t8cache derfuu ghil gguf kisr"
    [moss]="rgthree easyuse npumon spectrummoss essentials layerstyle"
    [moss-full]="rgthree easyuse npumon spectrummoss essentials layerstyle seedvr2 kisr"
    [h3remix]="feihou feihoutools kjnodes"
    [qwen21ext]="rgthree easyuse llamate cnaux npumon"
    [mosst2i]="goohai rgthree easyuse kjnodes layerstyle essentials zzm wasns pysssss npumon"
    [vosr2sr]="goohai easyuse layerstyle vosr2 npumon"
    [qwen21sheet]="ausboss npumon"
)

ITEMS=()
while [ $# -gt 0 ]; do
    case "$1" in
        --gh-proxy)   GH_PROXY="${2:?--gh-proxy 需要一个地址}"; shift 2 ;;
        --gh-proxy=*) GH_PROXY="${1#*=}"; shift ;;
        --list)
            for k in goohai rgthree layerstyle easyuse comfyroll t8 t8cache derfuu ghil goohaipe qwenpe encpng fisherpose npumon gguf seedvr2 feihou feihoutools kjnodes spectrummoss essentials llamate cnaux zzm wasns pysssss vosr2 ausboss kisr; do printf '  %-11s %s\n' "$k" "${NODE_URL[$k]}"; done
            for k in qwen21 qwen21-full qwen21ext moss moss-full mosst2i vosr2sr qwen21sheet h3remix; do printf '  %-11s = %s\n' "$k" "${NODE_ALIAS[$k]}"; done
            exit 0 ;;
        --no-install-uv) UV_AUTO_INSTALL=0; shift ;;
        --install-uv)    UV_AUTO_INSTALL=1; shift ;;
        -h|--help)    usage; exit 0 ;;
        -*) echo "!! 未知参数: $1"; usage; exit 1 ;;
        *) IFS=', ' read -r -a parts <<< "$1"; ITEMS+=("${parts[@]}"); shift ;;
    esac
done
[ ${#ITEMS[@]} -gt 0 ] || { usage; exit 1; }

GH_PROXY="${GH_PROXY:-}"; GH_PROXY="${GH_PROXY%/}"
if [ -n "$GH_PROXY" ] && [[ "$GH_PROXY" != http://* && "$GH_PROXY" != https://* ]]; then
    GH_PROXY="https://$GH_PROXY"
fi
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
COMFY_HOME="${COMFY_HOME:-$(cat "$REPO_DIR/.comfy_home" 2>/dev/null || true)}"
COMFY_HOME="${COMFY_HOME:-/mnt/workspace/ComfyUI}"
if [ -n "${PIP_MIRROR:-}" ]; then PIP_MIRROR_FROM="环境变量 PIP_MIRROR"; else PIP_MIRROR_FROM="默认"; fi
PIP_MIRROR="${PIP_MIRROR:-https://repo.huaweicloud.com/repository/pypi/simple}"
echo "Python 包源: $PIP_MIRROR（$PIP_MIRROR_FROM）"
NODES_DIR="$COMFY_HOME/custom_nodes"
[ -d "$COMFY_HOME" ] || { echo "!! 找不到 ComfyUI: $COMFY_HOME（先跑 setup.sh，或设置 COMFY_HOME）"; exit 1; }
mkdir -p "$NODES_DIR"

# 展开别名、去重，得到 URL 列表
URLS=()
add_url() { local u="$1" x; for x in ${URLS[@]+"${URLS[@]}"}; do [ "$x" = "$u" ] && return; done; URLS+=("$u"); }
for it in "${ITEMS[@]}"; do
    [ -n "$it" ] || continue
    if [ -n "${NODE_ALIAS[$it]:-}" ]; then
        for k in ${NODE_ALIAS[$it]}; do add_url "${NODE_URL[$k]}"; done
    elif [ -n "${NODE_URL[$it]:-}" ]; then
        add_url "${NODE_URL[$it]}"
    elif [[ "$it" == https://* || "$it" == local:* ]]; then
        add_url "$it"
    else
        echo "!! 未知节点: $it（可选: ${!NODE_URL[*]} ${!NODE_ALIAS[*]}，或 GitHub 地址）"; exit 1
    fi
done

# 代理可用性只探测一次
PROXY_OK=0
PROBE_URL=""
for u in "${URLS[@]}"; do [[ "$u" == https://* ]] && { PROBE_URL="$u"; break; }; done
if [ -n "$GH_PROXY" ] && [ -n "$PROBE_URL" ]; then
    if git ls-remote --heads "$GH_PROXY/$PROBE_URL" >/dev/null 2>&1; then PROXY_OK=1
    else echo "!! 代理 $GH_PROXY 不可用，改为直连"; fi
fi
fetch_url() { if [ "$PROXY_OK" = 1 ] && [[ "$1" == https://github.com/* ]]; then echo "$GH_PROXY/$1"; else echo "$1"; fi; }

# 锁住预装的 torch / torch_npu / torchvision / numpy，防止节点依赖把它们升级掉
CONSTRAINTS=/tmp/minimax_h3_nodes_constraints.txt
python3 -m pip list --format=freeze 2>/dev/null | grep -i -E '^(torch|torch[-_]npu|torchvision|numpy)==' > "$CONSTRAINTS" || true
source "$REPO_DIR/scripts/pip_fast.sh"   # pip_install：优先 uv，失败回退 pip（USE_UV=0 关闭）
PIP=(pip_install --prefer-binary --timeout 60 --retries 3 -i "$PIP_MIRROR" -c "$CONSTRAINTS")

FAILED=()
NEED_XIMGPROC=0

# --- kisr（Kandinsky ImageSR 2.0）预检：它要 transformers>=5.20、diffusers>=0.41、huggingface-hub>=1.32,<2、numpy>=1.26，
# 会把整个环境的 transformers 从 4.x 升到 5.x。先做三件事，避免把其它节点弄挂：
#   1) torch < 2.6 时 transformers 5 会把 torch 当成「没装」（LayerStyle / FeiHou 等加载模型的节点全失效）→ 跳过 kisr
#   2) 上面的约束文件锁着 numpy，numpy < 1.26 时 kisr 依赖解析不过 → 先单独升到 numpy>=1.26,<2，再重生成约束
#   3) 要从 transformers 4.x 升 5.x 时先备份 pip freeze，出问题可一键还原
KISR_NAME=Comfyui-Kandinsky-ImageSR-2.0-T8
KISR_SEL=0
for u in "${URLS[@]}"; do [ "$(basename "$u" .git)" = "$KISR_NAME" ] && KISR_SEL=1; done
KISR_BACKUP=""
if [ "$KISR_SEL" = 1 ]; then
    KISR_TV=$(python3 -c "import torch; print(torch.__version__.split('+')[0])" 2>/dev/null || echo "")
    if [ -z "$KISR_TV" ] || ! python3 - "$KISR_TV" <<'PY'
import sys
v = [int(x) for x in sys.argv[1].split(".")[:2] if x.isdigit()]
sys.exit(0 if v >= [2, 6] else 1)
PY
    then
        echo "!! kisr 需要 torch>=2.6（当前: ${KISR_TV:-未安装}），transformers 5 遇到更低的 torch 会当它不存在，跳过 kisr。"
        echo "   可先 bash setup.sh --torch 2.7 换 torch，再重跑本脚本"
        NEW_URLS=(); for u in "${URLS[@]}"; do [ "$(basename "$u" .git)" = "$KISR_NAME" ] || NEW_URLS+=("$u"); done
        URLS=(${NEW_URLS[@]+"${NEW_URLS[@]}"}); FAILED+=("kisr(torch<2.6)"); KISR_SEL=0
    fi
fi
if [ "$KISR_SEL" = 1 ]; then
    NP_VER=$(python3 -c "import numpy; print(numpy.__version__)" 2>/dev/null || echo "")
    if [ -n "$NP_VER" ] && ! python3 - "$NP_VER" <<'PY'
import sys
v = [int(x) for x in sys.argv[1].split(".")[:2] if x.isdigit()]
sys.exit(0 if v >= [1, 26] else 1)
PY
    then
        echo "kisr 需要 numpy>=1.26（当前 $NP_VER），先单独升级（不跨 2.x，避免牵动 mediapipe 等）"
        grep -v -i '^numpy==' "$CONSTRAINTS" > "$CONSTRAINTS.tmp" || true
        if pip_install --prefer-binary --timeout 60 --retries 3 -i "$PIP_MIRROR" -c "$CONSTRAINTS.tmp" "numpy>=1.26,<2"; then
            python3 -m pip list --format=freeze 2>/dev/null | grep -i -E '^(torch|torch[-_]npu|torchvision|numpy)==' > "$CONSTRAINTS" || true
        else
            echo "!! numpy 升级失败，kisr 依赖可能装不上"
        fi
        rm -f "$CONSTRAINTS.tmp"
    fi
    if ! python3 -c "import transformers, sys; sys.exit(0 if int(transformers.__version__.split('.')[0]) >= 5 else 1)" 2>/dev/null; then
        KISR_BACKUP="$COMFY_HOME/pip_freeze_before_kisr_$(date +%Y%m%d_%H%M%S).txt"
        python3 -m pip freeze 2>/dev/null > "$KISR_BACKUP" && echo "transformers 将从 4.x 升到 5.x，已备份当前环境: $KISR_BACKUP"
    fi
fi
# 克隆/更新后要打的昇腾补丁（节点目录名 → 本仓库补丁）。更新前先撤掉补丁再 pull，避免 --ff-only 因本地改动失败
declare -A NODE_PATCH=(
    [Comfyui-Kandinsky-ImageSR-2.0-T8]=assets/patches/nodes/kandinsky-imagesr-2.0-t8-npu.patch
)
for url in "${URLS[@]}"; do
    name=$(basename "$url" .git)
    dir="$NODES_DIR/$name"
    echo "--- $name"
    if [[ "$url" == local:* ]]; then
        # 本仓库 nodes/ 下自带的节点：覆盖代码，保留用户自己的收藏 / 随机分类设置
        lsrc="$REPO_DIR/${url#local:}"
        [ -d "$lsrc" ] || { echo "!! 找不到 $lsrc"; FAILED+=("$name"); continue; }
        if [ -d "$dir/.git" ]; then echo "!! $dir 是 git 仓库，跳过（要换成本仓库版本请先删除它）"; FAILED+=("$name"); continue; fi
        mkdir -p "$dir"
        keep=/tmp/node_keep_$name; rm -rf "$keep"; mkdir -p "$keep"
        for f in favorites.json random_categories.json config.json; do [ -f "$dir/$f" ] && cp -p "$dir/$f" "$keep/"; done
        cp -a "$lsrc/." "$dir/"
        cp -p "$keep"/* "$dir/" 2>/dev/null || true
        rm -rf "$keep"
        echo "已安装（本仓库 ${url#local:}）"
        if [ "$name" = Goohai-ImageLibrary-Comfyui ]; then
            mkdir -p "$COMFY_HOME/models/GHIL"
            if ! ls "$COMFY_HOME"/models/GHIL/*/data/*.json >/dev/null 2>&1; then
                echo "提示: 图库素材还没放：需要 $COMFY_HOME/models/GHIL/{costume,pose,hair,portrait}/{data,img,thumbs}"
                echo "      （目录结构见 nodes/Goohai-ImageLibrary-Comfyui/README.md；只用「上传」模式可以不放）"
            fi
        fi
        continue
    fi
    src=$(fetch_url "$url")
    npatch="${NODE_PATCH[$name]:-}"
    if [ -n "$npatch" ] && [ -d "$dir/.git" ] && git -C "$dir" apply --reverse --check "$REPO_DIR/$npatch" >/dev/null 2>&1; then
        git -C "$dir" apply --reverse "$REPO_DIR/$npatch"   # 先撤掉旧补丁，下面 pull 后再打
    fi
    if [ -d "$dir/.git" ]; then
        git -C "$dir" remote set-url origin "$src"
        if git -C "$dir" pull -q --ff-only; then echo "已更新: $(git -C "$dir" log --oneline -1)"
        else echo "!! $name 更新失败（本地有改动或网络问题），保留现有版本"; fi
    elif [ -e "$dir" ]; then
        echo "!! $dir 已存在且不是 git 仓库，跳过（要重装请先删除它）"; FAILED+=("$name"); continue
    else
        if ! git clone -q --depth 1 "$src" "$dir"; then
            sleep 3; git clone -q --depth 1 "$src" "$dir" || { echo "!! $name 克隆失败"; FAILED+=("$name"); continue; }
        fi
        echo "已安装: $(git -C "$dir" log --oneline -1)"
    fi
    [ "$name" = ComfyUI_LayerStyle ] && NEED_XIMGPROC=1
    if [ -n "$npatch" ]; then
        if git -C "$dir" apply --check "$REPO_DIR/$npatch" >/dev/null 2>&1; then
            git -C "$dir" apply "$REPO_DIR/$npatch" && echo "已打昇腾补丁: $npatch"
        elif git -C "$dir" apply --reverse --check "$REPO_DIR/$npatch" >/dev/null 2>&1; then
            echo "昇腾补丁已在: $npatch"
        else
            echo "!! $name 上游代码变了，昇腾补丁 $npatch 打不上；节点在 NPU 上会报「requires NVIDIA CUDA」"; FAILED+=("$name(NPU补丁)")
        fi
    fi
    if [ -f "$dir/requirements.txt" ]; then
        # torch 系列不装（会破坏 torch_npu 配套）；opencv 统一在下面处理（多个变体同时装会互相覆盖 cv2）；
        # dlib 在 aarch64 没有轮子要现场编译，孤海只有人脸类节点用它，跳过
        req=/tmp/req_node_$name.txt
        grep -v -i -E '^\s*(torch|torchvision|torchaudio|torch[-_]npu|opencv|dlib)\b' "$dir/requirements.txt" > "$req" || true
        if grep -q -v -E '^\s*(#|$)' "$req"; then
            "${PIP[@]}" -r "$req" || { echo "!! $name 部分依赖安装失败，节点可能只有部分可用"; FAILED+=("$name(依赖)"); }
        fi
    fi
done

# opencv：没有就装 contrib-headless（LayerStyle 需要 contrib 里的 ximgproc，headless 不依赖 libGL）。
# 孤海依赖的 mediapipe 会拉进带 GUI 的 opencv-contrib-python，容器里缺 libGL 时 import cv2 会失败 → 换成 headless
if ! python3 -c "import cv2" 2>/dev/null; then
    if python3 -m pip show -q opencv-python opencv-contrib-python >/dev/null 2>&1; then
        echo "import cv2 失败（多半缺 libGL），改用 opencv-contrib-python-headless"
        python3 -m pip uninstall -y opencv-python opencv-contrib-python >/dev/null 2>&1 || true
        python3 -m pip uninstall -y opencv-contrib-python-headless >/dev/null 2>&1 || true
    fi
    "${PIP[@]}" opencv-contrib-python-headless || FAILED+=("opencv")
    python3 -c "import cv2" 2>/dev/null || { echo "!! import cv2 仍失败"; FAILED+=("opencv"); }
elif [ "$NEED_XIMGPROC" = 1 ] && ! python3 -c "import cv2; cv2.ximgproc" 2>/dev/null; then
    echo "提示: 已装的 opencv 不含 contrib 模块，LayerStyle 的部分节点（引导滤波等）不可用。如需要可执行:"
    echo "      pip uninstall -y opencv-python opencv-python-headless && pip install opencv-contrib-python-headless"
fi

# Comfyroll 的 CR Select Font 在 Linux 上写死读 /usr/share/fonts/truetype，精简容器没有这个目录时
# 前端加载节点列表会报 FileNotFoundError。没有就建上，并链接 Comfyroll 自带的字体（CR 文字节点本来就从它自己的 fonts/ 取字体）
CR_FONTS="$NODES_DIR/ComfyUI_Comfyroll_CustomNodes/fonts"
SYS_FONTS=/usr/share/fonts/truetype
if [ -d "$CR_FONTS" ] && [ "$(uname -s)" = Linux ] && [ ! -d "$SYS_FONTS" ]; then
    if mkdir -p "$SYS_FONTS" 2>/dev/null; then
        for f in "$CR_FONTS"/*.ttf; do [ -e "$f" ] && ln -sf "$f" "$SYS_FONTS/"; done
        echo "已创建 $SYS_FONTS 并链接 Comfyroll 自带字体（修复 CR Select Font 报错）"
    else
        echo "提示: 缺少 $SYS_FONTS 且无权限创建，CR Select Font 节点会报错（其它节点不受影响）。可执行:"
        echo "      sudo mkdir -p $SYS_FONTS && sudo ln -sf $CR_FONTS/*.ttf $SYS_FONTS/"
    fi
fi


# ComfyUI-FeiHou-Easy-H3：nodes.py 顶部硬 import torchaudio（仅用于音频重采样 torchaudio.functional.resample），
# 缺了整个节点加载失败（ModuleNotFoundError: No module named 'torchaudio'）。节点 requirements.txt 没列它，
# 上面装依赖时又统一过滤掉 torch* 系列，所以这里按已装 torch 的版本补一个「能真正 import」的 torchaudio。
FEIHOU_DIR="$NODES_DIR/ComfyUI-FeiHou-Easy-H3"
if [ -d "$FEIHOU_DIR" ] && ! python3 -c "import torchaudio" >/dev/null 2>&1; then
    TORCH_VER=$(python3 -c "import torch; print(torch.__version__.split('+')[0])" 2>/dev/null || true)
    if [ -n "$TORCH_VER" ]; then
        echo "提示: FeiHou-Easy-H3 需要 torchaudio（当前缺失），安装 torchaudio==${TORCH_VER} 以匹配 torch ${TORCH_VER}"
        "${PIP[@]}" "torchaudio==${TORCH_VER}" >/dev/null 2>&1 \
            || python3 -m pip install --timeout 60 --retries 2 --index-url https://download.pytorch.org/whl/cpu "torchaudio==${TORCH_VER}" >/dev/null 2>&1 || true
        if python3 -c "import torchaudio" >/dev/null 2>&1; then
            echo "  torchaudio 已安装且可正常 import"
        else
            # 装上却 import 崩（与 torch ABI 不匹配）：卸掉以免静默弄挂其它 import transformers 的节点，并给手动办法
            python3 -m pip uninstall -y torchaudio >/dev/null 2>&1 || true
            echo "  !! 没找到与 torch ${TORCH_VER} 匹配、可正常 import 的 torchaudio，FeiHou-Easy-H3 暂不可用。"
            echo "     可手动尝试（需与 torch 同 ABI）: python3 -m pip install torchaudio==${TORCH_VER}"
            FAILED+=("feihou(torchaudio)")
        fi
    fi
fi

# comfyUI-llama-TE：把仓库里的提示词 Skill 复制进节点的 skills/ 目录（Skill加载器从那里读），并提示编译 llama-cpp-python
LLAMATE_DIR="$NODES_DIR/comfyUI-llama-TE"
if [ -d "$LLAMATE_DIR" ]; then
    SKILL_SRC="$REPO_DIR/prompts/qwen_image_2.1"
    if [ -d "$SKILL_SRC" ]; then
        mkdir -p "$LLAMATE_DIR/skills"
        cp -f "$SKILL_SRC"/*.md "$LLAMATE_DIR/skills/" 2>/dev/null && \
            echo "已把 prompts/qwen_image_2.1/*.md 复制到 comfyUI-llama-TE/skills/（Skill加载器可选）"
    fi
    if ! python3 -c "import llama_cpp" 2>/dev/null; then
        echo "提示: comfyUI-llama-TE 需要 llama-cpp-python（昇腾 aarch64 无官方 wheel）。请执行:"
        echo "      PYTHON=<ComfyUI的python> bash scripts/install_llama_cpp.sh"
    fi
fi

# --- kisr 装完后的兼容处理与自检 ---
# peft 0.17.x 与 transformers 5 不兼容（import 时报 cannot import name 'HybridCache'），SeedVR2 / Easy-Use 会加载失败；
# kisr 本身不依赖 peft，pip 不会主动升它，所以只要环境里是 transformers 5 且 peft < 0.18 就补升一次
if [ -d "$NODES_DIR/$KISR_NAME" ] || [ "$KISR_SEL" = 1 ]; then
    if python3 -c "import transformers, sys; sys.exit(0 if int(transformers.__version__.split('.')[0]) >= 5 else 1)" 2>/dev/null; then
        PEFT_VER=$(python3 -c "from importlib.metadata import version; print(version('peft'))" 2>/dev/null || echo "")
        if [ -n "$PEFT_VER" ] && ! python3 - "$PEFT_VER" <<'PY'
import sys
v = [int(x) for x in sys.argv[1].split(".")[:2] if x.isdigit()]
sys.exit(0 if v >= [0, 18] else 1)
PY
        then
            echo "peft $PEFT_VER 与 transformers 5 不兼容，升级到 peft>=0.18"
            "${PIP[@]}" "peft>=0.18" || FAILED+=("peft>=0.18")
        fi
    fi
    if [ "$KISR_SEL" = 1 ]; then
        if python3 - <<'PY'
import importlib, importlib.util, sys
bad = []
for m in ("transformers", "huggingface_hub", "diffusers", "accelerate", "safetensors"):
    try: importlib.import_module(m)
    except Exception as e: bad.append(f"{m}: {type(e).__name__}: {e}")
try:
    importlib.util.find_spec("peft") and importlib.import_module("peft")
except Exception as e:
    bad.append(f"peft: {type(e).__name__}: {e}")
try:
    from transformers.utils import is_torch_available
    if not is_torch_available(): bad.append("transformers 认不出 torch（torch 版本过低？）")
except Exception as e:
    bad.append(f"transformers.utils: {e}")
import transformers, huggingface_hub
print(f"kisr 依赖自检: transformers {transformers.__version__} / huggingface_hub {huggingface_hub.__version__}")
for b in bad: print("  !!", b)
sys.exit(1 if bad else 0)
PY
        then
            echo "  依赖自检通过"
        else
            FAILED+=("kisr(依赖自检)")
            echo "!! kisr 依赖自检失败。回退办法（kisr 将不可用，其它节点恢复原状）:"
            if [ -n "$KISR_BACKUP" ]; then
                echo "     python3 -m pip install -r $KISR_BACKUP && rm -rf $NODES_DIR/$KISR_NAME"
            else
                echo "     python3 -m pip install \"transformers>=4.51,<5\" \"huggingface-hub<1\" \"diffusers<0.41\" \"tokenizers<0.23\" && rm -rf $NODES_DIR/$KISR_NAME"
            fi
        fi
    fi
fi

if [ ${#FAILED[@]} -gt 0 ]; then
    echo "!! 未完全成功: ${FAILED[*]}"; exit 1
fi
echo "自定义节点安装完成，重启 ComfyUI 生效"
