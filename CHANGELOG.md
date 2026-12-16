# 更新记录

> 这个仓库是**活的** —— 每次真机实测、每个新机型、每个新坑都会记在这里。
> 如果你看到某个仓库内容和这里一模一样但**没有后续更新**，那大概率是搬运的死仓库。

## 2026-12-16（ComfyUI 同步到 v0.49.1）
- `setup.sh` latest → ComfyUI v0.49.1（`0df3a9ad`）+ 新分支 `ascend-npu-v0.49.1`（v0.49.1 + 3 个昇腾提交 + 1 个兼容修复）与离线补丁 `assets/patches/comfyui-0df3a9ad.patch`（干净 v0.49.1 上 `git apply --check` 通过）。原 v0.47.0 降为 `--profile v0.47.0` 回退；CI pinned 同步。
- 上游 v0.48 起 MiniMax-H3 的 DiTBlock 在 token 数 >8192 时把 MLP 分两半算（fc1 中间缓冲减半），NPU 分支原样保留；v0.48 也新增无缝平铺（seamless tiling），它的环面布局覆盖整段序列，与补丁的序列并行切片不兼容 → 开启平铺时自动不走序列并行（结果一致，只是没有多卡加速）。
- 冲突处理：`comfy/sd.py`（上游新增 `comfy.model_state` 导入、VAE `seamless_tiling` 属性，与补丁的 `checkpoint_source`、`inference_mode(False)` 并存）；`comfy/text_encoders/llama.py`（上游 FixedKV `cast` 上下文包住层调用，补丁的张量并行参数 `tp_kwargs` 一并传入）。
- CPU 单测 31 passed / 4 failed（4 个需 npu 设备，与 v0.47.0 基线一致）。910B 未实测。
## 2026-12-07（新增 MiniMax-H3 Image 一图生四宫格分镜昇腾适配工作流）
- `workflows/MiniMax-H3-Image_四宫格_昇腾适配.json`：输入一张人物图，`TextGenerateV2`（qwen3.5-9B）把一句分镜指令扩写成长描述，H3 Image 直出上下四格连续分镜。
  - 昇腾适配只改两个加载器的 Windows 反斜杠路径：节点 30 `MiniMax-H3\qwen3vl_32b_minimax_h3_int8_convrot.safetensors` → 去掉 `MiniMax-H3\`；节点 31 `MiniMax-H3-image\minimax_h3_image_vae_fp16.safetensors` → 去掉 `MiniMax-H3-image\`。Linux 下 ComfyUI 按文件名找 `text_encoders/`、`vae/`，反斜杠子目录匹配不到。
  - 其余节点全是 ComfyUI 内置，无 Sage / comfy-kitchen / nvfp4 / Windows .pyd 的启用节点，不用动。两个清显存节点（VRAMCleanup/RAMCleanup）工作流里本就是旁路(mode 4)，连线原样保留。
  - 主图条件编码器用默认 qwen3vl-32B int8；提示词增强编码器 qwen3.5-9B 用工作流自带的 `w4a8_gptq`（内部 `asym_w4a8_int8`：int4 权重 + fp8 组缩放），走仓库 NPU INT8 补丁（`npu_quant_matmul`，不支持的形状自动 `dequantize()` 成 bf16 跑 `F.linear`），910B 可用；报错可换 int8_convrot。
  - 末尾「颜色调整」子图用内置 `GLSLShader`（EGL/ANGLE + Vulkan）。无头昇腾机需装软件 GL/Vulkan 栈（`apt install mesa-vulkan-drivers`，走 llvmpipe CPU）；缺了只有这一张调色图失败，主四宫格图在它之前的保存节点已落盘。
- `scripts/install_nodes.sh`：新增 `memclean`（LAOGOU-666/Comfyui-Memory_Cleanup，仅依赖 psutil，Linux 分支 soft_empty_cache + drop_caches，NPU 可用）和别名 `h3image4grid = memclean,npumon`。
- `model_lists/h3_image_upscale.txt`：与 12K 放大共用一个清单，新增标签 `grid4`（qwen3.5-9B w4a8_gptq，约 7.3GB）和 `grid4_int8`（int8_convrot 替代，约 9.7GB）。四宫格 = `--with grid4`。
- README 工作流计数 23 → 24。未在 910B 实测（转换/路径为静态核对，GLSL 在 aarch64 沙箱用 llvmpipe 跑通）。

## 2026-12-06（Qwen-Image 2.1 角色设定图昇腾适配 + Kandinsky ImageSR 2.0 节点）
- 新增 `workflows/Qwen-Image-2.1_角色设定图_昇腾适配.json`、`workflows/Qwen-Image-2.1-Turbo_角色设定图_昇腾适配.json`：AusBoss「Qwen Image 2.1 Character Sheet」v1.1 常规版 / Turbo 版（Civitai 3036114）。一张照片出四视角，可加头部特写 / 四种表情、SeedVR2 2x、逐视角重绘。全是 ComfyUI 内置节点 + ComfyUI-AusBoss 纯 Python 节点，模型都是 INT8 ConvRot，节点和连线未改，旁路节点（两版各 16 个，含子图内）原样保留；只在说明卡末尾加了昇腾段落。
- 新模型清单 `model_lists/qwen_image_2.1_charsheet.txt`：默认常规 UNet + Qwen3-VL TE + VAE（约 17.3GB），标签 `turbo` / `fast`（Viggle Turbo LoRA v0.3）/ `seedvr2`（3B INT8 + EMA VAE）/ `heretic`（FP8 去审查 TE，910B 不建议）/ `kisr`。
- `install_nodes.sh` 新增 `ausboss`（ausboss/ComfyUI-AusBoss）、`kisr`（T8mars/Comfyui-Kandinsky-ImageSR-2.0-T8）和别名 `qwen21sheet`；`kisr` 加进 `qwen21-full`、`moss-full`。
- 新增节点补丁机制 `NODE_PATCH`：克隆/更新后自动打 `assets/patches/nodes/<补丁>`，更新前先撤补丁避免 `pull --ff-only` 失败，打不上时报错进失败列表。首个补丁 `kandinsky-imagesr-2.0-t8-npu.patch`（基于 T8 v1.2.0 `38be2f8`）：放行 `npu` 设备、NPU BF16 autocast、NPU 下强制 eager SDPA / 不编译 / 单卡、FP8(TorchAO) 在 NPU 上明确报错、NPU OOM 一并捕获。
- `moss_image.txt`、`qwen_image_2.1_turbo.txt`、`qwen_image_2.1_outfit.txt` 加 `kisr` 标签：`t8star/Kandinsky-ImageSR-2.0-Comfy` 的 BF16 ×1/×2/×4 单体（约 8.1GB，`diffusion_models/`）。所有新链接已 dry-run 验证。
- 注意：Kandinsky 节点依赖 `diffusers>=0.41`、`transformers>=5.20,<6`，会升级环境中的 transformers。两项均未在 910B 实测。

## 2026-12-02（VOSR2 的 DINOv2-L 预先下好，不再首次运行联网）
- `model_lists/vosr2_seedvr2.txt` 新增 DINOv2-L 原始权重 `torch_cache/checkpoints/dinov2_vitl14_pretrain.pth`（约 1.2GB，清单总量 14.6→15.8GB），一次下全，不用节点首次运行再联网拉。
- 新增 `scripts/convert_vosr2_dinov2.py`：把 `.pth` 就地转成节点真正读取的 `dinov2_vitl14.safetensors`（节点只用 safetensors，上游只有 .pth）。转换逻辑与节点的 `_convert_dinov2_pth_to_safetensors` 一致（优先 `comfy.utils.load_torch_file`，否则 `torch.load(weights_only=True)`；只留张量、置 contiguous、原子写出），转完默认删 `.pth` 省 1.2GB（`--keep-pth` 保留）。幂等：已有 safetensors 就跳过。
- `scripts/download_models.sh` 下载后自动调用上面的转换（用 `$PYTHON` 或 `python3`，能 import torch/safetensors 才转）；缺 torch 时打印提示并跳过，此时 VOSR2 节点首次运行仍会自己下载转换（需 `HF_ENDPOINT` 镜像）。`--dry-run` 不触发转换。
## 2026-12-02（ComfyUI 同步到 v0.47.0，新增 ModelMergeMiniMaxH3 节点）

- ComfyUI-npu fork 新建分支 `ascend-npu-v0.47.0` = tag `v0.47.0`（`4ff9e843`）+ cherry-pick 三个昇腾补丁提交（H3 NPU 适配、RMSNorm/SQLite 修复、H3 视频 VAE 16px 残影修复）。只有一处冲突：`comfy_extras/nodes_minimax_h3.py` —— v0.47.0 上游新增了 `ModelMergeMiniMaxH3` 节点，正好落在补丁新增 `MiniMaxH3VAEDecodeParallel` 的同一位置；两者都保留，节点列表两项都登记。其余 27 个文件零冲突。
- CPU 单测（torch 2.15 sandbox，`--cpu`，先 `enable_args_parsing()` 再 `pytest.main`）：**31 passed / 4 failed**，4 个失败全是 `torch.device("npu:0")` 这类需要真机 torch_npu 的用例，与 v0.46.x 基线一致，无回归。910B 真机未测。
- `setup.sh`：`latest` 档切到 v0.47.0（`4ff9e843` + `ascend-npu-v0.47.0` + 新补丁 `assets/patches/comfyui-4ff9e843.patch`）；原 `latest`（v0.46.4）降为 `--profile v0.46.4` 回退档，其余 v0.46.0 / v0.45.5 / v0.44 / legacy 不变。离线补丁已在干净 `v0.47.0` worktree `git apply --check` 通过。
- CI `patch-check.yml` 的 `pinned` ref 与补丁文件名同步到 v0.47.0；README 版本表、分支映射同步。

## 2026-12-01（新增 VOSR2 + SeedVR2 极速高清修复昇腾适配工作流）
- 修复 `scripts/dl_models.py` 下载非 LFS 小文本文件（`args.json`、`config.json` 等）报 `分段不完整 816/20` 的问题：HF 及其镜像给这类文件返回的 Content-Length 可能是压缩后长度或中转页长度，与实际 GET 到的字节数不符，分段+长度断言会误判。现在对没有 LFS 元数据（无 sha）且声明大小 ≤16MB 的文件改用单连接整文件下载，以实际返回字节为准（`SMALL_FILE_MAX_MB` 可调）。LFS 权重（有 sha）仍走原来的分段+校验+断点续传。VOSR2 的 args.json/config.json 正是这种情况。

- `workflows/VOSR2+SeedVR2_极速高清修复_昇腾适配.json`：先 VOSR 2.0 一步 4 倍放大，再 SeedVR2 7B 一步精修。
  - `KSamplerAdvanced` 调度器 `beta57` → `beta`。`beta57` 是 RES4LYF 插件注册的，原生 ComfyUI 没有，会报 value not in list。工作流只采 1 步，两种 beta 调度都是 [sigma_max, 0]，结果一样。
  - 两个 `GH_ImageVideoComparer` 去掉了 RunningHub 的临时预览缓存（指向 RunningHub 的 COS 地址），不影响执行。
  - 其余节点和连线不动，1 个旁路节点保留。
- `VOSR2ModelLoader` / `VOSR2Upscale` 来自 ylchen333/ComfyUI-VOSR2：纯 PyTorch（SDPA 注意力，CPU 随机数），设备走 comfy.model_management，NPU 可用。`install_nodes.sh` 新增 `vosr2` 和别名 `vosr2sr`。
- 新模型清单 `model_lists/vosr2_seedvr2.txt`（约 14.6GB）：CSWRY/VOSR 的 VOSR2 DiT + Qwen-Image 2D VAE 放到 `models/vosr2/VOSR2/`，加 SeedVR2 7B int8 + VAE。DINOv2-L 由节点首次运行时自己下载转换（需要 HF_ENDPOINT 镜像）。
- 未在 910B 实测。

## 2026-12-01（新增 MOSS 文生图昇腾适配工作流）

- `workflows/MOSS-Image_文生图_昇腾适配.json`：用户的 MOSS 文生图工作流。节点都能在 NPU 上跑（没有 Sage / comfy kitchen 注意力 / Windows .pyd 的启用节点），所以只改了：
  - 加载器文件名对齐模型清单：`Moss_image_sft_bf16` → `Moss_image/moss_image_sft_bf16.safetensors`，`Moss_qwen3.5_9b_int8_convrot` → `qwen3.5_9b_int8_convrot.safetensors`，`Klein和Moss_flux2_vae` → `flux2-vae.safetensors`（子图内外同步）。
  - `easy stylesSelector` 的 `krea2_397styles-photography_摄影`（第三方 Civitai 风格包，不在 Easy-Use 里，缺了会报 value not in list）→ `fooocus_styles`。原工作流没选任何风格，节点直接透传，出图不变。
  - 旁路节点 12 个原样保留（含 comfyUI-llama-TE 反推子图）。
- `install_nodes.sh`：新增 `zzm`（jimzzm/comfyui-zzm，LoRA Loader 🆎）、`wasns`（WAS Node Suite，WASFreeMemory）、`pysssss`（ComfyUI-Custom-Scripts，PlaySound）和别名 `mosst2i`。
- `moss_image.txt`：新增标签 `t2iloras`，下载「美学」组默认启用的 4 个 Civitai LoRA（TJFilm V1、Fever Dream、Afterlight、Midjourney Style SFT）。Afterlight 按名字推断；「更多细节KOOK-Base-观澜」在 Civitai 上没找到，要自己拷。
- 未在 910B 实测。

## 2026-12-01（Qwen-Image 2.1 两个工作流恢复被删掉的已旁路节点）

- `workflows/Qwen-Image-2.1_图像编辑+生图流_昇腾适配.json`：放回原工作流里 5 个已旁路（bypass）的节点和它们的连线：TE_Qwen_Image_2_1_Prompt_Enhancer ×2、TE_text_display ×2、TESpeedQwenImage21（653）。现在旁路节点 31 个，和原版一致。
- `workflows/Qwen-Image-2.1_自定义skill+姿态+放大_昇腾适配.json`：放回 4 个已旁路节点和连线：TE_text_display（261）、TESpeedVOSR2Settings/Image/Loader（274–276）。旁路节点 17 个，和原版一致。
- 这些节点在 NPU 上装不了（tl2012tl 的 Windows .pyd），载入时前端会提示缺节点，可以忽略；它们处于旁路状态，不参与执行。原来被启用、因为 NPU 不能跑而替换掉的节点（例如 TESpeedQwenImage21 #649）不受这次改动影响。
- 其余已适配的工作流已逐个核对，旁路节点都没少。

## 2026-11-30（撤回 #37 的控件重排：H3 12K 工作流恢复原 widgets_values 顺序）

- #37 判断错了，已回退。孤海「Minimax H3 图像高清修复 分块」最新版（2a87be1）的前端 JS（`web/js/goohai_h3_tiled_upscale.js` `installLoraControls`）会把 `LoRA2`、`LoRA2强度` 挪到 `LoRA强度` 后面，所以前端序列化顺序是 `…LoRA强度, LoRA2, LoRA2强度, 提示词, 输出长边 … 释放模型, LoRA数量`，和后端 `INPUT_TYPES` 顺序不同。工作流原来的数组就是这个顺序，是对的；#37 按后端顺序重排后，前端载入整体错 2 位（提示词显示 3072、输出长边 1280、分块尺寸变成种子值）。已恢复原顺序，保留 #37 里 `widgets_values_named` CLIP 改 int8_convrot 那处。
- 之前那 5 个校验报错的真正原因：机器上装的是旧版孤海节点（9d4acc9，2026-11-25，还没有 LoRA2 控件），旧节点读新工作流时同样错 2 位。**更新孤海节点到最新版**（`bash scripts/install_nodes.sh goohai` 会对已装节点 `git pull`）即可，这个 JSON 不用再改。

## 2026-11-30（修复 H3 图像高清修复 12K 工作流参数错位 5 报错）

- `workflows/Minimax H3 图像高清修复 12K直出_昇腾适配.json` 核心节点「Minimax H3 图像高清修复 分块」(孤海) 载入后报 **5 个错**（步数超范围、采样器/调度器/视觉编码尺寸/颜色匹配 无效）。根因：该节点现版本 `INPUT_TYPES` 的控件顺序是 `…LoRA强度 → 提示词 → 输出长边 …`，而工作流里 `widgets_values` 还是**旧控件顺序**（LoRA强度后面多了 `LoRA2/LoRA数量` 再到提示词），positional 绑定整体平移——种子默认值 `833914818116436` 落到了「步数」上（超 1–10000 范围），`fixed`/`6`/`lcm` 落到了采样器/调度器/颜色匹配上。按节点源码的控件顺序把 `widgets_values` 重排为正确对位（输出长边 3072 / 分块尺寸 3072 / 视觉编码尺寸 1280 / 种子 833914818116436 / 生成后控制 fixed / 步数 6 / 采样器 lcm / 调度器 simple / 颜色匹配 无 / 释放模型 false / LoRA2 无 / LoRA2强度 1 / LoRA数量 1），逐项通过节点的范围与选项校验（0 报错）。
- 顺手修正 `widgets_values_named` 里残留的 `CLIP: qwen3vl_32b_minimax_h3_nvfp4_awq`（N 卡 FP4，昇腾不支持）→ `qwen3vl_32b_minimax_h3_int8_convrot`，与 positional 数组及昇腾适配说明一致。

## 2026-11-30（FeiHou-Easy-H3 缺 torchaudio 导致节点加载失败）

- `ComfyUI-FeiHou-Easy-H3/nodes.py` 顶部硬 `import torchaudio`（只用来做音频重采样 `torchaudio.functional.resample`），缺它整个节点 `ModuleNotFoundError: No module named 'torchaudio'` 加载失败。该节点 `requirements.txt` 没列 torchaudio，而 `install_nodes.sh` 装依赖时统一过滤掉 `torch*` 系列 → 永远装不上。现 `scripts/install_nodes.sh` 在装了 `feihou`/`h3remix` 后补一步：按已装 torch 版本装「能真正 import」的 `torchaudio==<torch 版本>`，装上却 import 崩（与 torch ABI 不匹配）则卸掉以免静默弄挂其它依赖 transformers 的节点，并打印手动办法。
- 旁注：启动日志里 `KJNodes: PatchTritonVAE ... No module named 'triton'` 是**无害的**——triton 没有昇腾/aarch64 轮子，只有 `PatchTritonVAE` 这一个可选节点不可用，KJNodes 其余节点与 H3 Remix 工作流不受影响。

## 2026-11-30（N 卡部署脚本 setup_nvidia.sh 对齐 setup.sh）

- 把 `setup.sh` 的通用能力同步进 `scripts/setup_nvidia.sh`（去掉所有昇腾/NPU 相关）：`--comfy-home`（记到 `.comfy_home`，其它脚本沿用）、`--gh-proxy`（GitHub 代理，失败自动回退直连）、`--nodes`（调 `install_nodes.sh`）、`--no-install-uv`/`USE_UV`（uv 加速，经 `scripts/pip_fast.sh`，失败回退 pip）、`-h`。torch 走 CUDA 通道（`--cuda cu124`，默认 cu124，50 系 Blackwell 用 cu128），已装则不重装；依赖安装沿用 setup.sh 的 pip 约束锁版本、模板元包 `--no-deps`+补 core/json、坏 torchaudio 卸载、pip<20.3 自动升级等逻辑。保留原有「锁定 commit 克隆原生 ComfyUI + 官方 Turbo 节点 + 装工作流 + `download_models_nvidia.sh`」路线，不打补丁。未在 N 卡真机实测。

## 2026-11-30（H3 视频 VAE 网格残影修复）

- 对齐社区补丁 [congcong0910/ComfyUI-v046-Ascend-Patch](https://gitcode.com/congcong0910/ComfyUI-v046-Ascend-Patch) 的 **H3 视频 VAE 右半屏/尾段 16px 网格残影** 修复（其 1.1 项）：`comfy/ldm/minimax/vae.py` 的 `tiled_decode` 改为**每个空间 tile 单独解码**（原来按显存批量拼 tile，昇腾上批量会选到不同 decoder kernel，产生 16px 周期网格），并用参考实现的 row-tail 交叉淡化合成（`row_tails`）替换 canvas-strip 合成。离线补丁 `assets/patches/comfyui-4fcb6625.patch` 同步重生成，已在干净 v0.46.4 worktree `git apply --check` 通过。
- 对齐核对：该社区补丁其余五项（1.2 多参考图阶段级显存释放、1.3 Turbo v4 LoRA clone 注入、1.4 Ascend INT8 线性层、1.5 RMSNorm 冲突、1.6 ConvRot fast path）本仓库 `ascend-npu-v0.46.4` 分支**已在 core 内实现且更完整**，无需再移植。其 Turbo v4 节点（ComfyUI-MiniMax-H3-Turbo-046，含 5.5MB 权重）为可选节点，未纳入。
- 仍为 CPU 侧校验，910B/950 真机未实测。

## 2026-11-30（ComfyUI v0.46.4）

- `setup.sh` 的 `latest` 档升级到 **ComfyUI v0.46.4**（`4fcb6625`，v0.46.0 之后 31 个提交，均为 Partner Nodes 与 workflow-templates 版本更新，不触及昇腾补丁所改文件），默认切到 fork 分支 `ascend-npu-v0.46.4`；离线补丁 `assets/patches/comfyui-4fcb6625.patch`。
- 昇腾补丁（`d9cdb0fa` Ascend NPU support + `41f55565` RMSNorm/SQLite 修复）从 v0.46.0 原样 cherry-pick 到 v0.46.4，无冲突；已在干净的 v0.46.4 worktree 上 `git apply --check` 通过、Python 语法校验通过。
- 新增 `--profile v0.46.0`（上一版 latest，`a277b5bf` + `comfyui-a277b5bf.patch`，分支 `ascend-npu-v0.46.0`）作为回退；`v0.45.5`、`v0.44`、`legacy` 不变。
- CI `patch-check` 的 pinned 目标改为 v0.46.4 与新补丁。
- 仍为 CPU 单测通过，910B 未实测。

## 2026-11-29

- MOSS-Image 三个工作流昇腾适配（Spectrum 加速流、动漫转真实流、边界框控制生图流）：新增 `workflows/MOSS-Image_*_昇腾适配.json`。`ModelAttentionBackend` 改 `pytorch attention`（comfy kitchen INT8 注意力仅 N/A 卡）；模型路径反斜杠改 `/`；边界框流把 TE_MAN 的 `TE_image_pro_moss_layout/_box`（Windows `.pyd`，Linux 无法加载）换成原生 `CreateBoundingBoxes` + `MOSSImageLayoutPrompt`，画布预填原版式（已用 ComfyUI v0.46.0 代码验证输出的版式 JSON）。`install_nodes.sh` 新增 `spectrummoss`（Rkkss/ComfyUI-Spectrum-MOSS）、`essentials`（cubiq/ComfyUI_essentials），`moss`/`moss-full` 别名加入二者及 `layerstyle`。`model_lists/moss_image.txt` 新增标签 `paxsinica`（Moss-PaxSinica V3 INT8）与 `anime2real`（漫转真 LoRA）；ResolutionSelector 确认为 ComfyUI 内置节点。
- Qwen-Image 2.1 两个扩展工作流昇腾适配：`workflows/Qwen-Image-2.1_图像编辑+生图流_昇腾适配.json`、`Qwen-Image-2.1_自定义skill+姿态+放大_昇腾适配.json`。改动：删 `TESpeedQwenImage21` / `TE-Speed-VOSR2`（tl2012tl Windows `.pyd`），模型直连 `QwenImage21Cache`→`KSampler`；`TE_text_display`(TE_MAN) → 内置 `PreviewAny`；保留纯 Python 的 `comfyUI-llama-TE`（Skill 驱动本地 GGUF 反推）与 `DWPreprocessor`(controlnet_aux)；放大改用 SeedVR2；路径反斜杠改 `/`。`install_nodes.sh` 新增 `llamate`(comfyUI-llama-TE)、`cnaux`(comfyui_controlnet_aux) 与别名 `qwen21ext`，安装 llamate 时自动把 `prompts/qwen_image_2.1/*.md` 复制进节点 `skills/`，并提示跑 `install_llama_cpp.sh`。新增目录 `prompts/qwen_image_2.1/`（文生图 / 图像编辑 / 角色设定卡 Skill 三个 md）。未在 910B 实跑。
- MiniMax-H3 图像高清修复 / 12K 直出工作流昇腾适配（孤海 Goohaitools「Minimax H3 图像高清修复 分块」节点）：`workflows/Minimax H3 图像高清修复 12K直出_昇腾适配.json` + 同目录《使用说明.md》（依作者 B 站视频 BV1jw1gzQEnt 讲解整理）。唯一改动：文本编码器 `qwen3vl_32b_minimax_h3_nvfp4_awq`（NVIDIA FP4，昇腾无 FP4 Tensor Core）→ `qwen3vl_32b_minimax_h3_int8_convrot`；核心节点走 ComfyUI 原生采样，无 SageAttention/comfy-kitchen。新增 `model_lists/h3_image_upscale.txt`（默认 ~49GB：H3 Image int8 主模型 Comfy-Org/MiniMax-H3-Image + qwen3vl-32B int8 TE Comfy-Org/MiniMax-H3 + H3 Image VAE；可选 bf16/w4a8 主模型、公开替代放大 LoRA upscale_lora）。放大 LoRA `minimax-H3-image-高清放大_GH` 作者自带、无公开镜像，LoRA 选「无」可跑。节点用现有 `goohai` 别名。未在 910B 实跑。

## 2026-11-27

- 新增原生提示词优化路线（不用 GGUF / llama-cpp，跑在 NPU 上）：`install_nodes.sh` 新增 `qwenpe`（benjiyaya/ComfyUI-Qwen-Image-2.1-Prompt-Enhancer，QwenImage21_T2I/EditPromptRewrite），加入 `qwen21-full`；`model_lists/qwen_image_2.1_outfit.txt` 把孤海的 PE GGUF 换成官方 PE 文本编码器 int8_convrot（`pe` 标签，I2I 9.5GB；`pe_t2i` 可选）；新增 `workflows/qwen2.1_换装发型姿势捏人_npu_native_pe.json`：把工作流里的孤海提示词优化节点换成原生 CLIPLoader(type=qwen_image) + QwenImage21_EditPromptRewrite，接线不变。
- FeiHou「MiniMax-H3 Remix 人物替换长视频 v3」工作流昇腾适配：`install_nodes.sh` 新增 `feihou`（FX-FeiHou/ComfyUI-FeiHou-Easy-H3）/ `feihoutools`（ComfyUI-FeiHou-Toolbox）/ `kjnodes`（kijai/ComfyUI-KJNodes，GetNode/SetNode）与别名 `h3remix`（=三者）；新增 `workflows/MiniMax-H3-Remix_人物替换长视频_昇腾适配.json`：移除两处「MiniMax H3 Attentions」子图（SageAttention / BlockSparse(sol-attn) / comfy-kitchen INT8 注意力均 CUDA 专用，昇腾上不可用或回退无益），模型直通走原生注意力，对齐仓库现有昇腾 H3 工作流。注意 FeiHouEasyH3SampleEnhancer2nd 的 3D latent upscaler 依赖 comfy_kitchen，昇腾若报错请旁路该节点。 新增 `model_lists/h3_remix.txt`（`download_models.sh -l h3_remix.txt`，默认约 57.9GB：核心 H3 权重同 ascend.txt 来源 + Viggle Remake 替换 LoRA + face_yolov8m + insightface buffalo_l；`--with enhancer` 加第二段 3D 放大模型）。

## 2026-11-26

- `goohaipe` 远程提示词优化节点：默认改用流式请求，解决经 Cloudflare 等网关的接口报 `HTTP 524`（网关等不到响应头就断开）；429 / 5xx / 524 自动重试 2 次，524 给出中文说明。`QWEN_PE_STREAM=0` 可关闭流式。
- `ssh_tunnel.sh`：装 ssh / sshpass 时默认直接把 apt 源换成华为云镜像（原来先等默认源 `ports.ubuntu.com` 超时才换，国内下载只有一百多 KB/s）。`APT_MIRROR` 可换成其他镜像，`APT_MIRROR=default` 保留原源；原配置备份为 `*.bak-tunnel`。
- 新增工作流 `workflows/qwen2.1_换装发型姿势捏人_npu.json`：「Qwen 2.1 换装、发型、姿势、捏人」的昇腾版。删掉了 `Qwen Image 2.1 Sage Attention (T8)` 节点（SageAttention 只支持 CUDA，NPU 上没装会直接报错；NPU 本来就走原生注意力，删掉不影响画质），UNETLoader 直接连到 BlockCache。节点用 `install_nodes.sh qwen21-full` 安装。int8_convrot 模型在 NPU 上尚未实测。
- 同一工作流：`Qwen image 2.1 提示词优化` 节点默认设为绕过（Ctrl+B）。它依赖 llama-cpp-python，而官方只有 CUDA/Metal 的 wheel，Linux aarch64 上没有，未安装时报 `No module named 'llama_cpp'`。绕过后直接使用你写的提示词；「只给图、不写提示词」的反推模式不可用。
- 新增 `scripts/install_llama_cpp.sh`：在昇腾 910B（Linux aarch64，没有官方 wheel）上从源码编译 JamePeng/llama-cpp-python（CPU 版），供孤海「Qwen image 2.1 提示词优化」节点使用（要求 ≥ 0.3.48 且带 `Qwen35ChatHandler`）。缺 gcc/g++/git/binutils 时用 apt/dnf/yum 补装，cmake/ninja 不够新时用 pip 装；aarch64 按 `/proc/cpuinfo` 拼 `-march`（避免 `-mcpu=native` 多开指令导致 Illegal instruction），`LLAMA_NATIVE=1` 可改回本机优化。务必用 ComfyUI 的 Python 运行：`PYTHON=/tmp/code/venv/bin/python bash scripts/install_llama_cpp.sh`。
- 新增本地节点 `nodes/Goohai-QwenPE-OpenAI/`（`QwenImagePromptOptimizerOpenAI`，「Qwen image 2.1 提示词优化（OpenAI 兼容接口）」）：照孤海 QwenImagePromptOptimizer 复刻，系统提示词、语言锁、透明背景、图像编号、采样参数、JSON 重试与输出都直接调用孤海的 `qwen_image_runtime`，只把 llama.cpp 推理换成远程 `/chat/completions`，NPU 机器不用编译 llama-cpp-python。`install_nodes.sh` 新增 `goohaipe`，加入 `qwen21`、`qwen21-full`。
- 新增 `workflows/qwen2.1_换装发型姿势捏人_npu_openai.json`：换装工作流的提示词优化节点换成上面的远程版（接线不变，需填接口地址 / 模型 / Key 或设环境变量 `QWEN_PE_BASE_URL` / `QWEN_PE_MODEL` / `QWEN_PE_API_KEY`）。

## 2026-11-24

- `install_nodes.sh`：新增 `gguf`（city96/ComfyUI-GGUF，加载 GGUF 量化的 UNet / 文本编码器，依赖 gguf、sentencepiece、protobuf），加进 `qwen21-full`。
- `ssh_tunnel.sh`：修复安装 ssh / sshpass 时“卡住没反应”。原来 `apt-get update -qq` 吞掉输出，国内容器连默认 Ubuntu 源会一直挂着。现在每步加超时（`PKG_TIMEOUT`，默认 120 秒）并显示进度，超时自动把 apt 源换成华为云（`APT_MIRROR`）重试；sshpass 装不上或非 root 时改用 `SSH_ASKPASS`；密码改由环境变量传递，不再出现在进程命令行；加 `ConnectTimeout=15`；`stop` 不再按日志文件名 pkill（会误杀 `tail -f` 等进程）。
- `install_nodes.sh`：新增 `t8cache`（T8mars/Comfyui-Qwen-Image-2.1-BlockCache-T8：QwenImage21BlockCacheT8 / SpectrumT8 / SageAttentionT8，Sage 只在 CUDA 上走，NPU 上自动用原生注意力）和 `derfuu`（Derfuu_ComfyUI_ModdedNodes：DF_Text_Box），并加进 `qwen21-full`。
- 新增模型清单 `model_lists/qwen_image_2.1_outfit.txt`：「Qwen 2.1 换装、发型、姿势、捏人」工作流用的非 Turbo INT8 UNet + Qwen3-VL INT8 文本编码器 + VAE（约 17.3GB），默认带孤海 QwenImagePromptOptimizer 的 PE GGUF（`pe_gguf`，约 13.5GB，可 `--without pe_gguf`）。
- 新增 `nodes/Goohai-ImageLibrary-Comfyui/`（GoohaiImageLibrary，Goohai 加载图库）：`install_nodes.sh` 新增 `ghil`（本仓库本地节点，复制到 `custom_nodes`，保留已有 `favorites.json` / `random_categories.json`），并加进 `qwen21-full`；首次安装会建 `models/GHIL` 并提示素材目录。
- 新增 `scripts/check_models.sh`（`check_models.py`）：按模型清单（`-l`，标签规则同下载）或工作流（`-w`，界面 / API 格式、含子图）检查 `models` 缺什么，标出缺失 / 下载中（.part 进度）/ 空文件 / 目录错 / 旁路可选，并给出所在清单与补齐命令；GoohaiImageLibrary 会检查 `models/GHIL` 素材。只读，有问题退出码 1。

## 2026-11-24

- `install_nodes.sh`：新增 `npumon`（BenjaminHernandez9794/ComfyuUI_npu_monitor，可拖动悬浮栏显示 NPU 显存 / AI Core / 温度 / 功耗 / RAM，另有 `NPU Monitor (Stats)` 节点，依赖仅 psutil），加入 `qwen21`、`qwen21-full`、`moss`、`moss-full` 四个别名。

## 2026-11-23（ComfyUI v0.46.0）

- `setup.sh` 的 `latest` 档升级到 **ComfyUI v0.46.0**（`a277b5bf`），默认切到 fork 分支 `ascend-npu-v0.46.0`；离线补丁 `assets/patches/comfyui-a277b5bf.patch`。
- rebase 时只有 `comfy/sd.py` 冲突：保留 v0.46.0 新增的内嵌 tokenizer（`*_tokenizer_json` 元数据）与 `checkpoint_convert.convert_checkpoint`，同时保留昇腾补丁的 `CheckpointSource` 多卡重载；`load_clip_model_patcher_from_sources` 重载时也带上内嵌 tokenizer。
- 新增 `--profile v0.45.5`（上一版 latest）作为回退；`v0.44`、`legacy` 不变。
- CI `patch-check` 的 pinned 目标改为 v0.46.0 与新补丁。

## 2026-11-17（ComfyUI v0.45.5）

- `setup.sh` 的 `latest` 档升级到 **ComfyUI v0.45.5**（`03d670be`），默认切到 fork 分支 `ascend-npu-v0.45.5`；离线补丁 `assets/patches/comfyui-03d670be.patch`（与分支逐字节一致）。v0.45 起上游原生支持 MiniMax-H3-Image、Qwen 3.x 提速；上游把 DiT 块循环抽成 `_run_blocks`，昇腾补丁的序列并行切片随之移入，H3-Image 也可多卡序列并行。CPU 单测与旧分支结果一致，**910B 真机待测**。
- 新增 `--profile v0.44`（旧 latest：`61e524bd` + `ascend-npu-v0.44`），新版出问题时可一键回退：`bash setup.sh --profile v0.44`。
- CI `patch-check` 的 pinned 目标改为 v0.45.5 与新补丁。
- `setup.sh` 新增可选档 `--torch 2.9`（等同 `TORCH_VERSION=2.9`）：CANN 9.1.x 下装 torch 2.9.0 + torch_npu 2.9.0.post2 + torchvision 0.24.0，即昇腾开源官方 [ComfyUI 快速开始](https://ascend.github.io/docs/sources/comfyui/quick_start.html) 实测组合（配套表里 9.1 对应的是 post6/post8，这里按 ComfyUI 实测优先用 post2，`TORCH_NPU_VERSION` 可覆盖）。已装其他版本 torch 时会连同 torch_npu、torchvision 一起切换，装完校验版本；旧 torchaudio 由第 4 步原有逻辑处理（import 崩则卸载）。**默认仍是 torch 2.7.1，不加参数行为不变。**
- 注意：torch ≥ 2.8 只是 ComfyUI DynamicVRAM 的前提之一；ComfyUI 的 `dynamic_vram_supported()` 只对 NVIDIA / AMD 返回真，昇腾上不会自动启用（需 `--enable-dynamic-vram` 且 comfy-aimdo 支持 NPU，未验证）。

## 2026-11-12

- 新增模型清单 `model_lists/fisher_pose.txt`：Fisher Pose 工作流所需模型，文件名与工作流默认一致。默认正面摆姿（Qwen Image 2.1 INT8 + Qwen3-VL 8B bf16 + VAE + VNCCS LoRA，约 25.6GB）；`angle` 加换机位（AnyAngle + TripoSplat 一套，约 3.9GB）；`te_int8` 文本编码器换 INT8（需在 CLIPLoader 改选）。
- `install_nodes.sh`：新增 `fisherpose`（Work-Fisher/ComfyUI-Fisher-Pose，单/双人姿势编辑 + 换机位，无额外 Python 依赖），加入 `qwen21` / `qwen21-full`。
- 新增 `scripts/ssh_tunnel.sh`：SSH 反向隧道把容器里的 ComfyUI 映射到公网服务器（start/stop/restart/status，断线自动重连，自动装 ssh/sshpass）。配置可用环境变量覆盖，未填服务器/密码时拒绝启动。
- `install_nodes.sh`：新增节点 `t8`（T8mars/comfyui-minimax-h3-prompt-enhancer-T8，Qwen Image 2.1 / MiniMax-H3 提示词增强，支持 OpenAI 兼容 API）和 `encpng`（BenjaminHernandez9794/ComfyUI-EncryptedPNG，AES-GCM 加密保存 / 解密加载图片，依赖仅 cryptography），并加入 `qwen21` / `qwen21-full` 别名。
- `start_comfyui.sh`：每次启动前检查 `/usr/share/fonts/truetype`，不存在就补建并链接 Comfyroll 自带字体。安装时 `install_nodes.sh` 虽然建过，但很多容器重启后 `/tmp` 以外会被重置，目录又没了，`CR Select Font` 再次报 `FileNotFoundError`。

## 2026-11-11

- 修复上一条改动引入的 `setup.sh: line 73: PIP_MIRROR: unbound variable`（脚本开了 `set -u`，没设 `PIP_MIRROR` 时直接报错退出）。
- `setup.sh` / `install_nodes.sh` 开头打印当前用的 Python 包源，并注明来自默认还是环境变量 `PIP_MIRROR`（环境里预设的 `PIP_MIRROR` 会覆盖默认的华为云，之前不容易发现）。
- `start_comfyui.sh`：除 `-d` 外的参数原样透传给 ComfyUI（如 `--disable-mmap`），也可用 `COMFY_ARGS`。
- 新增 `scripts/npu_load_test.py`：把一个 safetensors 模型逐个张量拷到 NPU，带 NPU 自检、慢张量提示、出错时报出具体张量，`--ram` 对比 mmap 与先读进内存。用来排查加载模型时卡住 / `vector core timeout (507034)`。

- `install_nodes.sh`：修复 Comfyroll 的 `CR Select Font` 报 `FileNotFoundError: /usr/share/fonts/truetype`（该节点在 Linux 写死读这个目录，精简容器没有）。装了 Comfyroll 且目录不存在时自动创建，并链接 Comfyroll 自带的 ttf 字体；没权限则打印 sudo 命令。

- 修复启动时报 `comfyui-workflow-templates is not installed`：模板元包一直用 `--no-deps` 装（为了跳过约 1.1GB 的示例图片/视频包），但新版元包 import 时需要 `comfyui-workflow-templates-core` / `-json`，缺了就报这个错、模板浏览为空。现在 `setup.sh` / `setup_nvidia.sh` 按 requirements.txt 的版本装元包和文档包，并按元包声明的版本补装 core + json（约 8MB），媒体包仍然跳过。

- 依赖安装改用 **uv**（并行下载 + 并行安装，第 4 步「Installing collected packages」那种一个个装的长等待会短很多）：`setup.sh` 和 `scripts/install_nodes.sh` 的 pip 安装都走新的 `scripts/pip_fast.sh`。机器上没有 uv 时先从镜像装一个（约 20MB）；uv 失败自动回退 pip；系统 Python 只读（需要 `--user`）时直接用 pip。`USE_UV=0` 可完全改回 pip。没有 uv 时是否自动安装由 `--no-install-uv`（setup.sh / install_nodes.sh 参数）或 `UV_AUTO_INSTALL=0` 控制，关掉后直接用 pip；默认自动装。

- 默认 pip 镜像从清华 TUNA 换成华为云（`https://repo.huaweicloud.com/repository/pypi/simple`）：`setup.sh`、`scripts/install_nodes.sh`、`scripts/setup_nvidia.sh` 及几个小脚本统一改。`PIP_MIRROR=<地址>` 仍可覆盖（`setup_nvidia.sh` 现在也支持）。华为云上 torch 2.7.1、torch_npu 2.7.1.post2～post11（aarch64 / py3.11）都在。

- `setup.sh`：没有 torch / torch_npu 时不再直接报 `No module named 'torch'`，而是读取 CANN 版本（`ascend_toolkit_install.info` / `version.info`），按 Ascend/pytorch 官方配套表自动安装：默认 torch 2.7.1（910B 实测版本）+ 配套 torch_npu（CANN 9.0 → 2.7.1.post4，9.1.0 → post8，9.1.x → post10，9.2 → post11，8.5 → post2），再装 CANN 算子编译需要的 Python 依赖（attrs、decorator、psutil 等）。只有 torch 缺 torch_npu 时按现有 torch 版本配。x86 走 PyTorch CPU 源避免拖进 CUDA；系统 Python 只读时自动 `--user`。`TORCH_VERSION` / `TORCH_NPU_VERSION` 可覆盖。

- `setup.sh` 新增 `--comfy-home DIR`（等同环境变量 `COMFY_HOME`）指定 ComfyUI 安装目录，支持相对路径和 `~`。选定的目录写入仓库根的 `.comfy_home`（已 gitignore），`scripts/download_models.sh`、`install_nodes.sh`、`start_comfyui.sh` 默认读它，不用每次再设 `COMFY_HOME`；命令前临时写 `COMFY_HOME=...` 仍然优先。

- `scripts/dl_models.py` 支持 Civitai：清单来源写 `civitai:<modelVersionId>@<fileId>`，用 `CIVITAI_TOKEN` 鉴权（只在请求时拼到链接上，不打印），`CIVITAI_ENDPOINT` 可换镜像域名。Civitai 不允许 HEAD，改用 `GET Range: bytes=0-0` 探测大小，仍是分片并行 + 断点续传；没 token 时 dry-run 用公开 API 显示大小。顺带：`HF_TOKEN` 现在只发给 HF 源，不再随请求发到其它站点。
- `model_lists/moss_image.txt` 加入 7 个 Moss 特调模型（Civitai，均 INT8，按整合包文件名落到 `diffusion_models/Moss_image/`）：标签 `dirty`、`pornmaster`、`qizhen`（绮真）、`artius`（+`artius_te` 配套文本编码器/VAE）、`imagine`、`miaomiao`；`mix` 改为工作流原版 Moody-Moss-Mix V1 25STEPS CFG3（之前是 HF 上的 V4.1 近似替代）。各模型推荐采样器/CFG/步数写在清单注释里。

- 新增 `model_lists/moss_image.txt`：MOSS-Image 生图整合工作流的模型清单。默认约 15.4GB（工作流默认启用的一组：SFT INT8 主模型 + Qwen3.5-9B INT8 文本编码器 + flux2 小 VAE），可选标签 `vaefull`、`base`、`bf16`、`w4a8`、`turbo8`（8 步蒸馏 LoRA）、`mix`（Moody-Moss-Mix 风格混合）、`seedvr2`（SeedVR2 7B 超分）。11 个链接已 dry-run + HEAD 验证。源：Comfy-Org/MOSS-Image、lodestones/MOSS-Image-SFT-8-steps-dmd、catlover1937/moody-moss-mix、Comfy-Org/SeedVR2。
- `scripts/install_nodes.sh`：新增 `seedvr2` 节点与 `moss`（rgthree+easyuse）、`moss-full`（+seedvr2）别名。注：工作流默认启用的 `ResolutionSelector` 节点来源待确认需手动装；`TE-Speed-MOSS`（TESpeedMoss 加速节点）仅 Windows x64 + Py3.13、以 nodes.pyd 发布，昇腾/aarch64 无法加载，好在工作流里默认旁路，不影响出图。

## 2026-11-10

- **修复 910B 上 cv2 导入报错 `libGLdispatch.so.0: cannot allocate memory in static TLS block`**：torch_npu 等先加载占满静态 TLS，等 opencv 的 libGLdispatch 再 dlopen 就没槽了。症状是 `import cv2` 崩，连带弄挂所有 import cv2 的节点——ComfyUI_LayerStyle、ComfyUI-Easy-Use 整个 IMPORT FAILED，孤海包虽加载成功但 `GH_MaskCropV2`、`GH_CropRestore`、`TextEncodeQwenImage21GH` 等 import cv2 的节点被静默跳过（工作流里显示缺失节点）。`start_comfyui.sh` 现在把 `libGLdispatch.so.0`（和 `libgomp.so.1`）加入 `LD_PRELOAD`，在进程启动、静态 TLS 还够时就拿到槽位。

- 新增 `scripts/install_nodes.sh` 与 `setup.sh --nodes LIST`（或 `CUSTOM_NODES`）：安装额外自定义节点（goohai、rgthree、layerstyle、easyuse、comfyroll，别名 `qwen21` / `qwen21-full`，也可填 GitHub 地址）。走 `--gh-proxy`；已存在则 `git pull --ff-only`；依赖安装时锁住 torch/torch_npu/torchvision/numpy，跳过 torch 系列、opencv 与 dlib；opencv 统一为 contrib，import 失败时换 headless。
- 新增 `model_lists/qwen_image_2.1_turbo.txt`：Qwen-Image 2.1 Turbo 9 步整合工作流（编辑/扩图/移除/重绘/文生图）的模型清单，默认约 17.8GB，可选标签 `pe`、`bfs`、`pe_gguf`。
- dl_models.py：清单里的来源和目标支持 `%20` 等 URL 转义（文件名带空格时用），本地按解码后的名字保存。
- setup.sh：pip 约束文件不再锁 torchaudio（已装的不匹配版本会让 `torchaudio==<torch 版本>` 无解，910B 实测 torchaudio 2.11.0+cpu 配 torch 2.7.1 报 ResolutionImpossible）。
- **setup.sh：latest 档自动卸载“装着但 import 崩”的 torchaudio**。910B 实测 LayerStyle `IMPORT FAILED`，根因是 torchaudio 2.11 与 torch 2.7.1 ABI 不匹配（`undefined symbol: torch_library_impl`）：transformers 只按“包是否存在”决定要不要 `import torchaudio`，于是坏掉的 torchaudio 会静默弄挂所有 import transformers 的自定义节点。现在 setup.sh 以“能否真正 `import torchaudio`”为准，崩的直接 `pip uninstall -y torchaudio`（ComfyUI/H3 与工作流节点都不需要音频，卸载后 transformers 自动跳过音频分支）。
- `model_lists/qwen_image_2.1_turbo.txt`：注释掉提示词优化相关模型（`pe` 两个 Qwen3.5-9B PE 编码器、`pe_gguf` 三个 GGUF），默认与 `--with pe/pe_gguf` 都不再下载；必需三件套与 BFS 换头/换身 LoRA 保留，去掉行前 `#` 即可恢复。
- **修复 910B 上 VAE 加载报错 `'torch.device' object has no attribute 'dtype'`**：torch_npu 给 `nn.Module` 打了同名方法 `cast_weight(device)`，`Module.to()` 会调用它，与新版 ComfyUI `RMSNorm.cast_weight(input)` 冲突。ComfyUI-npu `ascend-npu-v0.44` 新提交 d7a39826 按参数类型分流；同时为 SQLite < 3.24（无 UPSERT）的 Python 加回退，修复 `Failed to persist prompt history ... near "ON": syntax error`。`assets/patches/comfyui-61e524bd.patch` 已按分支重新生成。
- **start_comfyui.sh 默认前台运行并实时显示日志**：输出同时 tee 到 `/mnt/workspace/runtime/comfyui-<端口>.log`（原来只写文件，终端无输出）；`-d` / `DAEMON=1` 后台运行；`PYTHONUNBUFFERED=1`；停旧进程时最多等 15 秒再强杀；`COMFY_RUNTIME_DIR` 可改日志目录；无 /dev/davinci* 时不再因 pipefail 静默退出。
- **`download_models.sh --lowvram` 改为约 61GB**：原来文档写约 57GB，但 Ref2VA 主模型（21GB）和无审查文本编码器（26GB）默认开启，实际约 108GB（旧版脚本同样如此）。现在 --lowvram 同时关掉 ref2va、heretic，需要时加 `--with ref2va,heretic`；`--with/--without` 按出现顺序生效。下载开始前列出每个文件大小、合计、本地已完成量；默认清单实为约 121GB，文档已更正。
- **setup.sh 已有目录只切分支并更新**：`COMFY_HOME` 已是 git 仓库时跳过克隆；本地分支无自有提交则对齐远端，否则备份为 `<分支>-backup-<时间>` 后对齐；已有完整历史的仓库不再用 `--depth 1`（避免变成浅克隆）；非 git 的非空目录报错退出。
- **setup.sh 支持 GitHub 代理**：`--gh-proxy URL` / `GH_PROXY`（前缀式，如 https://gp.1314510.xyz），代理不通自动直连；新增 `--profile`、`-h`；区分「仓库无此分支」与「网络不通」，后者直接报错并提示加代理。
- **setup.sh 依赖安装防卡死**：去掉 `pip -q` 显示下载进度；`--prefer-binary --timeout 60 --retries 3`；pip<20.3 先升级（新版 av>=17、comfy-angle 只有 manylinux_2_28 轮子，旧 pip 会转去源码编译）；用约束文件锁住预装的 torch / torch_npu / torchvision / torchaudio，防止被 requirements 升级；latest 档 torchaudio 不再回退到 download.pytorch.org；`PIP_MIRROR` 可覆盖。
- **setup.sh 自动切到 NPU 适配分支**：latest → `ascend-npu-v0.44`，legacy → `ascend-npu-v0.32`（新建，= bd34f338 + 原版补丁），`COMFY_BRANCH` 可覆盖；仓库没有该分支时退回 commit + 补丁（`COMFY_USE_PATCH=1` 可强制）。首次获取改为浅拉取分支，不再完整 clone；已有工作区改动会先 stash。补丁打不上时直接报错退出。
- **setup.sh 改从 fork 拉 ComfyUI**：默认 `https://github.com/BenjaminHernandez9794/ComfyUI-npu.git`，可用 `COMFY_REPO` 覆盖；已有的 ComfyUI 目录会把 origin 改指向该地址。
- **模型下载器通用化**：`scripts/dl_models.py` 改为按清单文件下载，默认清单 `model_lists/ascend.txt` / `nvidia.txt`。
  `download_models.sh -l <清单>` 可指定自己的列表（支持多个、`#@include`、`@revision`、任意 https 直链、目标改名），
  `--with` / `--without` 开关可选模型，另有 `--dry-run`、`--list-tags`、`--verify`（HF sha256）、`HF_TOKEN`。
  旧参数与环境变量（`--lowvram`、`INCLUDE_HERETIC_TE`、`W6A8`、`NVFP4_TE`、`MAX_CONN` 等）保持兼容，默认下载内容不变。
- **修复续传缺陷**：旧版先把目标文件预分配到完整大小，中断后重跑会因"大小一致"直接跳过，留下半成品。
  现在下载到 `.part` 并用 `.part.json` 记录已完成分段，全部完成才改名；发现旧版残留会自动重下。
  另外检查服务器是否真的返回 206，不支持 Range 的源自动退回单连接；CDN 签名链接过期会自动刷新。

## 2026-10-13

- **跨平台口径修正**：**H3 的 GGUF 文本编码器在两条路线上都不可用** —— 所有 H3 的 GGUF 编码器仓库
  都缺 mmproj 视觉塔，`ClipLoaderGGUF` 必崩（N 卡真机验证）。原先"GGUF 是 N 卡专属"的写法不准确：
  **GGUF 只适合 N 卡的"主模型"**，编码器一律 safetensors + 官方 `CLIPLoader`。
  README 注意事项、姊妹项目说明与英文摘要均已改口径。
- **新增 N 卡实测数据对照**（姊妹项目 2026-10-13 真机）：RTX 4090-48G（显存魔改）在
  **无 SLA** 条件下 0.4MP/5s **54 秒**、0.6MP/4 步 84 秒、0.98MP/6 步 **243 秒**，显存峰值 48.1~48.5GB
  —— 用来和本仓库 910B 档（480P 热机 20~25 秒/条、1.0MP 段约 11 分钟）横向对照。
- **姊妹项目新增文档**：《真机踩坑与前置要求》（磁盘容量账本、GGUF 编码器不可用、SLA 崩溃因果链、
  远程运维小坑），昇腾用户跑 N 卡路线时可直接参考。
- 仓库清理：移除误入库的 `scripts/__pycache__/*.pyc`。

## 2026-10-12

- **社区增强件章节**：新增 Spectrum（省 30~35% 时间）与 Latent Upscaler（潜空间放大）的
  **昇腾兼容性判断**（纯张量运算 / 3D 卷积，理论上 torch_npu 可跑，但**全网无人实测**）。
  这是本仓库的开放式 TODO —— 谁先测出来，谁就是全网第一份数据。
- **Issue 模板**：新增「提交实测数据」模板，把昇腾机型 / CANN 版本 / 耗时做成结构化表单
  （昇腾路线的公开实测数据极少，靠社区一起补）。
- **README 流量优化**：居中标题 + 徽章 + 目录 + 一句话卖点 + 英文摘要 + 姊妹项目互链 + Star CTA。
- **口径修正**：新增「关于无审查文本编码器的说明」——Heretic 作者本人公开否认"换 encoder 能解锁内容"，
  ClipProj 实测条件张量余弦差仅 0.0023。自由度来自**全程本地推理**，不是那个文件名。
- **修错误链接**：GitHub 仓库实际名为 `minimax-h3-ascend`（原先写的 `-uncensored` 会 404）。
- **gitattributes**：yml 也强制 LF。

## 2026-10-12（上午）

- **N 卡路线**：`setup_nvidia.sh` + `download_models_nvidia.sh` + `docs/NVIDIA显卡部署指南.md`
  + 硬件性价比对比表（免费昇腾 > 32G 低配 > 4090 > 5090 > 910C）。
- **下载提速**：`dl_models.py` 单文件并发 16 → 32，支持 `MAX_CONN` / `FILES_PARALLEL` 环境变量，
  多文件并行；实测聚合 **40MB/s**，90GB 约 35~40 分钟（官方单连接仅 ~2MB/s）。
- **32GB 单卡低配档**：`fl2va_4step_480P低显存.json` + `--lowvram` 启动选项
  + `download_models.sh --lowvram` + 显存账本（TE 26GB 卸载 + DiT 21GB + VAE 3.4GB + 激活 2~5GB ≈ 27~30GB）。

## 2026-10-11

- **README 全面升级**：主打去审核版 + 完整模型清单表（审查 / 硬件要求 / 测试状态）
  + 低配昇腾指南 + 换机复原 FAQ + 3 张演示图（从 60 秒成片抽帧）。
- **仓库改名**：`minimax-h3-ascend-uncensored`，双平台地址同步。
- **初始版本**：一键部署 + 全流程脚本 + 实测数据 ——
  包含 910B 双卡真机跑通的完整方案与 17 条踩坑修复。
