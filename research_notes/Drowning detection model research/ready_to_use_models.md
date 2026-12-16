# Ready-to-use drowning detection models with downloadable weights (as of 2026-12-09)

Method note: weight availability on GitHub was checked with the GitHub REST API (`/git/trees/HEAD?recursive=1` and `/releases`); a file counts as "verified" only when it appears as a git blob with a byte size. All sizes found were in the MB range, so they are real binaries, not Git LFS pointer files (~130 bytes). Hugging Face files were checked with the HF model API (`?blobs=true`), which lists each file with its size. Roboflow Universe pages returned HTTP 403 to automated fetching, so Roboflow details come only from search-engine snippets and are marked unverified. No weight file was downloaded or executed. Weights were not opened, so class lists come from READMEs or inference code. A missing LICENSE means no root `LICENSE` file was found (HTTP 404). A `LICENSE.md` or similar could still exist.

## Which GitHub repos actually ship drowning weights, and which ship only code or demos?

### Takeaway
At least 10 GitHub repos commit real drowning-model weight files directly to the repo. None uses GitHub Releases, and none needed a Google Drive link. The most relevant for a fixed above-water pool camera are: TangDauBang (YOLO11m, 3 classes, 40.5 MB), musabbir-arrafi (YOLOv8, 22.5 MB), Hasibwajid (YOLOv8n, Roboflow data), zseng0912 ("abovewaterModel.pt"), Taqiyyfaiz (YOLO11n, 2 classes) and Mibugi (YOLO11-LiB, a peer-reviewed paper). Every reported metric is a self-report on the author's own split. Many popular or recent repos (Nico31415 at 174 stars, DeclinV, nixbel, Shatha-1, Raja-Ali-Akhtar, Anushka1510, SoaresPedroBit) ship no weights in the repo.

### Cited Findings

**Repos with verified weight files (git blobs with sizes):**

