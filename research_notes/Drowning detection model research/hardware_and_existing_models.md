# Hardware feasibility (RTX 4050 Laptop, 6 GB) and the user's existing models

Labels used throughout: **[OFFICIAL]** = vendor/model-author published number; **[THIRD-PARTY]** = independent measurement found online; **[LOCAL]** = read from the user's own files on this PC; **[ESTIMATE]** = my extrapolation, not measured. No numbers were measured on the user's GPU in this session (torch/ultralytics are not installed on it, see Q5).

## Q1. Official speed/accuracy tables: YOLO11, YOLO26, YOLOv8, RT-DETR/RT-DETRv2, D-FINE, RF-DETR, YOLO11-pose, RTMPose

### Takeaway
YOLO26 is a released Ultralytics family (docs cite arXiv 2606.03748). It has an optional NMS-free one-to-one head, no DFL, and the MuSGD optimizer. At the same latency it is about 1-1.5 mAP above YOLO11 (YOLO26s 48.6 vs YOLO11s 47.0 mAP50-95, both 2.5 ms on T4 TensorRT10). The DETR family (RF-DETR, D-FINE, RT-DETRv2) is more accurate per tier on COCO but heavier (RF-DETR-S has 32.1 M params at 3.5 ms on T4 FP16). Every official GPU number is on a **T4 with TensorRT, batch 1**. None is on a laptop GPU.

