# Single-frame object-detector drowning detection papers (2023-2026)

Scope: image-based / per-frame drowning detection with YOLO-family, DETR-family and two-stage detectors.
All metrics below are **paper-reported** (not reproduced). Metrics come from different, mostly private,
datasets and **are not comparable across papers**. "Verified" = read from the full text (MDPI/PMC/PDF);
"abstract/snippet only" = taken from an abstract or search snippet because the full text was paywalled
(Springer, IEEE, ACM pages refused automated fetch). N/A = not reported or not found.

### Evidence table

| # | Paper (venue, year, DOI) | Architecture | Classes | Dataset (source) | Perspective | Split | P / R (drowning R) | mAP50 / mAP50-95 | FPS / hardware | Params / GFLOPs / size | Code / weights | Verification |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | Yang, Wang, Yang, "An Improved YOLOv5 Algorithm for Drowning Detection in the Indoor Swimming Pool", *Applied Sciences* 14(1):200, 2024, [10.3390/app14010200](https://www.mdpi.com/2076-3417/14/1/200) | YOLOv5s + improved Coordinate Attention (SiLU) + BiFPN neck | 3 in dataset section (drowning, treading water, swimming); conclusion says 2 (inconsistent) | Self-collected, 8,572 images, one pool, 4 student volunteers simulating drowning, DJI Mini3 Pro video, 1 frame in 5 | **Drone/overhead over an indoor pool** | Random image-level 7,000/1,572 train/val, **no test set** | P 98.1, R 98.0 (overall; no per-class) | 98.5 / 73.3 (baseline YOLOv5s 98.9 / 73.2, i.e. higher) | 3.7 ms/img; RTX 3060 (FPS not stated) | 7.27M params; GFLOPs N/A | Paper links github.com/Wang-Kaikai/drowning-detection-dataset; **GitHub API returns 404 (Dec 2026)**. Weights not mentioned | Verified |
| 2 | Song, Yao, Xue, Ji, "MS-YOLO: A Lightweight and High-Precision YOLO Model for Drowning Detection", *Sensors* 24(21):6955, 2024, [10.3390/s24216955](https://www.mdpi.com/1424-8220/24/21/6955) | YOLOv8n + MD-C2F (dynamic conv), MDE-C2F (EMA attention), MSI-SPPF, BiFPN | drowning / non-drowning ("safety") | Self-collected, 6,594 images, indoor pool, 4 volunteers simulating 3 drowning behaviours | Aerial, shoreline and water-level (above-water) | Random image-level 8:2 (5,149/1,445), **no separate test set** | P 80.9, R 77.8 (overall); per-class drowning R unclear (table garbled) | 86.4 / 77.7 (ambiguous column) ; YOLOv8n 77.2 | 3.86 ms "on relevant hardware"; trained on RTX 3090; FPS N/A | 3.27M / 7.3 GFLOPs / size N/A | **Not released**: "dataset and code cannot be shared"; data on request | Verified |
| 3 | Zhang, Chen, Shi, "A Pool Drowning Detection Model Based on Improved YOLO" (YOLO11-LiB), *Sensors* 25(17):5552, 2025, [10.3390/s25175552](https://www.mdpi.com/1424-8220/25/17/5552) | YOLO11n + LGCBlock (LAE + GhostC3k2 dynamic conv), C2PSA-iSCSA attention, BiFF-Net (BiFPN + FreqFusion) | swimming, drowning | Self-constructed from Roboflow + internet videos/images; 2,000 images augmented to 4,800; indoor and outdoor pools | Mixed: overhead, eye-level, oblique; above-water **and** underwater | 7:2:1 train/val/test; **not stated whether random frames or by video**; augmentation order vs split not stated | Drowning P 88.4, drowning **R 89.7** | Drowning mAP50 94.1, swimming mAP50 85.6; mAP50-95 N/A | 80.5 FPS; RTX 3090 + Xeon 8362 (not explicitly tied) | 2.02M / 6.2 GFLOPs / 4.25 MB | **Released and verified**: [github.com/Mibugi/Drowning-detection](https://github.com/Mibugi/Drowning-detection) contains `Module/LiB-YOLO.pt` weights, train/val/predict scripts, module code, and `datasets/Drowning Detect.v6-2000.yolov11.zip` (Roboflow export) | Verified |
| 4 | Shen, Yu, Zhang, Wang, "A Dual-Scale Collaborative Vision Framework for UAV-Based Drowning Behavior Recognition", *Applied Sciences* 16(18):9007, 2026, [10.3390/app16189007](https://www.mdpi.com/2076-3417/16/18/9007) | YOLOv8n + EGRCBAM attention + FPIoU loss, cascaded to YOLOv8n-Pose verifier | 5 detector classes (drowning, swimmer, standing in water, lifebuoy user, on shore); pose: drowning/swimming | Internet-sourced (YouTube, Baidu), 1,399 images; plus SeaDronesSee for detector-only test | **UAV / open water** | **Split by source video** ("all frames extracted from the same source video were assigned exclusively to one subset"), 943/284/172 | Detector: overall R 0.578, **drowning R 0.625**; baselines drowning R: YOLO11 0.515, YOLO26 0.455, YOLOv8s 0.423, RT-DETR 0.641. Cascade: P 0.708, R 0.719, **miss rate 0.281**, false alarm 0.176 | Detector mAP50 0.592; drowning mAP50 0.599 | 117 FPS (detector only); Tesla T4 | 6.4M / 8.4 GFLOPs | Code/weights not stated; dataset not released (annotations on request) | Verified (prose; tables rendered as images) |
| 5 | Hong, Jeon, Park, Kim, "AI-based Object Recognition and Risk Detection Technology for Swimming Pool Safety Prediction", *Sensors and Materials* 38(1):295-310, 2026, [10.18494/SAM6101](https://sensors.myu-group.co.jp/sm_pdf/SM4300.pdf) | Stage-1 **person** detector only: YOLOv12 vs RT-DETR-R50 (Stage-2 behaviour classifier is future work) | single `person` (drowning/struggling labels remapped to person) | Public-Set 9,500 images (Roboflow + Wang's GitHub set from #1) and Custom-Set 1,986 images (1 frame/s from video) | Pool, above-water | 60/20/20 per dataset; method (random vs by video) not stated | N/A | Person mAP50/50-95: YOLOv12 0.9777/0.7432 (public), 0.9717/0.8704 (custom); RT-DETR 0.9730/0.6930, 0.9290/0.7890 | YOLOv12 ~5.1 ms (196 FPS), RT-DETR ~7.2 ms (139 FPS); RTX 3090 Ti | N/A | Not stated | Verified (PDF). **Person detection, not drowning classification.** Abstract calls RT-DETR the fast one while its own table shows YOLOv12 faster |
| 6 | "Swimming-YOLO: a drowning detection method in multi-swimming scenarios based on improved YOLO algorithm", *Signal, Image and Video Processing* (Springer), Dec 2024, [10.1007/s11760-024-03744-7](https://link.springer.com/article/10.1007/s11760-024-03744-7) | Improved YOLO (modules N/A from abstract) | swimming / drowning (implied) | N/A | Crowded pools (multi-swimmer) | N/A | Abstract claims "best overall and drowning detection accuracy"; numbers N/A | N/A | "meets practical requirements"; N/A | N/A | Not found | Abstract only (paywalled) |
| 7 | "Lightweight outdoor drowning detection based on improved YOLOv8" (YOLOv8-REH), *J. Real-Time Image Processing* (Springer), 2025, [10.1007/s11554-025-01638-6](https://dl.acm.org/doi/abs/10.1007/s11554-025-01638-6) | YOLOv8n + lightweight modules + pruning | N/A | N/A | Outdoor/remote open water | N/A | N/A | N/A ("sustains average detection accuracy") | FPS +22.9 vs baseline (absolute N/A) | 0.72M / 3.7 GFLOPs / 1.8 MB | Not found | Abstract only |
| 8 | "GEF-YOLO: an enhanced model for detecting drowning risks at sea", *J. Real-Time Image Processing*, 2025, [10.1007/s11554-025-01736-5](https://link.springer.com/article/10.1007/s11554-025-01736-5) | YOLO + GhostConv, SEAM attention head (occlusion), LAMP pruning | N/A | N/A | Sea | N/A | "+2.8% accuracy" | "+0.7% mAP" (absolute N/A) | N/A | reduced (values N/A) | Not found | Abstract only |
| 9 | "DrownACB-YOLO: an Improved YOLO for Drowning Detection in Swimming Pools", *J. Donghua Univ. (Eng. Ed.)*, received Jun 2024, [journal page](https://journal.hep.com.cn/jdue/EN/10.19884/j.1672-5220.202406015) | YOLOv5 + changed pooling/upsampling; adds a **transition (pre-drowning) label** | swimming, transition, drowning (implied) | N/A | Pool | N/A | N/A | N/A | N/A | N/A | Not found | Abstract only |
| 10 | He et al., "An Improved Swimming Pool Drowning Detection Method Based on YOLOv8", IEEE ITOEC 2023, [10.1109/ITOEC57671.2023.10291322](https://ieeexplore.ieee.org/document/10291322) | YOLOv8 + Coordinate Attention + FReLU | N/A | "swimmer dataset" (N/A) | Pool | N/A | N/A | mAP 91.78 (+1.63 vs YOLOv8) | N/A | N/A | Not found | Abstract only |
| 11 | Amer et al., "Intelligent eyes on water: YOLOv11-based real-time drowning detection system", *J. Supercomputing* (Springer), 2025, [10.1007/s11227-025-07732-7](https://www.researchgate.net/publication/394500994_Intelligent_eyes_on_water_YOLOv11-based_real-time_drowning_detection_system) | YOLO11 | N/A | N/A | Pool | N/A | N/A | Search snippet: mAP@0.5 = 0.98 (unconfirmed) | N/A | N/A | Not found | Snippet only, treat as unverified |
| 12 | "Improved Automatic Drowning Detection Approach with YOLOv8", *Eng., Tech. & Applied Sci. Research* (ETASR), [PDF](https://etasr.com/index.php/ETASR/article/download/8834/4261/37106) | YOLOv8 + Ghost / C3Ghost | N/A | N/A | N/A | N/A | N/A | N/A | N/A | "reduced" | Not found | Snippet only |
| 13 | Underwater Drowning Detection Dataset (Figshare, [29497235](https://figshare.com/articles/dataset/Underwater_Drowning_Detection_Dataset/29497235)) | YOLOv8n baseline | Swimming, Struggling, Drowning | 5,613 annotated **underwater** images, controlled pool | Underwater (deprioritized) | N/A | N/A | 97.5 mAP50 (baseline) | N/A | N/A | **Dataset public** | Snippet only |

Other titles 2023-2025 listed by the JMIR systematic review (not individually checked here): Bai et al. "Improved YOLOv7 fusion detection line for swimming pool drowning detection" (IEEE ICEMI 2023, 10.1109/ICEMI59194.2023.10270676); He et al. "Automatic real-time detection of infant drowning using YOLOv5 and Faster R-CNN" (J. Social Computing 2023, 10.23919/JSC.2023.0006, two-stage detector comparison); Wei & Ren "Drowning detection based on YOLOv8 improved by GP-GAN augmentation" (ICLR 2023 Tiny Papers); Gao et al. "Design of drowning detection method based on YOLOv8" (IEEE ICCASIT 2024); Chang & Zhang "Drowning detection based on YOLOv8-pose" (IEEE ICSAI 2024); Zhou et al. "YOLOv5-FRNet ... multi-model cascade" (2025, 10.62517/jbdc.202501210); Fan et al. multi-scale receptive-field YOLOv8 (IEEE ITOEC 2025) — [JMIR review](https://pmc.ncbi.nlm.nih.gov/articles/PMC13730513/). arXiv [2604.18088](https://arxiv.org/html/2604.18088) (UAV distressed-swimmer localization, YOLO version comparison with synthetic data) is drone/open-water. Underwater-only: arXiv [2509.12682](https://arxiv.org/pdf/2509.12682) (YOLOv8-v11 underwater, Jetson Nano mention, not verified).

## Which papers specifically target fixed above-water pool cameras?

### Takeaway
None of the fully-read papers is a clean "fixed above-water pool camera" study with an independent test set. MS-YOLO (pool, above-water mixed angles) and YOLO11-LiB (pool, but mixed above-water + underwater) are the closest; the much-cited Yang et al. YOLOv5 pool paper is actually drone footage over a pool.

### Cited Findings
- MS-YOLO's dataset was shot in one indoor pool from aerial, shoreline and water-level views with 4 volunteers simulating drowning — [Song et al., Sensors 2024](https://www.mdpi.com/1424-8220/24/21/6955)
- Yang et al.'s "indoor swimming pool" dataset was recorded with a DJI Mini3 Pro drone (overhead), 4 volunteers, one pool — [Yang et al., Appl. Sci. 2024](https://www.mdpi.com/2076-3417/14/1/200)
- YOLO11-LiB mixes overhead, eye-level and oblique views and both above-water and underwater images from indoor and outdoor pools, built from Roboflow and internet material — [Zhang et al., Sensors 2025](https://www.mdpi.com/1424-8220/25/17/5552)
- Hong et al. target pool CCTV but only benchmark a single-class `person` detector (YOLOv12 vs RT-DETR), deferring drowning classification to future work — [Hong et al., Sensors and Materials 2026](https://sensors.myu-group.co.jp/sm_pdf/SM4300.pdf)
- Swimming-YOLO, DrownACB-YOLO and He et al. (ITOEC 2023) are pool papers but their camera setup could not be checked (paywalled) — [Swimming-YOLO](https://link.springer.com/article/10.1007/s11760-024-03744-7); [DrownACB-YOLO](https://journal.hep.com.cn/jdue/EN/10.19884/j.1672-5220.202406015); [He et al.](https://ieeexplore.ieee.org/document/10291322)

### Inferences
- For a fixed side-view pool camera (this app's z5cc use case), there is no published single-frame benchmark matching that geometry; drone-over-pool (Yang) data is a closer fit to the app's overhead `ddt_v2` model than to the side-view one.

### Gaps
- Camera geometry for Swimming-YOLO, DrownACB-YOLO, Amer et al. (YOLO11) and the IEEE conference papers could not be confirmed (paywalls).

## What drowning-class recall / false-negative rates are reported, separate from overall mAP?

### Takeaway
Drowning-class recall is rarely reported. Where it is, values range from ~0.45-0.64 (UAV open water, video-level split) to ~0.90 (pool, split method unclear); most papers report only overall P/R/mAP.

### Cited Findings
- YOLO11-LiB: drowning precision 88.4%, drowning recall 89.7%, drowning mAP50 94.1% (swimming mAP50 85.6%) — [Zhang et al. 2025](https://www.mdpi.com/1424-8220/25/17/5552)
- UAV dual-scale: proposed detector drowning recall 0.625; YOLO11 0.515, YOLO26 0.455, YOLOv8s 0.423, RT-DETR 0.641; full cascade miss rate 0.2813, false-alarm rate 0.1759 — [Shen et al. 2026](https://www.mdpi.com/2076-3417/16/18/9007)
- MS-YOLO: overall P 80.9%, R 77.8%; per-class columns are garbled in the published table so drowning recall cannot be extracted reliably — [Song et al. 2024](https://www.mdpi.com/1424-8220/24/21/6955)
- Yang et al.: overall R 98.0% only; per-class shown only as a confusion-matrix figure — [Yang et al. 2024](https://www.mdpi.com/2076-3417/14/1/200)
- Systematic review of 30 pool drowning studies: precision reported in 36.7% and recall in 33.3% of studies; accuracy (mean 90.9%) is the most-reported metric — [Chepkorir et al., JMIR Rehabil. Assist. Technol. 2026](https://pmc.ncbi.nlm.nih.gov/articles/PMC13730513/)

### Inferences
- The only paper with a leak-free (video-level) split shows drowning recall around 0.5-0.6 for stock YOLO11/YOLO26, far below the 90-98% figures from random-split pool papers. This supports keeping the app's low drowning threshold (0.25) and temporal/submersion rules rather than relying on single-frame recall.
- RT-DETR had the highest drowning recall (0.641) in the UAV study but at ~20 FPS on a T4 — [Shen et al. 2026](https://www.mdpi.com/2076-3417/16/18/9007).

### Gaps
- No pool paper reports drowning-class false-negative rate on held-out people/pools.

## Do any papers report cross-dataset / cross-pool generalization or real-world deployment?

### Takeaway
Essentially no. One UAV paper tests its detector on SeaDronesSee; no pool paper reports cross-pool tests or field deployment, and the systematic review found zero cross-dataset evaluations.

### Cited Findings
- "no studies conducted cross-dataset evaluation"; only 1/30 studies showed both real-time performance and real-world evaluation; all relied on private datasets — [JMIR review 2026](https://pmc.ncbi.nlm.nih.gov/articles/PMC13730513/)
- Shen et al. evaluate the detector only on SeaDronesSee (mAP50 0.640 to 0.667 vs YOLOv8n) and state the full cascade does not claim cross-dataset generalization; no physical UAV deployment — [Shen et al. 2026](https://www.mdpi.com/2076-3417/16/18/9007)
- Hong et al. compare training on public (Roboflow) vs custom vs hybrid data but test each on its own split, not across — [Hong et al. 2026](https://sensors.myu-group.co.jp/sm_pdf/SM4300.pdf)
- MS-YOLO, Yang et al. and YOLO11-LiB report no cross-dataset or field results; Yang et al. acknowledge real drowning may look different from simulation — [Song 2024](https://www.mdpi.com/1424-8220/24/21/6955); [Yang 2024](https://www.mdpi.com/2076-3417/14/1/200); [Zhang 2025](https://www.mdpi.com/1424-8220/25/17/5552)

### Inferences
- All pool datasets use volunteers simulating drowning; real-drowning appearance (Instinctive Drowning Response in real incidents) is untested.

### Gaps
- No real-incident footage benchmark was found.

## Which papers release weights/code?

### Takeaway
Most do not. Only YOLO11-LiB has a verified public repo with weights and dataset; Yang et al.'s linked dataset URL is now 404.

### Cited Findings
- YOLO11-LiB repo [Mibugi/Drowning-detection](https://github.com/Mibugi/Drowning-detection) exists (last push 2025-08-28) and contains `LiB-YOLO.pt`, training/val/predict scripts, custom modules and a Roboflow dataset zip (checked via GitHub API, Dec 2026).
- Yang et al. link github.com/Wang-Kaikai/drowning-detection-dataset — [paper](https://www.mdpi.com/2076-3417/14/1/200); the GitHub API returned "Not Found" for that repo in Dec 2026 (the user has a different `datasets` repo whose contents could not be confirmed). Hong et al. 2026 say they used this dataset from GitHub, so it was public at some point — [Hong et al.](https://sensors.myu-group.co.jp/sm_pdf/SM4300.pdf)
- MS-YOLO: "The dataset and code cannot be shared" — [Song et al.](https://www.mdpi.com/1424-8220/24/21/6955)
- Shen et al.: dataset not released; code/weights not stated — [Shen et al.](https://www.mdpi.com/2076-3417/16/18/9007)
- Figshare underwater dataset (5,613 images, 3 classes) is public — [Figshare](https://figshare.com/articles/dataset/Underwater_Drowning_Detection_Dataset/29497235)

### Inferences
- YOLO11-LiB weights are the only drop-in candidate for comparison with the app's `z5cc` model, but its mixed above/underwater Roboflow data differ from a fixed side-view camera.

### Gaps
- Availability for Swimming-YOLO, YOLOv8-REH, GEF-YOLO, DrownACB-YOLO, Amer et al. not confirmed (paywalled); no repos found in searches.

## Are 95-99% mAP results likely inflated by frame-level random splits?

### Takeaway
Very likely for the highest numbers. The 98.5% mAP50 paper used a random image split of frames sampled every 5th frame from video with no test set; the only video-level split paper reports ~0.6 mAP50.

### Cited Findings
- Yang et al.: frames sampled 1-in-5 from drone video, randomly split 7,000/1,572 train/val, no test set, 4 volunteers, one pool; mAP50 98.5% — [Yang et al.](https://www.mdpi.com/2076-3417/14/1/200)
- MS-YOLO: random 8:2 image split, no test set — [Song et al.](https://www.mdpi.com/1424-8220/24/21/6955)
- YOLO11-LiB: 7:2:1 split, method unstated; augmented 2,000 to 4,800 images without saying whether augmentation preceded splitting — [Zhang et al.](https://www.mdpi.com/1424-8220/25/17/5552)
- Hong et al.: custom set from 1 frame/s video, 60/20/20 split, method unstated; person mAP50 0.93-0.98 — [Hong et al.](https://sensors.myu-group.co.jp/sm_pdf/SM4300.pdf)
- Shen et al. explicitly assign all frames of a source video to one subset; detector mAP50 0.592 — [Shen et al.](https://www.mdpi.com/2076-3417/16/18/9007)
- Figshare underwater dataset baseline 97.5% mAP50 (split unknown) — [Figshare](https://figshare.com/articles/dataset/Underwater_Drowning_Detection_Dataset/29497235)

### Inferences
- The gap between 98.5% (random split) and ~0.6 (video split) is partly task difficulty (UAV open water vs. pool) and partly leakage; it cannot be separated from these papers alone. Internal consistency problems (Yang: abstract claims gains where table shows drops; MS-YOLO: conflicting improvement figures) further weaken the headline numbers.

### Gaps
- No paper reports the same model under both random and video-level splits.

## How robust are they under reflections, glare, sunlight, splash, occlusion, crowds, night?

### Takeaway
No reviewed paper quantifies robustness; at most qualitative example images. The systematic review says glare, occlusion and crowding are addressed in under 10% of studies.

### Cited Findings
- Glare, occlusion and crowding "rarely addressed (<10% of studies)" — [JMIR review](https://pmc.ncbi.nlm.nih.gov/articles/PMC13730513/)
- MS-YOLO data collected "under normal illumination and water conditions"; reflective ripples listed as future work — [Song et al.](https://www.mdpi.com/1424-8220/24/21/6955)
- YOLO11-LiB shows single example images for glare, crowd occlusion, splash and small targets; night images in dataset but no night evaluation — [Zhang et al.](https://www.mdpi.com/1424-8220/25/17/5552)
- Shen et al. list occlusion, overlap, reflections, glare, splashing and low light as failure conditions without measuring them — [Shen et al.](https://www.mdpi.com/2076-3417/16/18/9007)
- Swimming-YOLO targets crowded pools where floating objects are confused with drowning swimmers (claims only) — [Swimming-YOLO](https://link.springer.com/article/10.1007/s11760-024-03744-7); GEF-YOLO adds SEAM attention for occlusion at sea (claims only) — [GEF-YOLO](https://link.springer.com/article/10.1007/s11554-025-01736-5)

### Inferences
- Robustness must be measured by the app team on their own held-out pools/videos; no literature number transfers.

### Gaps
- No quantitative night, sunlight-glare or crowded-pool results found in any paper. No YOLO26 drowning paper beyond its use as a baseline in Shen et al. was found. No DETR-variant drowning *classification* paper in a pool was found (RT-DETR appears only as a person detector in Hong et al. and a baseline in Shen et al.).