- **TangDauBang/Drowning-Detection-System-YOLO11**
  - Files: `ai_core/best.pt` (40,514,732 B) plus stock `yolo11n.pt` (5,613,764 B). No releases. Last push 2026-10-22. — [repo](https://github.com/TangDauBang/Drowning-Detection-System-YOLO11)
  - The README calls it a "Fine-tuned YOLO11m" with P 88.39%, R 86.13%, mAP@50 91.42%. It says these were "Evaluated on an independent, unseen pool drowning test set" (self-report; no dataset named). It also says the model is tuned for "underwater bubble streams and deep submersion scenarios". — [README](https://github.com/TangDauBang/Drowning-Detection-System-YOLO11)
  - Classes: the inference code treats 3 classes. Class 0 is drowning ("drown" in the name or cls_id==0) and class 2 is swimming. The name of class 1 is not shown (possibly out-of-water; unverified).
  - The code runs a 2-stage option with stock `yolo11n.pt` for person tracking. It predicts at conf 0.02 and imgsz 640 (GPU) or 480 (CPU). — [ai_core/inference.py](https://github.com/TangDauBang/Drowning-Detection-System-YOLO11/blob/main/ai_core/inference.py)
  - License: the README badge says MIT, but no root LICENSE file was found (404).
  - Inference instructions: `python ai_core/inference.py --source video.mp4`, plus a Flask dashboard. Reproducible.
- **musabbir-arrafi/drowning-incident-detection**
  - Files: `best.pt` (22,490,777 B, which matches a YOLOv8s-sized checkpoint; architecture inferred from size only). Last push 2024-01-19. 13 stars. — [repo](https://github.com/musabbir-arrafi/drowning-incident-detection)
  - The README describes a pool "drowning probability" app with a live Streamlit demo and `python run.py`. `installs.txt` lists `ultralytics`. Classes, dataset, metrics and license: N/A (no LICENSE file). — [README](https://github.com/musabbir-arrafi/drowning-incident-detection)
- **Hasibwajid/Automated-Drowning-Detection-YOLOV8**
  - Files: `model.pt` (6,324,643 B, YOLOv8n-sized). Last push 2024-01-18. 18 stars. — [repo](https://github.com/Hasibwajid/Automated-Drowning-Detection-YOLOV8)
  - Trained first on Roboflow `object-detection-model/drowning-detection-wqiom`, then fine-tuned 20 epochs on `team-burraq/drowning-detection-main`. Metrics: N/A (none given). License: none found. — [README](https://github.com/Hasibwajid/Automated-Drowning-Detection-YOLOV8)
- **zseng0912/Drowning-Detection-System**
  - Files: `fastapi-backend/model/detection_model/abovewaterModel.pt` (19,178,394 B) and `underwaterModel.pt` (19,180,506 B). Both sizes match a YOLOv8s/YOLO11s-class model; the architecture is not stated. Also ships a FUnIE-GAN `.h5` (16.9 MB) for underwater image enhancement. Last push 2026-03-18. 7 stars. — [repo](https://github.com/zseng0912/Drowning-Detection-System)
  - Trained "via Roboflow and Ultralytics Hub" (dataset not named). Classes and metrics: N/A. License: none found. Runs as a FastAPI and React app. — [README](https://github.com/zseng0912/Drowning-Detection-System)
- **Taqiyyfaiz/Real-Time-Drowning-Detection-YOLOv11**
  - Files: `models/best.pt` (6,257,130 B, YOLO11n). Last push 2026-05-23. — [repo](https://github.com/Taqiyyfaiz/Real-Time-Drowning-Detection-YOLOv11)
  - Classes: normal (swimming) and drowning. Self-reported: drowning recall 88.9% (48/54 instances) and normal recall 98%. Trained 80 epochs on CPU on a dataset that is not named. Uses a temporal state machine. License: none found. — [README](https://github.com/Taqiyyfaiz/Real-Time-Drowning-Detection-YOLOv11)
- **Mibugi/Drowning-detection** (code for the peer-reviewed YOLO11-LiB paper)
  - Files: `Module/LiB-YOLO.pt` (4,464,654 B), stock `yolo11n.pt`, and a dataset zip `datasets/Drowning Detect.v6-2000.yolov11.zip` (101 MB). Release list not checked (API rate limit). — [repo](https://github.com/Mibugi/Drowning-detection)
  - Paper: YOLO11-LiB, based on YOLO11n, with classes Swimming and Drowning. Data: 2,000 original images (4,800 after augmentation) from Roboflow and the internet, mixing above-water and underwater views and overhead, eye-level and oblique angles. Reported drowning P 88.4%, R 89.7%, mAP50 94.1%, and swimming mAP50 85.6% (paper self-report, 7:2:1 split). — [Sensors 2025, 25(17), 5552](https://www.mdpi.com/1424-8220/25/17/5552)
  - Uses custom modules (LGCBlock, C2PSAiSCSA, BiFF-Net), so loading needs the repo's modified Ultralytics code (inference.)
- **yashpotdar-py/drowning-detection-system**
  - Files: `best.onnx` (12,239,844 B) and `models/drowning_detection_yolov8/weights/best.pt` (6,254,169 B, YOLOv8n). License: MIT (LICENSE file confirmed). Last push 2024-10-28. 9 stars. — [repo](https://github.com/yashpotdar-py/drowning-detection-system)
  - Classes: Active Drowning, Possible Passive Drowning, Swimming. Data: **drone footage**, Roboflow export "AI Drone Lifeguard - v6", 1,309 images. Metrics: N/A in README. — [README](https://github.com/yashpotdar-py/drowning-detection-system); [data/README.roboflow.txt](https://github.com/yashpotdar-py/drowning-detection-system/blob/main/data/README.roboflow.txt)
- **randhana/Drowning-Detection-** (49 stars, the most-starred repo that ships weights)
  - Files: `model.pth` (1,088,235 B). License: MIT, 2023. Last push 2026-11-08. — [repo](https://github.com/randhana/Drowning-Detection-)
  - **Not a detector.** `DrownDetect.py` loads a small `CustomCNN` classifier with labels `drowning` / `normal` from `lb.pkl`, applied to person crops. A YOLO person detector is mentioned in the README. — [DrownDetect.py](https://github.com/randhana/Drowning-Detection-/blob/main/DrownDetect.py)
- **RayyanAAlnimer/ORCA-drowning-detection-pipeline**
  - Files: `models/checkpoints/.../tcn_best.pt` (540,665 B). This is a temporal TCN classifier, not an image detector. Last push 2026-05-04. — [repo](https://github.com/RayyanAAlnimer/ORCA-drowning-detection-pipeline)

**Repos whose weights are only generic, not drowning-trained:**

- **FranklineMisango/Drowning_Detection**: only stock `yolov8n.pt` and `yolov8s.pt`. — [repo](https://github.com/FranklineMisango/Drowning_Detection)
- **Zagroz901/...YoloPoseEstimationV8**: only stock `yolov8n-pose.pt`, used with pose rules. — [repo](https://github.com/Zagroz901/Save-people-from-drowning-in-the-swimming-pool-by-YoloPoseEstimationV8)
- **alishan24456-glitch/pool-drowning-detection**: stock COCO `yolov8n.onnx` (12.8 MB). Drowning is flagged by tracking and stillness rules on an overhead pool camera. — [repo README](https://github.com/alishan24456-glitch/pool-drowning-detection)

**Repos with no weight files in the repo and no releases (code or demo only):**

- **Nico31415/Drowning-Detector** (174 stars, 2019). Stock YOLO person detection plus position heuristics; the README targets an underwater Pi camera. — [repo](https://github.com/Nico31415/Drowning-Detector)
- **DeclinV/drowning-detection-yolov8** (2026-09-14)
  - YOLOv8n trained 50 epochs on Roboflow `drowning-detection-wqiom` (9,984 images, CC BY 4.0). Classes: Drowning, Person out of water, Swimming.
  - Self-reported metrics on the dataset's own split: all-class P 0.871, R 0.809, mAP50 0.867. Drowning: P 0.876, R 0.809, mAP50 0.906.
  - The README calls it "underwater and aerial" footage, but the demo shows pool CCTV. **The weights are not in the repo.** — [README](https://github.com/DeclinV/drowning-detection-yolov8)
- **nixbel/Real-Time-Drowning-Detection-using-YOLOv8-Prototype-and-Training**: weights are hosted on Hugging Face `tonett/drowningv1` (see next section). Its Google Drive link is a demo video, not weights. — [README](https://github.com/nixbel/Real-Time-Drowning-Detection-using-YOLOv8-Prototype-and-Training)
- **Shatha-1/CV-PROJECT-SDAIA**
  - Fine-tuned YOLOv8n on Roboflow `liptwo-z7hes/drowning-detection-qsuzf` (496 images, CC BY 4.0, classes drowning and swimming).
  - README self-report: P 0.858, R 0.791, mAP50 0.870.
  - `best.pt` and `best.onnx` are mentioned but not committed. — [README](https://github.com/Shatha-1/CV-PROJECT-SDAIA)
- **SoaresPedroBit/DeteccaoAfogamento-DrowningAlert**
  - YOLO11n, YOLO26n and YOLO26s on its own Roboflow set. Classes: adulto_ok, afogamento, crianca_ok, piscinas.
  - On the Roboflow test split: mAP50 up to 0.738 and recall about 0.72.
  - The author warns that the Roboflow split leaks frames from the same video. On unseen videos, drowning recall "cai para 0.13" (falls to 0.13). No weights in the repo. — [README](https://github.com/SoaresPedroBit/DeteccaoAfogamento-DrowningAlert)
- **Raja-Ali-Akhtar/drowning-detector**: YOLOv8, ByteTrack, MediaPipe and an LSTM. MIT license. The README describes a weights folder, but no weight files are committed. — [README](https://github.com/Raja-Ali-Akhtar/drowning-detector)
- **Anushka1510/Drowning-detection-using-yolov11**: the README references `weights/best.pt`, but the file is not committed. — [repo](https://github.com/Anushka1510/Drowning-detection-using-yolov11)
- **salamthabet95/yolov8-drowning-detection**: YOLOv8 trained on 1,193 Roboflow images. No weights. — [README](https://github.com/salamthabet95/yolov8-drowning-detection)
- Also no committed weights: **khh4lid/aquaguard-ai**, **pizzasaurusrex/poolguard**, **kapi0okapi/vaktsom**, **Karthikeya4Ds-Ai/AquaGuard-AI**, **Dhavalnvm/Poseidon-Watch**, **Fatima24dec/Real-Time-Pool-Drowning-Detection-and-Alert-System**, **ksasnh5777-pixel/Najda-V3**. — GitHub API tree listing, 2026-12-09.
  - khh4lid's models are pool segmentation and child/adult detection, not drowning classes. Its README mentions `download_models.py` "Download weights from Drive"; the Drive link was not checked. — [README](https://github.com/khh4lid/aquaguard-ai)
- **Z5cc/drowning-detection** (the upstream source of the user's side-view data)
  - A YOWOv2-based spatio-temporal action localizer with a ConvLSTM, classes swim and drown, built from 82 YouTube videos.
  - **No pretrained weights are listed or linked.** No license is stated. — [repo](https://github.com/Z5cc/drowning-detection)
- **GitHub search scale:** "drowning detection" matched 289 repos and "drown detection" 387, mostly student projects pushed in 2025–2026. A large group of "VirtualEye - Life Guard for Swimming Pools" SmartInternz repos (2022–2023) are course templates. — [GitHub search API](https://api.github.com/search/repositories?q=drowning+detection)
- **QQ767172261/** and **YOLOv8-YOLOv11-Segmentation-Studio/** repos are Chinese "source code and dataset" listings. lonlonago's dataset repos say "Sponsor to obtain the full data files". These look like paid-download listings and were not treated as open weights. — [GitHub search API](https://api.github.com/search/repositories?q=drowning+yolov8)

### Inferences
- **Best fit for a fixed above-water pool camera:**
  - TangDauBang: YOLO11m, 3 classes, pool test videos.
  - zseng0912: `abovewaterModel.pt`.
  - Taqiyyfaiz: YOLO11n, pool footage.
  - Mibugi: YOLO11-LiB, mixed views, peer-reviewed. Its custom modules may hinder TFLite export.
  - musabbir-arrafi and Hasibwajid: YOLOv8, pool and Roboflow data.
- **Not a fit:** yashpotdar-py is drone-view. randhana and ORCA are classifiers, not detectors.
- None of these metrics come from an independent test set. SoaresPedroBit shows that Roboflow-split metrics can collapse on unseen videos (recall about 0.72 on the Roboflow test split vs 0.13 on unseen videos), and the same caution likely applies to every high score above.
- None of the repos publishes a ready `.tflite`. Exporting `.pt` with Ultralytics to TFLite is straightforward for stock YOLOv8 and YOLO11 heads, but not for YOLO11-LiB's custom modules (inference).

### Gaps
- Classes inside musabbir-arrafi `best.pt`, zseng0912 `abovewaterModel.pt` and the name of TangDauBang class 1 were not confirmed, because the weights were not downloaded or opened.
- Training datasets of TangDauBang, zseng0912 and Taqiyyfaiz are not named in their READMEs.
- The Mibugi release list and last-commit date could not be read (GitHub API rate limit).
- Google Drive weight links: none of the checked repos relied on a Drive link for weights. khh4lid's Drive download script was not opened, so its liveness is unknown.

## Which Hugging Face model repos exist for drowning detection, and what files do they contain?

### Takeaway
Only about 5 genuine drowning-detection model repos exist on Hugging Face; the other "drown" hits are unrelated TTS, LLM, LoRA or zip uploads. The best-documented are **triq0/lifeguard-drone-z5cc** and **triq0/lifeguard-drone-ddt**. Their filenames, input sizes and classes exactly match the models already in this app (`z5cc_s448_final`, `ddt_v2`), so they are almost certainly the user's or teammate's own published checkpoints, not independent alternatives. The truly third-party options are `tonett/drowningv1` (YOLOv8m, swimming and drowning) and `Bagsangbin/yolo8s-drowning-detection` (an undocumented YOLOv8s).

### Cited Findings
- **triq0/lifeguard-drone-z5cc**
  - Files: `z5cc_s448_final.pt` (19,149,786 B, FP16), `INFERENCE.md`, `SHA256SUMS.txt`, `config.yaml`. Created 2026-11-25. — [HF API](https://huggingface.co/api/models/triq0/lifeguard-drone-z5cc?blobs=true)
  - Model: YOLO11s at 448×448, classes 0 swimming and 1 drowning, side-view or poolside camera.
  - Data: the Z5cc YouTube "Lifeguard Rescue" footage, split by video.
  - Held-out test of 6 videos and 6,631 images: mAP50 0.704, mAP50-95 0.330, drowning AP50 0.649, drowning P/R 0.737/0.633 (model card, from the project's training report).
  - License "unresolved": the upstream data has no license and Ultralytics is AGPL-3.0. — [model card](https://huggingface.co/triq0/lifeguard-drone-z5cc)
- **triq0/lifeguard-drone-ddt**
  - Files: `ddt_v2_final.pt` (19,183,578 B). — [HF API](https://huggingface.co/api/models/triq0/lifeguard-drone-ddt?blobs=true)
  - Model: YOLO11s at 640, classes swimming, drowning and out_of_water, overhead or high-mounted camera.
  - Data: Roboflow `drowningdetection-2zzxz/drowningdetectiontracking` v1 (shown as CC BY 4.0; original provenance unknown), human-reviewed down to 1,190 train+valid images.
  - Test set of 217 images: mAP50 0.636; drowning AP50/P/R 0.427/0.581/0.462. out_of_water is not measurable (0 test boxes). License unresolved. — [model card](https://huggingface.co/triq0/lifeguard-drone-ddt)
- **triq0/lifeguard-drone-pose**: the stock Ultralytics `yolo11s-pose.pt` (adopted) plus 4 experimental pose checkpoints. It is display only and never drives alerts. — [model card](https://huggingface.co/triq0/lifeguard-drone-pose)
- **tonett/drowningv1**
  - Files: `best.pt` (52,032,018 B), `finetunev1.pt` (52,030,034 B), `v4.pt` (52,037,202 B). No model card (README "Entry not found"). Last modified 2025-10-13. — [HF API](https://huggingface.co/api/models/tonett/drowningv1?blobs=true)
  - The companion GitHub README documents it:
    - YOLOv8m trained on `SwimmingXDrowningv4`, then fine-tuned 150 epochs on `drowningdetectiontonet`.
    - Classes: `swimming` and `drowning`.
    - Usage: `hf_hub_download("tonett/drowningv1", "best.pt")`.
    - No metrics are stated in the sections read. No license. — [nixbel README](https://github.com/nixbel/Real-Time-Drowning-Detection-using-YOLOv8-Prototype-and-Training)
- **Bagsangbin/yolo8s-drowning-detection**
  - Files: `yolo8s_drowning_detect.pt` (22,533,546 B). License tag agpl-3.0. Last modified 2026-03-24. — [HF API](https://huggingface.co/api/models/Bagsangbin/yolo8s-drowning-detection?blobs=true)
  - The card is an unfilled template; its only description is Korean for "yolo8s drowned-person detection model". Classes, data and metrics: N/A. — [model card](https://huggingface.co/Bagsangbin/yolo8s-drowning-detection)
- **Irrelevant hits for "drown":**
  - DaniFoxyUltimate/DrowningDrowningSinkingSinking and vinnystop/Drowned are zip uploads.
  - drownnila/Ergonomic_TTS_* are TTS models.
  - ThalisAI/drowned-spires-style-lora is an image LoRA. DROWNdd/progrpo_* is an LLM. — [HF search "drown"](https://huggingface.co/api/models?search=drown&full=true&limit=100)
- Searches for "lifeguard", "swim", "pool-safety", "aquaguard" and "afogamento" found no other drowning detectors. The "lifeguard" search found only the triq0 models plus empty 2023 "AI-Lifeguard" repos. — [HF search "lifeguard"](https://huggingface.co/api/models?search=lifeguard)

### Inferences
- The triq0 cards are the most rigorous public documentation found: video-level splits, leakage checks, honest disclosures. But they are the same models the app already ships, so they add no new detector.
- `tonett/drowningv1` is the only third-party HF model with a known class schema. Its datasets ("SwimmingXDrowning", "drowningdetectiontonet") look like Roboflow project names and probably overlap the common Roboflow drowning pool sets (inference).

### Gaps
- No metrics for tonett/drowningv1 or Bagsangbin were found.
- The HF full-text search may miss repos that never use "drown" in their id.

## Which Roboflow Universe projects have a trained drowning model, and can the weights be exported?

### Takeaway
Many Roboflow Universe drowning projects advertise a trained model and hosted API. Their mAP50 values (roughly 43% to 97%) are auto-metrics on each project's own validation split. Roboflow's docs now say weight download (ONNX/.pt for YOLOv8, YOLO26, RF-DETR and Roboflow 3.0) is available to the account that trained the model, including the Free tier. But according to Roboflow community answers, Universe models trained by others are usable only through the hosted API or the `inference` package, not as a raw `.pt`. Universe pages returned HTTP 403 to automated fetches, so per-project details below are unverified search snippets.

### Cited Findings
- **Roboflow docs on weight download:**
  - "Core, including the Free Tier, supports downloading weights through the Python SDK."
  - ONNX and .pt are available for RF-DETR, Roboflow 3.0, YOLOv8, YOLOv12, YOLO26 and YOLO-NAS. TFLite int8 is available for Roboflow 3.0, YOLOv8, YOLOv12 and YOLO26.
  - The page does not address Universe models trained by others. — [Roboflow docs](https://docs.roboflow.com/deploy/download-roboflow-model-weights)
- A Roboflow forum answer says weights can't be downloaded for public Universe projects you didn't train, and suggests the Inference package instead. This is community-sourced, not official. — [discuss.roboflow.com](https://discuss.roboflow.com/t/how-can-i-get-the-native-pt-file-of-the-https-universe-roboflow-com-cricket-qnb5l-basketball-xil7x-model/12294)
- **Projects listed with a trained model** (search-snippet metrics, project's own split, unverified):

  | Project | Model type | mAP50 | Images | Classes / notes |
  |---|---|---|---|---|
  | project-rrsvg "Swimming Pool Safety Management" | N/A | 97.4% | ~3.5k | normal, drowning, floundering, swimming |
  | antonio-fontenele drowning-detection-fxnax | YOLO-NAS | 92.6% | 6,277 | N/A |
  | harinis-space drowning-detection | N/A | 92.7% | 430 | N/A |
  | pool-safety "Pool Drowning Detection" | N/A | 91.4% | 58 | N/A |
  | ai-lifeguard-6qzmf drowning-detection-qajwr | YOLOv9 | 83.3% (P 79.3%, R 76.8%) | 3,337 | N/A |
  | zidan-nlsjs drowning-detection-e6kbk | YOLOv8 | 84.6% | 855 | CC BY 4.0 |
  | senior2-yxmvn | N/A | 43.0% | 82 | N/A |

  — [project-rrsvg](https://universe.roboflow.com/project-rrsvg/swimming-pool-safety-management); [antonio-fontenele](https://universe.roboflow.com/antonio-fontenele-s6m5j/drowning-detection-fxnax); [harinis-space](https://universe.roboflow.com/harinis-space/drowning-detection); [pool-safety](https://universe.roboflow.com/pool-safety/pool-drowning-detection); [ai-lifeguard](https://universe.roboflow.com/ai-lifeguard-6qzmf/drowning-detection-qajwr); [zidan model v8](https://universe.roboflow.com/zidan-nlsjs/drowning-detection-e6kbk/model/8); [senior2](https://universe.roboflow.com/senior2-yxmvn/senior2)
- **Other projects advertising a pretrained model and API:**
  - aqua-wings/drowning-detection-c2xfq: YOLOv11, classes drowning, human and not-drowning.
  - drowning-project/drowning-detection-yujmx: YOLOv8s.
  - Also aquasurvai drowning-detection-ftspy and -bwe2j. — [aqua-wings](https://universe.roboflow.com/aqua-wings/drowning-detection-c2xfq); [drowning-project](https://universe.roboflow.com/drowning-project/drowning-detection-yujmx); [aquasurvai](https://universe.roboflow.com/aquasurvai/drowning-detection-ftspy)
- **Datasets that public GitHub models were trained on:**
  - object-detection-model/drowning-detection-wqiom: 9,984 images; Drowning, Person out of water, Swimming; CC BY 4.0. — [DeclinV README](https://github.com/DeclinV/drowning-detection-yolov8)
  - team-burraq/drowning-detection-main. — [Hasibwajid README](https://github.com/Hasibwajid/Automated-Drowning-Detection-YOLOV8)
  - liptwo-z7hes/drowning-detection-qsuzf. — [Shatha-1 README](https://github.com/Shatha-1/CV-PROJECT-SDAIA)
  - drowningdetection-2zzxz/drowningdetectiontracking. — [triq0 ddt card](https://huggingface.co/triq0/lifeguard-drone-ddt)

### Inferences
- Roboflow-hosted models are "ready to use" only through the API or the `inference` SDK with an API key and network access. That conflicts with this app's offline, on-device TFLite design unless the user retrains on the dataset in their own workspace and downloads those weights (inference).
- Small-dataset projects with very high mAP50 (pool-safety with 58 images, harinis-space with 430) are likely overfit to their own split.

### Gaps
- Could not verify on the pages themselves (403): each project's "trained model" status, model version, last update, class list, or whether the dataset (as opposed to the model) is exportable.
- No independent evaluation of any Roboflow drowning model was found.
- Kaggle Models: the API search for "drowning" returned only one unrelated model, so no Kaggle-hosted drowning weights were found. — [Kaggle models API](https://www.kaggle.com/api/v1/models/list?search=drowning)
- Zenodo and Papers with Code were not searched within the tool budget.

## Classification: ready-to-use vs needs training vs paper-only vs demo; above-water vs underwater

### Takeaway
Ready-to-use drowning detectors with verified weights and above-water or pool views: TangDauBang, Taqiyyfaiz, musabbir-arrafi, Hasibwajid, zseng0912 (above-water file), Mibugi (YOLO11-LiB), tonett/drowningv1 and Bagsangbin (undocumented). The triq0 z5cc and ddt models also qualify but are the user's own. yashpotdar-py is drone or aerial. zseng0912's `underwaterModel.pt` is the only explicitly underwater weight found. Most other repos are code-only, demos, or rule systems on stock COCO weights.

### Cited Findings

| Category | Entries |
|---|---|
| Ready-to-use, above-water or pool | TangDauBang (YOLO11m, 3 classes); Taqiyyfaiz (YOLO11n, normal/drowning); musabbir-arrafi (YOLOv8, classes N/A); Hasibwajid (YOLOv8n); zseng0912 `abovewaterModel.pt`; Mibugi LiB-YOLO (mixed above and underwater); tonett/drowningv1 (YOLOv8m, swimming/drowning); Bagsangbin (YOLOv8s, undocumented) |
| Ready-to-use, aerial or drone | yashpotdar-py (YOLOv8n, ONNX and .pt, 3 classes, MIT) |
| Underwater | zseng0912 `underwaterModel.pt` plus FUnIE-GAN; Nico31415 is underwater Pi-camera code without weights |
| Needs training (code and dataset links, no weights) | DeclinV, Shatha-1, SoaresPedroBit, Raja-Ali-Akhtar, Anushka1510, salamthabet95, Z5cc (YOWOv2 action localizer) |
| Not a drowning detector (classifier or rule system) | randhana (CNN classifier); ORCA (TCN temporal classifier); alishan24456, FranklineMisango, Zagroz901 (stock COCO or pose weights plus rules) |
| Paper with released weights | YOLO11-LiB (Sensors 2025) via Mibugi/Drowning-detection |

Sources: the repo, HF and paper links in the sections above.

### Inferences
- For a Flutter TFLite app, the cleanest third-party candidates to benchmark against the existing models are the standard-head Ultralytics checkpoints, which export directly: TangDauBang, Taqiyyfaiz, tonett, Hasibwajid and musabbir-arrafi. Each should be tested on the user's own held-out pool video, not on its README numbers.

### Gaps
- Camera perspective of the musabbir-arrafi, Hasibwajid and tonett training data is not stated; Roboflow pool sets are typically mixed internet imagery (unverified).

## Overlap with the user's own model and Roboflow datasets

### Takeaway
The user's YOLO11s 640 three-class model (swimming, drowning, out_of_water) appears to be the published `triq0/lifeguard-drone-ddt`. It was trained on Roboflow `drowningdetection-2zzxz/drowningdetectiontracking`. Among third-party models, DeclinV uses the same three-class schema from Roboflow `drowning-detection-wqiom`, but ships no weights. Hasibwajid also used wqiom. TangDauBang's 3-class model may share a similar schema, but its dataset is unnamed.

### Cited Findings
- ddt_v2 lineage: Roboflow DrowningDetectionTracking v1 (2024-03-30), reviewed down to 1,190 train+valid images, with classes swimming, drowning and out_of_water. — [triq0/lifeguard-drone-ddt](https://huggingface.co/triq0/lifeguard-drone-ddt)
- wqiom: Drowning, Person out of water, Swimming; 9,984 images. — [DeclinV README](https://github.com/DeclinV/drowning-detection-yolov8)
- Hasibwajid's model was trained on wqiom, then fine-tuned on team-burraq. — [Hasibwajid README](https://github.com/Hasibwajid/Automated-Drowning-Detection-YOLOV8)
- The z5cc lineage is the Z5cc YouTube dataset, which no other public weights found here use. — [triq0/lifeguard-drone-z5cc](https://huggingface.co/triq0/lifeguard-drone-z5cc); [Z5cc repo](https://github.com/Z5cc/drowning-detection)

### Inferences
- Roboflow drowning projects often re-upload and fork the same internet images. For example, a Universe search shows `yuki-68xu7/drowning-detection-e6kbk-lxylk`, a fork of `zidan-nlsjs/drowning-detection-e6kbk`. So public models trained on wqiom, team-burraq or DrowningDetectionTracking may share images with the user's data, and evaluating them on the user's Roboflow-derived test split could inflate results (inference). — [yuki fork](https://universe.roboflow.com/yuki-68xu7/drowning-detection-e6kbk-lxylk)

### Gaps
- No image-level overlap check was possible without downloading the datasets.