### Cited Findings
**Ultralytics YOLO11 [OFFICIAL], COCO, 640 px. Columns: mAP50-95 / CPU ONNX ms / T4 TensorRT10 ms / params M / FLOPs B.** [Ultralytics YOLO11 docs](https://docs.ultralytics.com/models/yolo11/)
- YOLO11n: 39.5 / 56.1 / 1.5 / 2.6 / 6.5
- YOLO11s: 47.0 / 90.0 / 2.5 / 9.4 / 21.6
- YOLO11m: 51.5 / 183.2 / 4.7 / 20.1 / 68.1
- YOLO11l: 53.4 / 238.6 / 6.2 / 25.3 / 87.2. YOLO11x: 54.7 / 462.8 / 11.3 / 56.9 / 195.3
- Pose, 640 px. Columns: mAPpose50-95 / mAPpose50 / CPU ONNX ms / T4 TRT10 ms. YOLO11n-pose 50.0 / 81.0 / 52.4 / 1.7. YOLO11s-pose 58.9 / 86.3 / 90.5 / 2.6. YOLO11m-pose 64.9 / 89.4 / 187.3 / 4.9.
- The page does not state the TensorRT precision (FP16 vs FP32), the CPU model, or the batch size.

**Ultralytics YOLO26 [OFFICIAL], COCO, 640 px. Columns: mAP50-95 NMS / mAP50-95 e2e (NMS-free) / CPU ONNX ms / T4 TRT10 ms / params M / FLOPs B.** [Ultralytics YOLO26 docs](https://docs.ultralytics.com/models/yolo26/)
- YOLO26n: 40.9 / 40.1 / 38.9 / 1.7 / 2.4 / 5.5
- YOLO26s: 48.6 / 47.8 / 87.2 / 2.5 / 9.5 / 20.9
- YOLO26m: 53.1 / 52.5 / 220.0 / 4.7 / 20.4 / 68.4
- YOLO26l: 55.0 / 54.4 / 286.2 / 6.2 / 24.8 / 86.8. YOLO26x: 57.5 / 56.9 / 525.8 / 11.8 / 55.7 / 194.4
- Design: an optional one-to-one head gives NMS-free output (`nms=False`, up to 1000 detections). The **default one-to-many head still uses NMS**. DFL is removed. MuSGD is a hybrid of SGD and Muon. Speeds are measured with the NMS-free head. Precision is not stated. The docs claim YOLO26n is 43% faster than YOLO11n on CPU (Intel Xeon 2.0 GHz). The docs also mention YOLO27 as an unreleased preview. — [Ultralytics YOLO26 docs](https://docs.ultralytics.com/models/yolo26/)
- Pose, 640 px, e2e. YOLO26n-pose 57.2 / 83.3 mAPpose50-95/50, 40.3 ms CPU, 1.8 ms T4. YOLO26s-pose 63.0 / 86.6, 85.3 ms CPU, 2.7 ms T4. — [Ultralytics YOLO26 docs](https://docs.ultralytics.com/models/yolo26/)
- The Ultralytics TensorRT page has a precision breakdown for YOLO26, but measured on an RTX PRO 6000 Blackwell with TensorRT 11.4, batch 1 [OFFICIAL]. Columns: PyTorch / TRT FP32 / TRT FP16 / TRT INT8 ms. YOLO26n 2.85 / 0.67 / 0.48 / 0.53. YOLO26s 2.98 / 1.15 / 0.61 / 0.66. YOLO26m 3.29 / 2.22 / 1.03 / 1.08. YOLO26n-pose 3.39 / 0.76 / 0.51 / 0.59. FP16 stayed within 0.1 mAP of FP32 on every model. INT8 hurt accuracy badly on some models: YOLO26n-pose fell to 33.4 vs 56.7 pose mAP. — [Ultralytics TensorRT integration](https://docs.ultralytics.com/integrations/tensorrt/)

**RF-DETR [OFFICIAL]. Latency is on an NVIDIA T4, TensorRT, FP16, batch 1. Columns: resolution / COCO AP50:95 / RF100-VL AP50:95 / ms / params M.** [roboflow/rf-detr README](https://github.com/roboflow/rf-detr)
- N: 384 / 48.4 / 57.7 / 2.3 / 30.5. S: 512 / 53.0 / 60.2 / 3.5 / 32.1. M: 576 / 54.7 / 61.2 / 4.4 / 33.7. L: 704 / 56.5 / 62.2 / 6.8 / 33.9. These four are Apache 2.0.
- The Atto, Femto, Pico, XL and 2XL sizes need `rfdetr[plus]` and are under PML 1.0, not Apache. Requires Python >= 3.10.
- Roboflow re-measured competitors with the same protocol. Columns: AP / ms. YOLO11 N 37.4 / 2.5, S 44.4 / 3.2, M 48.6 / 5.1. YOLO26 N 40.3 / 1.7, S 47.7 / 2.6, M 52.5 / 4.4. D-FINE N 42.7 / 2.1, S 50.6 / 3.5, M 55.0 / 5.4. LW-DETR S 48.0 / 2.6. These YOLO11 numbers are slower and lower than Ultralytics' own (for example YOLO11s 3.2 ms here vs 2.5 ms in Ultralytics' table), likely because the two measurement protocols differ. — [roboflow/rf-detr README](https://github.com/roboflow/rf-detr)

**D-FINE [OFFICIAL]. T4, TensorRT 10.4.0, FP16, batch 1. Columns: COCO AP / params / ms / GFLOPs.** [Peterande/D-FINE](https://github.com/Peterande/D-FINE)
- N 42.8 / 4M / 2.12 / 7. S 48.5 / 10M / 3.49 / 25. M 52.3 / 19M / 5.62 / 57. L 54.0 / 31M / 8.07 / 91.
- Objects365-pretrained, then fine-tuned on COCO: S 50.7 AP, M 55.1 AP. The README warns that Obj365-derived checkpoints may carry the Objects365 dataset terms. Install: Python 3.11.9 conda env plus `requirements.txt`. — [Peterande/D-FINE](https://github.com/Peterande/D-FINE)

**RT-DETR / RT-DETRv2 [OFFICIAL]. 640 px, T4, TensorRT FP16, reported as FPS.** [lyuwenyu/RT-DETR](https://github.com/lyuwenyu/RT-DETR)
- RT-DETR-R18: 46.5 AP, 20 M params, 60 GFLOPs, 217 FPS (about 4.6 ms, my conversion). RT-DETR-R34: 48.9 AP, 161 FPS.
- RT-DETRv2-S: 48.1 AP, 20 M params, 217 FPS. RT-DETRv2-M: 51.9 AP, 145 FPS.
- So the smallest RT-DETR is about 2x slower than YOLO11s/YOLO26s on T4 for similar AP.

**RTMPose [OFFICIAL] (MMPose). Top-down, 256x192 input, TensorRT FP16 on a GTX 1660 Ti, pose model only.** [MMPose RTMPose project](https://github.com/open-mmlab/mmpose/tree/main/projects/rtmpose)
- Columns: COCO AP / GPU ms / CPU ms (i7-11700, ORT). RTMPose-t 68.5 / 1.06 / 3.20. RTMPose-s 72.2 / 1.39 / 4.48. RTMPose-m 75.8 / 2.29 / 11.06. RTMPose-l 76.5 / 3.46 / 18.85.
- Pipeline with RTMDet-nano, detector run every 5th frame, TRT-FP16: t 2.47 ms, s 2.73 ms, m 4.31 ms. The "430+ FPS" headline is RTMPose-m alone, not the full pipeline.
- Top-down cost grows with the number of people, because each person crop goes through the pose net. YOLO-pose costs about the same however many people there are [ESTIMATE, from the architecture].

**YOLOv8n/s:** I did not fetch the official YOLOv8 table this session (see Gaps). One third-party Kaggle T4 run of YOLOv8s measured 14.48 → 4.25 ms per frame going to FP16 (69 → 235 FPS) [THIRD-PARTY, search snippet only, unverified] — [search result: riyap05/yolov8-gpu-inference-optimization](https://github.com/riyap05/yolov8-gpu-inference-optimization)

### Inferences
- [ESTIMATE] YOLO11s and YOLO26s cost the same on GPU (2.5 ms on T4). YOLO26s has +1.6 mAP on COCO and an optional NMS-free head, which matters more for a simple deployment (no NMS post-processing in Python/Dart) than for raw speed.
- [ESTIMATE] RF-DETR-S/N has roughly 3x the parameters of YOLO-s (about 30 M vs 9.4 M). It would not fit the existing Flutter/TFLite phone path well. It is a desktop-only option.

### Gaps
- Official YOLOv8 speed table not retrieved. From memory, Ultralytics publishes YOLOv8 GPU speeds on an A100 rather than a T4, so they are not directly comparable. Unverified this session.
- None of the Ultralytics pages state the TRT precision behind their "T4 TensorRT10" column. RF-DETR and D-FINE explicitly state FP16.
- RTMO (one-stage RTMPose) numbers were not retrieved (the page was truncated).

## Q2. Published benchmarks on an RTX 4050 Laptop (or comparable laptop GPUs)

### Takeaway
I found **no published YOLO/DETR inference benchmark on an RTX 4050 Laptop GPU**. The closest third-party data is from an RTX 4060 Laptop, where TensorRT FP16 numbers are close to the official T4 numbers. The user's own laptop has an RTX 4050 Laptop GPU with 6141 MiB (confirmed locally).

### Cited Findings
- [LOCAL] `nvidia-smi` on this PC: "NVIDIA GeForce RTX 4050 Laptop GPU, 6141 MiB, driver 621.24". The power limit reports N/A.
- RTX 4050 Laptop spec: Ada Lovelace AD107, 2560 shaders, 6 GB GDDR6 on a 96-bit bus. Notebookcheck notes performance is "strongly dependent on the TDP" and places it between the RTX 3050 Ti and RTX 3060 Laptop GPUs. — [Notebookcheck RTX 4050 Laptop](https://www.notebookcheck.com/NVIDIA-GeForce-RTX-4050-Laptop-GPU-Grafikkarte-Benchmarks-und-Spezifikationen.675694.0.html); [LaptopMedia RTX 4050 Laptop](https://laptopmedia.com/video-card/nvidia-geforce-rtx-4050-laptop/)
- [THIRD-PARTY] RTX 4060 Laptop (8 GB), RF-DETR-Small at 512x512, batch 1, inference only. Columns: p50 ms / FPS. ORT-TensorRT FP16 3.33 / 298. ORT-TensorRT FP32 9.68 / 103. ORT-CUDA FP16 8.87 / 112. ORT-CUDA FP32 12.27 / 81. GPU board power was about 48-50 W. On a Ryzen 7 8845HS CPU (ORT FP32), the same model ran at 123.6 ms (8 FPS). — [owaisasghar/edge-detector-benchmark](https://github.com/owaisasghar/edge-detector-benchmark)
  - This 4060-Laptop TRT FP16 result (3.33 ms) is about the same as Roboflow's official T4 FP16 figure for RF-DETR-S (3.5 ms).
- [THIRD-PARTY] RTX 4060 Laptop, an unnamed YOLOv8 variant at 640, batch 1, GPU inference only (pre/post-processing adds about 1 ms). Columns: ms / FPS / mAP50. PyTorch FP32 2.65 / 377 / 0.605. TRT FP32 1.57 / 639. TRT FP16 0.75 / 1328 / 0.611. TRT INT8 0.55 / 1814 / 0.604. The model is 6.2 MB, so probably YOLOv8n, but that is not stated. — [Kunal-Somani/tensorrt-realtime-detection PR #1](https://github.com/Kunal-Somani/tensorrt-realtime-detection/pull/1)
- [THIRD-PARTY] An Ultralytics HUB issue log shows YOLOv8.1.1 training on an "NVIDIA GeForce RTX 4050 Laptop GPU, 5905MiB" being killed. That is a training stability issue, not a speed benchmark. — [ultralytics/hub #536](https://github.com/ultralytics/hub/issues/536)
- [THIRD-PARTY] A FoundationPose user on an RTX 4050 laptop got about 7 FPS. A commenter suspected the GPU was not at full power and asked whether the laptop was plugged in. This shows laptop power state can dominate the results. — [NVlabs/FoundationPose #402](https://github.com/NVlabs/FoundationPose/issues/402)
- [THIRD-PARTY] Ultralytics forum: `model.track()` adds per-frame time that does not appear in `result.speed`. One user saw 10-15 ms extra, partly I/O, logging and display. — [Ultralytics community thread](https://community.ultralytics.com/t/performance-issues-with-yolo-model-reading-results/752)

### Inferences
- [ESTIMATE] The RTX 4050 Laptop has fewer shaders than the 4060 Laptop (2560 vs 3072, unsourced recall) and a narrower bus (96-bit vs 128-bit). Expect it to be roughly 1.2-1.5x slower than a 4060 Laptop, which would put it around 1.0-1.5x the official T4 TensorRT latencies.
- [ESTIMATE] Rough YOLO latencies on the 4050 Laptop at 640, batch 1, plugged in, TRT FP16:
  - YOLO11s/YOLO26s ≈ 2.5-4 ms. YOLO11n/YOLO26n ≈ 1.5-2.5 ms. YOLO11m/YOLO26m ≈ 5-7 ms.
  - PyTorch FP16 through `model.predict()` ≈ 2-4x slower than TRT, plus Python pre/post-processing of about 1-5 ms.
- [ESTIMATE] On battery, or in a low-TGP laptop (35-45 W class), these could be 1.5-2x worse. Benchmark plugged in, with the NVIDIA GPU forced for python.exe.

### Gaps
- No direct RTX 4050 Laptop YOLO11/YOLO26/RF-DETR/D-FINE measurement exists in the sources I found. The user should run `yolo benchmark model=yolo26s.pt imgsz=640 half=True device=0` (Ultralytics benchmark mode) locally to replace the estimates.
- No published per-frame CPU cost for ByteTrack was found (search returned none). Ultralytics describes ByteTrack as its lightest tracker.

## Q3. Can a 6 GB laptop GPU run detector + pose + tracker + temporal model at ≥25 FPS at 640 px? Which image size for small distant swimmers?

### Takeaway
Yes, comfortably at 640 px for s-size models, if they use TensorRT FP16 or at least PyTorch FP16. The GPU part (detector plus pose) should come to about 5-10 ms per frame, so the real limits are Python decode/pre/post-processing and the laptop's power state. Larger input (960-1280 px) or tiling multiplies detector cost roughly by pixel count or tile count, but should still fit 25 FPS with an s-model under TensorRT. Treat all of this as estimate until measured.

### Cited Findings
- [OFFICIAL] T4 TRT10 latencies at 640: YOLO11s 2.5 ms, YOLO11s-pose 2.6 ms, YOLO26s 2.5 ms, YOLO26s-pose 2.7 ms. — [YOLO11 docs](https://docs.ultralytics.com/models/yolo11/); [YOLO26 docs](https://docs.ultralytics.com/models/yolo26/)
- [OFFICIAL] RTMPose-s is 1.39 ms per person crop on a GTX 1660 Ti TRT-FP16, and the RTMDet-nano + RTMPose-s pipeline is 2.73 ms. — [MMPose RTMPose](https://github.com/open-mmlab/mmpose/tree/main/projects/rtmpose)
- [OFFICIAL] TensorRT engines are tuned to the GPU they are built on and "not a portable model format": build them on the 4050 itself. On Windows, "install TensorRT yourself before you export". — [Ultralytics TensorRT integration](https://docs.ultralytics.com/integrations/tensorrt/)
- [OFFICIAL] Export quantization now uses `quantize=16` (FP16) or `quantize=8` (INT8). These replace the deprecated `half`/`int8` flags. INT8 needs at least 300-500 calibration images and lost much accuracy on YOLO26n-pose. — [Ultralytics TensorRT integration](https://docs.ultralytics.com/integrations/tensorrt/)
- [OFFICIAL] SAHI slices the image and runs the detector on each slice, then merges the results with NMS/NMM. It helps when "objects become too small to detect after the full image is downscaled". The example uses 256x256 slices with 0.2 overlap. Ultralytics marks the SAHI guide as deprecated in favor of its built-in `tile` argument for train/val/predict. No speed numbers are given. — [Ultralytics SAHI guide](https://docs.ultralytics.com/guides/sahi-tiled-inference/)
- [LOCAL] The installed Ultralytics checkpoints already expose `tile: false` and `tile_overlap: 0.2` in their train args, so the tiling option exists in Ultralytics 8.4.x (see Q6).
- [THIRD-PARTY] Tracker overhead does not appear in Ultralytics `result.speed`. — [Ultralytics community thread](https://community.ultralytics.com/t/performance-issues-with-yolo-model-reading-results/752)

### Inferences
- [ESTIMATE] Per-frame budget at 640 on the RTX 4050 Laptop, TRT FP16, batch 1. The target is 40 ms (25 FPS).
  - Detector YOLO26s/YOLO11s: about 3-4 ms.
  - Pose YOLO11s-pose/YOLO26s-pose: about 3-4 ms, or about 1.5-2 ms × N people for RTMPose-s.
  - Letterbox and NMS in Python: about 1-3 ms per model. This is less for YOLO26 with the NMS-free head.
  - ByteTrack on CPU: about 1 ms or less for tens of objects. This is an assumption, because no published figure was found.
  - Small temporal model (GRU/1D-CNN/TCN over a 2-4 s keypoint or box window): under 1 ms, batched over tracks.
  - Video decode of 1080p in OpenCV: about 3-8 ms on CPU.
  - Total: roughly 10-25 ms, i.e. about 40-100 FPS. Under PyTorch FP16 without TensorRT, expect roughly 20-40 ms, which is borderline-OK for 25 FPS.
- [ESTIMATE] VRAM at inference: each s-size engine needs well under 1 GB including activations at 640. The CUDA context and PyTorch caching allocator add a few hundred MB. Detector + pose + temporal model should fit in under 2-3 GB of the 6 GB, leaving room for 960/1280 inputs.
- [ESTIMATE] Image size for distant swimmers:
  - Compute scales roughly with pixel count. 960 px is about 2.25x and 1280 px about 4x the 640 cost, so YOLO26s at 1280 would be roughly 10-16 ms TRT FP16 on the 4050. That is still within budget, but it leaves less room for pose.
  - Tiling (for example a 2x2 grid of 640 tiles from a 1280 frame) costs about 4 detector passes plus merge overhead. Batching the tiles (batch=4 engine) reduces the Python overhead.
  - Practical recommendation: train and infer at 960 if swimmers are under about 20-30 px tall at 640. Use the pool-zone crop (which the Flutter app already does: ROI = zone bounding box +10%) before resizing, because it increases effective resolution for free. Reserve tiling for wide beach or drone views.
- [ESTIMATE] Pose on small distant swimmers will be unreliable whatever the model size (keypoints under the water surface). The existing CLAUDE.md design (pose is visual only and never affects alerts) is consistent with this.

### Gaps
- No measured end-to-end multi-model pipeline FPS on any 6 GB laptop GPU was found.
- No published accuracy comparison of 640 vs 960/1280 for swimmer or drowning datasets was retrieved in this sub-task.

## Q4. Training VRAM on 6 GB (fine-tuning at 640 px)

### Takeaway
No source states the exact batch size for YOLO11s/YOLO26s at 640 on 6 GB. Ultralytics' supported answer is `batch=-1` (AutoBatch), with lower batch or imgsz as fallbacks. The user's existing models were trained in Colab (`device: 0`, `cache: ram`), not on the laptop: ddt_v2 at batch 16 @640 and z5cc at batch 32 @448.

### Cited Findings
- [OFFICIAL] `batch=-1` auto-selects the largest batch that fits GPU memory. Lowering batch or imgsz is the documented OOM remedy, and AMP is on by default. — [Ultralytics train mode docs](https://docs.ultralytics.com/modes/train), as summarised from the search results
- [THIRD-PARTY] A secondary guide suggests batch=8 or 4 for very limited memory, and imgsz 416 or 320 to cut activation memory (which scales with imgsz² × batch). It also suggests `cache=disk` instead of RAM caching. The source is lower quality. — [Markaicode YOLOv11 OOM guide](https://markaicode.com/errors/yolov11-common-errors-and-fixes/)
- [THIRD-PARTY] The RTX 4050 Laptop exposes about 5905 MiB to PyTorch in a YOLOv8 training log. — [ultralytics/hub #536](https://github.com/ultralytics/hub/issues/536)
- [LOCAL] Earlier training runs, read from the checkpoint `train_args`, Colab GPU type not recorded:
  - ddt_v2: YOLO11s, imgsz 640, batch 16, AMP, AdamW lr0 0.001429, 80 epochs, about 1412 s total (about 17.6 s per epoch).
  - z5cc: YOLO11s, imgsz 448, batch 32, MuSGD lr0 0.01, 25 epochs, about 6226 s total (about 249 s per epoch).

### Inferences
- [ESTIMATE] On the 6 GB RTX 4050 Laptop with AMP:
  - YOLO11s/YOLO26s at 640: batch about 8-16 is likely feasible. AutoBatch will probably pick around 8-12.
  - YOLO11m/YOLO26m at 640: batch about 4-8.
  - At 960 px: batch about 4-6 (s) or 2-4 (m).
  - With an nbs=64 gradient-accumulation default, small batches still give a comparable effective batch, but BatchNorm statistics get noisier.
- [ESTIMATE] DETR-family training (RF-DETR-S/M, D-FINE-S/M) on 6 GB will need small batches (about 2-4) plus gradient accumulation, or Colab or another cloud GPU.
- [ESTIMATE] Laptop training is feasible for iteration, but Colab or a cloud GPU stays preferable for 80+ epoch runs, because of thermal throttling and the per-epoch time.

### Gaps
- No measured peak-VRAM table per model/imgsz/batch on a 6 GB card was found.

## Q5. Installation requirements (Python, PyTorch CUDA, ultralytics, TensorRT export)

### Takeaway
Ultralytics needs Python >= 3.8 and PyTorch >= 1.8. Install a CUDA build of PyTorch first (pytorch.org selector), then `pip install -U ultralytics`. On Windows, TensorRT must be installed manually before `format=engine` export. Engines must be built on the 4050 itself. The laptop currently has Python 3.11.9 but **no torch and no ultralytics installed**.

### Cited Findings
- [OFFICIAL] Python >= 3.8 and PyTorch >= 1.8. Install PyTorch per pytorch.org first, then `pip install -U ultralytics`. The conda example uses Python 3.11. PyTorch no longer publishes to the `pytorch` conda channel; use conda-forge `pytorch-gpu`. — [Ultralytics Quickstart](https://docs.ultralytics.com/quickstart/)
- [OFFICIAL] TensorRT export:
  - TensorRT >= 7.0.0 is required, and 10.2.0 is not supported. Linux auto-installs a matching TensorRT, but Windows users must install it themselves.
  - Arguments: `format='engine'`, `quantize=16|8`, `dynamic`, `batch`, `workspace`, `nms`. With `nms=False`, YOLO26 uses the NMS-free head.
  - An engine is tied to one GPU model plus one TensorRT version. To share one file across machines, export ONNX and build the engine on each device.
  - Source: [Ultralytics TensorRT integration](https://docs.ultralytics.com/integrations/tensorrt/)
- [OFFICIAL] RF-DETR requires Python >= 3.10 (`pip install rfdetr`). D-FINE uses a Python 3.11.9 conda env. — [rf-detr](https://github.com/roboflow/rf-detr); [D-FINE](https://github.com/Peterande/D-FINE)
- [OFFICIAL] `pip install -U ultralytics sahi` for SAHI. — [Ultralytics SAHI guide](https://docs.ultralytics.com/guides/sahi-tiled-inference/)
- [LOCAL] On this PC: `python --version` gives 3.11.9 (MSC, 64-bit). `import torch` gives ModuleNotFoundError. `pip show ultralytics` reports not found. The NVIDIA driver is 621.24.
- [LOCAL] The user's models were built with Ultralytics 8.4.218 (training) and exported with 8.4.223/8.4.224 (TFLite metadata), so the 8.4.x line is current for this project.

### Inferences
- [ESTIMATE] A workable Windows setup:
  1. Python 3.11 venv.
  2. Current PyTorch CUDA 12.x wheel from pytorch.org (the 621.x driver should support recent CUDA 12/13 runtimes; verify with `torch.cuda.is_available()`).
  3. `pip install -U ultralytics`.
  4. For TensorRT, `pip install tensorrt` matching the CUDA major version (NVIDIA ships Windows wheels), then `yolo export model=best.pt format=engine quantize=16 imgsz=640`.
  - Alternative: ONNX Runtime GPU with the TensorRT EP, as in the 4060-Laptop benchmark. WSL2 is an option if the native Windows TensorRT install is troublesome.

### Gaps
- I did not verify the exact current PyTorch/CUDA wheel versions or the Windows `tensorrt` pip wheel availability on pytorch.org/NVIDIA pages in this session.

## Q6. LOCAL: facts about the user's existing models (ddt_v2, z5cc_s448)

### Takeaway
No `results.csv`, `args.yaml`, confusion matrices, PR curves or val logs exist anywhere on this PC. Those were saved to Google Drive (`/content/drive/MyDrive/Z5cc_work/runs...`). However, the PyTorch checkpoints inside `C:\Users\ahm7d\Downloads\flatter.zip` embed the full train args and per-epoch metrics.
- **z5cc_s448:** P 0.990, R 0.983, mAP50 0.994, mAP50-95 0.832 (epoch 25/25).
- **ddt_v2:** P 0.923, **R 0.580**, mAP50 0.629, mAP50-95 0.329 (epoch 80/80). ddt_v2 recall is weak.

These are **all-class aggregates only**. Per-class drowning recall is **not available locally**.

### Cited Findings (all [LOCAL]; read-only, nothing modified)
**Search scope:** C:/Users/ahm7d (depth 6, excluding AppData). This includes ai_beach_guardian, Downloads, Desktop/Documents-level folders, `source/repos`, `develop`, `Task1` and the "New folder" dirs.
- Not found anywhere: results.csv, args.yaml, confusion_matrix*.png, *PR_curve*.png, registry.yaml, val logs, or a README for the trained models.
- The Flutter repo `research_notes/` and `reports/` folders were empty before this note.

**Checkpoints:** `C:\Users\ahm7d\Downloads\flatter.zip` (53.8 MB) contains:
- `flatter/ddt_v2_final.pt`: 19,183,578 B
- `flatter/z5cc_s448_final.pt`: 19,149,786 B
- `flatter/yolo11s-pose.pt`: 20,373,161 B
- `flatter/SHA256.txt`:
  - ddt_v2_final.pt a6683aa3…5187
  - z5cc_s448_final.pt 8136a671…5f97
  - yolo11s-pose.pt 1060bda4…ba29
- I read the metadata in memory with a non-executing stub unpickler. Nothing was extracted.
- `C:\Users\ahm7d\Downloads\flatter (1).zip` (4.2 MB) is a truncated or partial copy.

**ddt_v2 (overhead / drone detector), from `ddt_v2_final.pt`:**
- Ultralytics version: 8.4.218. Date: 2026-11-25T13:28:10Z. Base model: `yolo11s.pt` (pretrained).
- Data: `/content/ddt_v2/data_trainval.yaml`. Classes: {0 swimming, 1 drowning, 2 out_of_water}, nc=3.
- Training settings:
  - epochs 80, patience 0, batch 16, imgsz 640, cache ram, device 0
  - optimizer AdamW, lr0 0.001429, lrf 0.01, cos_lr, close_mosaic 10, AMP, seed 42
  - augmentation: degrees 10, flipud 0.5, fliplr 0.5, mosaic 1.0, mixup 0.1, randaugment, erasing 0.4
  - `tracker: tracktrack.yaml`, `cls_remap: true`
- save_dir: `/content/drive/MyDrive/Z5cc_work/runs_ddt/ddt_v2_final`.
- Final `train_metrics`, all classes, validated on split `val`: precision 0.92297, recall 0.58025, mAP50 0.62873, mAP50-95 0.32949. Val box/cls/dfl loss 1.606 / 0.779 / 1.657. Fitness 0.32949 (= mAP50-95).
- Per-epoch trajectory (P / R / mAP50 / mAP50-95):
  - ep5 0.842 / 0.158 / 0.181 / 0.055
  - ep20 0.405 / 0.435 / 0.427 / 0.172
  - ep40 0.805 / 0.505 / 0.490 / 0.222
  - ep60 0.850 / 0.521 / 0.572 / 0.257
  - ep70 0.898 / 0.595 / 0.623 / 0.315
  - ep75 0.932 / 0.575 / 0.624 / **0.332** (highest mAP50-95)
  - ep80 0.923 / 0.580 / 0.629 / 0.329
- Training time: 1411.99 s for 80 epochs.
- The saved checkpoint matches epoch 80, not the epoch-75 peak, so `ddt_v2_final.pt` is apparently **last.pt, not best.pt**. The difference is small.

**z5cc_s448 (side-view detector), from `z5cc_s448_final.pt`:**
- Ultralytics version: 8.4.218. Date: 2026-11-25T02:50:06Z. Base model: `yolo11s.pt`.
- Data: `/content/z5cc_v2/data_trainval.yaml`. Classes: {0 swimming, 1 drowning}.
- Training settings:
  - epochs 25, batch 32, imgsz 448, cache ram
  - optimizer **MuSGD**, lr0 0.01, cos_lr, close_mosaic 10
  - augmentation: degrees 0, flipud 0, fliplr 0.5, mosaic 1.0, mixup 0.1
- save_dir: `/content/drive/MyDrive/Z5cc_work/runs/z5cc_v2_final`.
- Final metrics, all classes, split `val`: **precision 0.98988, recall 0.98277, mAP50 0.99439, mAP50-95 0.83188**. Val losses 0.666 / 0.297 / 0.923.
- Trajectory (P / R / mAP50 / mAP50-95): ep5 0.899 / 0.829 / 0.906 / 0.575; ep10 0.948 / 0.932 / 0.974 / 0.686; ep15 0.974 / 0.964 / 0.990 / 0.753; ep20 0.988 / 0.980 / 0.994 / 0.810; ep25 as above.
- Training time: 6226 s.
- **Caveat:** both runs use a file named `data_trainval.yaml` while validating on split `val`. If "trainval" means validation images were merged into training (a common "final model" recipe), these val metrics are optimistic or contaminated. The yaml itself is not on this PC, so this cannot be confirmed. Downloads also has `data (2).yaml`, which defines a z5cc subset (`path: /content/Z5cc_smart_subset`, nc 2, swimming/drowning, train/val/test splits). That is likely the pre-merge split file.

**Dataset provenance hints:**
- `C:\Users\ahm7d\Downloads\data.yaml`, `data (1).yaml` and `data.fixed.yaml` are Roboflow "drowningdetectiontracking" v1 (CC BY 4.0) with nc 7: ['3','4','5','6','Out of Water','drowning','swimming']. The likely source of "ddt" (DrowningDetectionTracking) was remapped to 3 classes (`cls_remap: true`). This is an inference from the names.
- Dataset zips in Downloads:
  - "Swimming and Drowning Detection.v1i.yolov8.zip": 10,141 train / 1,479 valid / 748 test images
  - "Drowning Detection And Prevention In Swimming Pools.v1i.yolo26.zip"
  - "Person Detection in Water.v2i.yolo26.zip"
  - "drowning detection.v3i.yolo26.zip"
  - "aerial pool.v4-release-filtered.yolov8.zip"
  - `datasets.zip`: 5,616 images
  - `yolo_labels.zip`: labels-only, about 104k files, including "barbados_scuba" sequences

**TFLite assets:** `C:\Users\ahm7d\ai_beach_guardian\assets\models\`. Sizes are exact bytes. The embedded Ultralytics metadata.json was read in place.

| File | Size | Base / export | Notes |
|---|---|---|---|
| `ddt_v2_s640.tflite` | 37,954,148 B (≈37.95 MB) | YOLO11s, exported 2026-11-30 with Ultralytics 8.4.223 | imgsz 640, classes swimming/drowning/out_of_water, end2end false |
| `z5cc_s448_final.tflite` | 37,901,184 B (≈37.90 MB) | YOLO11s, exported 8.4.223 | imgsz 448, swimming/drowning, end2end false |
| `yolo11n_person_s320.tflite` | 10,688,100 B (≈10.69 MB) | COCO YOLO11n, exported 8.4.224 | |
| `yolo11s_pose_s320.tflite` | 39,874,715 B (≈39.87 MB) | COCO-pose YOLO11s, exported 8.4.223 | kpt_shape [17,3] |

- The roughly 38 MB size for about 9.4 M params is consistent with FP32 weights, i.e. no FP16 or INT8 quantization (`quantize: null` in the export args).
- Identical copies are in Downloads. Downloads also contains an unused `yolo11s.tflite` (38,029,800 B).

**Other notes found:** `C:\Users\ahm7d\Downloads\gemini-code-1796131220550.txt` is a prompt or spec for the app's thresholds and hybrid person net. It contains no metrics.

### Inferences
- [ESTIMATE] ddt_v2 has high precision but recall around 0.58. At its operating point it misses about 40% of annotated instances across classes, which is the critical failure mode for drowning detection. The per-class split could be much worse for the rare `drowning` class, but this cannot be checked without re-running `yolo val`. The user could run `yolo val model=ddt_v2_final.pt data=<held-out yaml>`, which prints a per-class P/R/mAP table and writes a confusion matrix.
- [ESTIMATE] z5cc's near-perfect metrics (mAP50 0.994) combined with the "trainval" naming suggest evaluation leakage or a very homogeneous dataset. Generalization to new pools or cameras is unproven.
- [LOCAL observation] Both checkpoints record `tracker: tracktrack.yaml` as the default. That is consistent with a third-party claim that recent Ultralytics 8.4.x switched the `model.track()` default from BoT-SORT to TrackTrack (claim reported in [search summary on Ultralytics track docs](https://docs.ultralytics.com/modes/track); not verified in official release notes).

### Gaps
- No results.csv, args.yaml, confusion matrices, PR curves or val logs were found locally. They are expected in the Google Drive run folders `MyDrive/Z5cc_work/runs/z5cc_v2_final` and `MyDrive/Z5cc_work/runs_ddt/ddt_v2_final`.
- **Per-class drowning recall: not available** for either model in any local file.
- Test-split (held-out) metrics: not available. The `data_trainval.yaml` contents are unknown.
- The Arabic project report PDF in Downloads (`تقرير مشروع التخرج الشامل - AI Beach Guardian.pdf`, dated 2026-11-05) could not be text-scanned (no PDF library installed). It predates these 2026-11-25 checkpoints in any case.
