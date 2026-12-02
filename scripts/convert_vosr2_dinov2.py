#!/usr/bin/env python3
# 把 VOSR2 的 DINOv2-L 原始权重 dinov2_vitl14_pretrain.pth（torch pickle）就地转换成
# 节点真正读取的 dinov2_vitl14.safetensors，放进 bundle 目录。
#
# 背景：ComfyUI-VOSR2 的加载器只用 safe_open 读 .safetensors；DINOv2-L 在上游是 .pth，
# 所以节点第一次运行时会联网 hf_hub_download 拉 .pth 再转成 safetensors。预先用
# model_lists/vosr2_seedvr2.txt 下好 .pth 后，跑这个脚本转一次，bundle 里就有了
# dinov2_vitl14.safetensors，节点加载时 vision_missing=False → 不再联网。
#
# 转换逻辑与节点的 _convert_dinov2_pth_to_safetensors 一致：读成扁平 state_dict，
# 只留 Tensor、置为 contiguous，原子写出。优先用 ComfyUI 的 comfy.utils.load_torch_file
# （与节点完全同路径），不可用时回退到 torch.load(weights_only=True)+常见外壳解包。
#
# 用法（用 ComfyUI 的 python 跑）：
#   COMFY_HOME=/path/to/ComfyUI python3 scripts/convert_vosr2_dinov2.py
#   python3 scripts/convert_vosr2_dinov2.py --keep-pth        # 转换后保留 .pth（默认删除以省 1.2GB）
#   python3 scripts/convert_vosr2_dinov2.py --models-dir DIR  # 直接指定 models 目录
import argparse
import os
import sys
from pathlib import Path

PTH_NAME = "dinov2_vitl14_pretrain.pth"
SAFE_NAME = "dinov2_vitl14.safetensors"


def find_models_dir(explicit):
    if explicit:
        return Path(explicit)
    home = os.environ.get("COMFY_HOME")
    if not home:
        # 仓库根的 .comfy_home（setup.sh 写入）
        here = Path(__file__).resolve().parent.parent
        f = here / ".comfy_home"
        if f.is_file():
            home = f.read_text().strip()
    if not home:
        home = "/mnt/workspace/ComfyUI"
    return Path(home) / "models"


def load_state_dict(src: Path):
    # 优先走 ComfyUI 自己的加载器（weights_only + 单键/ state_dict 解包），与节点一致
    try:
        import comfy.utils  # 需在 ComfyUI 目录下、用其 python 才能 import
        state = comfy.utils.load_torch_file(str(src), safe_load=True)
        if isinstance(state, dict):
            return state
    except Exception:
        pass
    import torch
    obj = torch.load(str(src), map_location="cpu", weights_only=True)
    if isinstance(obj, dict):
        for k in ("state_dict", "model", "module", "teacher"):
            if k in obj and isinstance(obj[k], dict):
                obj = obj[k]
                break
    return obj


def convert(src: Path, dest: Path, keep_pth: bool) -> bool:
    import torch
    from safetensors.torch import save_file
    state = load_state_dict(src)
    if not isinstance(state, dict):
        print(f"  [跳过] {src.name}: 不是扁平 state_dict（type={type(state).__name__}）")
        return False
    tensors = {k: v.contiguous() for k, v in state.items() if isinstance(v, torch.Tensor)}
    if not tensors:
        print(f"  [跳过] {src.name}: 未找到张量")
        return False
    dest.parent.mkdir(parents=True, exist_ok=True)
    tmp = dest.with_name(dest.name + ".tmp")
    save_file(tensors, str(tmp))
    tmp.replace(dest)
    print(f"  [完成] {dest} （{len(tensors)} 个张量，{dest.stat().st_size/1e9:.2f}GB）")
    if not keep_pth:
        try:
            src.unlink()
            print(f"  [清理] 删除原始 {src.name}（省约 1.2GB，如需保留用 --keep-pth）")
        except OSError:
            pass
    return True


def main():
    ap = argparse.ArgumentParser(description="VOSR2 DINOv2-L .pth → .safetensors 预转换")
    ap.add_argument("--models-dir", default=None, help="ComfyUI models 目录（默认取 COMFY_HOME/models）")
    ap.add_argument("--keep-pth", action="store_true", help="转换后保留原始 .pth")
    args = ap.parse_args()

    try:
        import torch  # noqa: F401
        from safetensors.torch import save_file  # noqa: F401
    except Exception as e:
        print(f"[提示] 缺少 torch / safetensors，跳过 DINOv2 预转换：{e}")
        print("      请用 ComfyUI 的 python 运行本脚本；否则 VOSR2 节点会在首次运行时联网自动转换。")
        return 0

    vosr2_root = find_models_dir(args.models_dir) / "vosr2"
    if not vosr2_root.is_dir():
        print(f"[提示] 未找到 {vosr2_root}，无 VOSR2 bundle 可转换。")
        return 0

    did = 0
    for bundle in sorted(p for p in vosr2_root.iterdir() if p.is_dir()):
        pth = bundle / PTH_NAME
        safe = bundle / SAFE_NAME
        if safe.is_file():
            continue
        if not pth.is_file():
            continue
        print(f"[转换] {bundle.name}: {PTH_NAME} → {SAFE_NAME}")
        if convert(pth, safe, args.keep_pth):
            did += 1
    if did == 0:
        print("[DINOv2] 无需转换（已存在 safetensors 或未下载 .pth）。")
    return 0


if __name__ == "__main__":
    sys.exit(main())
