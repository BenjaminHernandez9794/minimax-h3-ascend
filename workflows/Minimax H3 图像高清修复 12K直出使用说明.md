# Minimax H3 图像高清修复 12K直出 · 使用说明（昇腾适配版）

> 工作流文件：`workflows/Minimax H3 图像高清修复 12K直出_昇腾适配.json`
> 作者：孤海 FOTO（B站）。原视频：《Minimax-H3 图像高清修复新王 一个节点直出12K》 https://www.bilibili.com/video/BV1jw1gzQEnt
> 本文档说明这条工作流在昇腾 910B 上怎么用，以及有哪些坑。

---

## 1. 它是做什么的

这是一条**图像高清修复 / 超分放大**工作流，拿一张模糊、低清、油腻或有点脸崩的图，用 **MiniMax-H3 Image** 这个图像模型把它重绘成高清大图，**最高一次直出到 12K 长边**。它不是传统的插值放大（那种只是把像素拉大、不会增加细节），而是模型**重新生成**内容，所以脸、皮肤、毛发、衣服纹理这些细节是真·补出来的。

整条流只有一个核心节点：孤海工具箱的 **「Minimax H3 图像高清修复 分块」**。它内部自己搭了一套子图（加载模型 → 分块编码 → 逐块采样 → 拼接对齐 → 颜色还原），所以画布上看起来就是「一个节点搞定」。

**适合**：人像精修、老照片 / 低清图修复、出图后的放大出片。
**不适合**：指望它修好**文字**。视频标题自己也点明了「文字高清它不行」——重绘会把小字改乱，图里有重要文字的慎用。

---

## 2. 画布节点

| 节点 | 作用 |
|------|------|
| `加载图像`（LoadImage） | 放入要修复的原图 |
| `Minimax H3 图像高清修复 分块`（孤海） | 核心，所有参数都在这里 |
| `图像对比`（Image Comparer, rgthree） | 左右拖动对比修复前后 |
| `保存图像`（SaveImage） | 存结果，文件名前缀 `Minimax-H3高清放大` |

连线：原图同时进「核心节点」和「对比节点 B」，核心节点的输出进「对比节点 A」和「保存」。

---

## 3. 昇腾适配改了什么

本仓库版相对作者原版**只改了一处**：

- **文本编码器（CLIP）从 `qwen3vl_32b_minimax_h3_nvfp4_awq.safetensors` 换成 `qwen3vl_32b_minimax_h3_int8_convrot.safetensors`。**
  原因：`nvfp4` 是 **NVIDIA FP4** 量化格式，依赖英伟达显卡专有的 FP4 Tensor Core，昇腾没有这个硬件，加载/推理会失败。`int8_convrot` 是同一出处（Comfy-Org/MiniMax-H3-Image）的 INT8 版本，昇腾可用。代价是显存占用更大：**26.5GB vs 15.3GB**。

核心节点内部用的是 ComfyUI **原生采样**（`CLIPLoader type=minimax` + 原生注意力），**不含** SageAttention / comfy-kitchen 这类英伟达专用加速核，所以除了上面那一处，不需要再动别的。

> 打开工作流时，如果 CLIP 下拉里显示的仍是 nvfp4 那个名字（比如你从别处拿到的是原版），手动在节点里把 CLIP 改选成 `qwen3vl_32b_minimax_h3_int8_convrot.safetensors` 即可。

---

## 4. 安装

### 4.1 节点
```bash
bash scripts/install_nodes.sh goohai
```
`goohai` = 孤海工具箱（Goohaitools-comfyui），「Minimax H3 图像高清修复 分块」就在里面。它依赖 `scipy / scikit-image / opencv`，`install_nodes.sh` 会自动装（torch / opencv 用仓库统一的处理，不会破坏 torch_npu）。

### 4.2 模型
```bash
bash scripts/download_models.sh -l h3_image_upscale.txt --dry-run   # 先看清单
bash scripts/download_models.sh -l h3_image_upscale.txt             # 默认约 49GB
```
默认下三个文件，放到 `models/` 对应目录：

| 文件 | 目录 | 大小 | 说明 |
|------|------|------|------|
| `minimax_h3_image_pruned_int8_convrot.safetensors` | `diffusion_models/` | ~20.5GB | H3 Image 主模型 |
| `qwen3vl_32b_minimax_h3_int8_convrot.safetensors` | `text_encoders/` | ~26.5GB | 文本编码器（昇腾用 INT8） |
| `minimax_h3_image_vae_fp16.safetensors` | `vae/` | ~1.2GB | H3 Image VAE |

可选精度（替代 int8 主模型，二选一）：`--with bf16`（~40GB，更清更吃显存）、`--with w4a8`（~12.5GB，更省显存）。

### 4.3 放大 LoRA（重要）
节点里默认选的 LoRA 是 **`minimax-H3-image-高清放大_GH.safetensors`**（`_GH` 是孤海自带文件）。**这个文件没有在 HuggingFace / Civitai 公开**，要从作者渠道拿（B站「孤海FOTO」主页、微信 goohai666）。

- **没有它也能跑**：把节点的 `LoRA` 选成「**无**」，由 H3 Image 主模型本身做高清修复，只是放大/锐化的风格不完全等同作者演示。
- **要公开替代**：清单里带了一个可选的公开放大 LoRA（JonXL 的 `h3_upscale_1920.safetensors`，~0.58GB）：
  ```bash
  export CIVITAI_TOKEN=你的token
  bash scripts/download_models.sh -l h3_image_upscale.txt --with upscale_lora
  ```
  下好后在节点 `LoRA` 里改选它即可。

---

## 5. 参数怎么调

核心节点的参数（括号是工作流默认值）：

- **提示词**（默认「保持构图与颜色不变，将图像高清还原为惊人的8K画质。」）：描述想要的画质方向。做修复一般保持这句即可，别写太多具体内容，否则模型会按提示词改画面。
- **输出长边**（3072）：最终图的长边像素，范围 2048–12800。想要 12K 就拉到 12800。**拉得越高越吃显存和时间**，昇腾上先从 3072 / 4096 试起。
- **分块尺寸**（3072）：每块的边长，范围 1536–4096。图比分块大时自动切块、逐块重绘再拼起来，**所以长边再大也不会一次性爆显存**，代价是块数多、时间长。显存紧就把分块调小（如 2048）。
- **视觉编码尺寸**（1280）：参考图送进 VAE/视觉编码的短边，可选「跟随分块 / 1024 / 1280 / 1536 / 1792 / 2048」。越大越贴合原图细节、越慢。
- **步数**（6）、**采样器**（lcm）、**调度器**（simple）：默认是配合高清放大 LoRA 的少步快出设置，不建议随意改。**没用那个 LoRA 时**，6 步 lcm 可能偏糊，可把步数加到 8–12 试试。
- **颜色匹配**（无）：可选 `wavelet / lab / adain / mkl`，把结果的色调往原图拉回。原图颜色正常时留「无」；重绘后偏色就选 `wavelet` 或 `lab`。
- **LoRA / LoRA强度 / LoRA2 / LoRA数量**：挂放大 / 风格 LoRA。默认挂 1 个高清放大 LoRA、强度 1。
- **释放模型**（false）：跑完是否卸载模型腾显存。批量连跑留 false（省得反复加载）；单张 + 显存紧可设 true。

分块机制细节：块之间至少 **256 像素重叠**、中心 **96 像素羽化**，逐块做像素对齐再拼，所以接缝一般看不出来。

---

## 6. 昇腾上的注意事项

1. **显存**：INT8 文本编码器 26.5GB + 主模型 20.5GB，加上分块采样的中间显存，**对显存要求不低**。爆显存时的顺序：先调小「输出长边」→ 调小「分块尺寸」→「释放模型」设 true →（可选）主模型换 `w4a8`。
2. **文字别指望**：重绘会改写小字，图里有关键文字（海报标题、证件信息）的不要用这条流修。
3. **速度**：12K 直出要切很多块、逐块跑，时间长。先用小尺寸确认效果满意，再拉高长边出成品。
4. **提示词要克制**：这是修复不是生图，提示词写太多具体内容会让模型「改画」而不是「修图」。
5. **nvfp4 文件不要下**：清单里给的是 INT8。如果你手里已有 nvfp4 的文本编码器，昇腾用不了，别选它。
6. **未在 910B 实测**：本适配基于代码与模型来源核对（节点走原生采样、换掉 nvfp4 编码器），尚未在真实 910B 上跑通，首次运行若报错按上面「显存」一节逐项降参，或把问题反馈回来。

---

## 7. 文件对应关系速查

| 东西 | 位置 |
|------|------|
| 工作流 | `workflows/Minimax H3 图像高清修复 12K直出_昇腾适配.json` |
| 本说明 | `workflows/Minimax H3 图像高清修复 12K直出使用说明.md` |
| 模型清单 | `model_lists/h3_image_upscale.txt` |
| 节点 | `scripts/install_nodes.sh goohai`（孤海工具箱） |
| 高清放大 LoRA `_GH` | 作者渠道（B站 孤海FOTO / 微信 goohai666），或用公开替代 `--with upscale_lora` |
