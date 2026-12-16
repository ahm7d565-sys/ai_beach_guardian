# Public drowning-detection datasets (emphasis: fixed above-water pool cameras), as of Dec 2026

Method note: Roboflow Universe, Figshare, PMC and Springer pages refused automated fetching (HTTP 403 or login redirect). All Roboflow numbers below come from **search-engine snippets of the Roboflow pages** or from **third-party READMEs or papers that cite them**, and are labeled that way. They were not checked against the live pages and should be re-checked in a browser before being quoted. No Kaggle-hosted drowning dataset page came up in any search. Numbers marked "not stated" were absent from every source seen.

## Q1. Roboflow Universe drowning datasets, and duplicate or fork families

### Takeaway
Roboflow Universe has dozens of small community drowning projects (most say they are CC BY 4.0). A handful of larger ones (about 4.5k to 12k images) share the 3-class scheme **Drowning / Person out of water / Swimming**, which is the closest public match to the user's `swimming / drowning / out_of_water` model. These look like one fork/merge family, not independent datasets. The 9,884 vs 9,984 image counts and the shared class spelling point that way, but this is unverified because the pages could not be opened. No project page seen gives perspective, staging, or how the split was made.

### Cited Findings
**3-class sets (drowning / swimming / out-of-water): candidate sources of the user's class set**
- **"Drowning Detection" by workspace "Object detection model"**, universe.roboflow.com/object-detection-model/drowning-detection-wqiom. 9,984 annotated images; classes Drowning, Person out of water, Swimming; CC BY 4.0; credited "Object detection model (2023)"; version and split counts not stated. A YOLOv8n trained 50 epochs on it reports mAP50 0.867 overall (Drowning 0.906, Person out of water 0.859, Swimming 0.837) and mAP50-95 0.516. The README calls the footage underwater and aerial, and its demo uses pool CCTV. All of this comes from a third-party README — [DeclinV/drowning-detection-yolov8 README](https://github.com/DeclinV/drowning-detection-yolov8); dataset page [Roboflow](https://universe.roboflow.com/object-detection-model/drowning-detection-wqiom)
- **"Swimming and Drowning Detection" by workspace "University"**, universe.roboflow.com/university-g3h71/swimming-and-drowning-detection. Classes Drowning, Person out of water, Swimming. A search snippet shows "swimming-and-drowning-detection/1 (12365 images)", while the same page elsewhere says "7295 open source images", so the counts conflict (raw vs augmented version is likely, but not confirmed). Source: search snippet of [Roboflow page](https://universe.roboflow.com/university-g3h71/swimming-and-drowning-detection). A sibling project, "swimming-and-drowning-detection-section2", also exists — [Roboflow](https://universe.roboflow.com/university-g3h71/swimming-and-drowning-detection-section2/dataset/1/download)
- The same University dataset is the evaluation set of a peer-reviewed paper: "Improved Automatic Drowning Detection Approach with YOLOv8", ETASR 14(6):18070–18076, Dec 2024, doi 10.48084/etasr.8834. It reports 90.1% accuracy against 88.5% for YOLOv5 — [ETASR](https://www.etasr.com/index.php/ETASR/article/view/8834). A search summary describes a YOLOv8 paper using "12,365 outdoor images" with swimming, drowning, and person-out-of-water classes. The PDF could not be text-extracted, so the "outdoor" label is unverified — [ETASR PDF](https://etasr.com/index.php/ETASR/article/download/8834/4261/37106)
- A related project named **"drowning-swimming-outofwater" with 9,884 images** is listed on the University page's related-projects panel (search snippet). Owner and URL were not resolved — [Roboflow (snippet)](https://universe.roboflow.com/university-g3h71/swimming-and-drowning-detection)
- **"Drowning Detection Final 3 Classes"** (team-burraq): classes drowning, out-of-water, swimming; CC BY 4.0; 2023; no description; image count not seen — [Roboflow](https://universe.roboflow.com/team-burraq/drowning-detection-final-3-classes). The same team has "Drowning Detection 3 Classes", "CV Drowning Detection" and "Drowning Detect 2" — [Roboflow](https://universe.roboflow.com/team-burraq/drowning-detection-3-classes), [Roboflow](https://universe.roboflow.com/team-burraq/cv-drowning-detection), [Roboflow](https://universe.roboflow.com/team-burraq/drowning-detect-2/dataset/2)
- **"Swimming and Drowning"** (alanoud): 3 classes Drowning, Swimming, out of water; 227 views and 15 downloads per the snippet; image count not seen — [Roboflow](https://universe.roboflow.com/alanoud/swimming-and-drowning-1jtbi)
- **"DrowningDetectionTracking"** (seph-gide0): classes "drowning, Out of Water, swimming"; image count not seen — [Roboflow](https://universe.roboflow.com/seph-gide0/drowningdetectiontracking-guhzb)
- **"Swimming and Drowning Detection"** (datnguyenworkspace, slug suffix `-pu5hs-yndid`): the double random suffix suggests a fork of a fork — [Roboflow](https://universe.roboflow.com/datnguyenworkspace/swimming-and-drowning-detection-pu5hs-yndid)

**2-class and other sets (snippet counts)**
- senior2 "drowning detection": 4,565 images, drowning and swimming — [Roboflow](https://universe.roboflow.com/senior2-yxmvn/drowning-detection-h2fpm)
- A set of about 3,337 images, CC BY 4.0 (owner not resolved in the snippet) — [Roboflow search](https://universe.roboflow.com/search?q=class%3Adrowning)
- A set of 6,277 images, CC BY 4.0 (owner not resolved) — search summary, [Roboflow search](https://universe.roboflow.com/search?q=class%3Adrowning)
- Zidan "drowning detection" (model v8): 855 images, swimming and drowning — [Roboflow](https://universe.roboflow.com/zidan-nlsjs/drowning-detection-e6kbk)
- liptwo "Drowning Detection": 496 images — [Roboflow](https://universe.roboflow.com/liptwo-z7hes/drowning-detection-qsuzf)
- pwnface4 "drowning people": 93 images; another listing has 82 "drowning-swimming" images — [Roboflow](https://universe.roboflow.com/pwnface4-gmail-com/drowning-people)
- pool-safety "Pool Drowning Detection": 58 images; classes headback-handsup, headback-vertical, submerged-handsup, submerged-vertical, Swimming. These are fine-grained drowning postures, close to the Instinctive Drowning Response — [Roboflow](https://universe.roboflow.com/pool-safety/pool-drowning-detection). The same workspace also has "early-drowning-detection", a classification task — [Roboflow](https://universe.roboflow.com/pool-safety/early-drowning-detection/dataset/)
- A pool-safety set with about 34.8k images and classes including "Out of Water", "normal_swimming" and "in_water" appears in one snippet. Owner and URL were not resolved — [Roboflow search](https://universe.roboflow.com/search?q=class%3Aswimming)
- Other drowning projects with no counts seen: hanine "Drowning Dataset" (drowning / not drowning) and its copy `drowning-dataset-diumo`, plus "Drowning testing auto labeling" — [Roboflow](https://universe.roboflow.com/hanine/drowning-dataset), [Roboflow](https://universe.roboflow.com/hanine/drowning-dataset-diumo), [Roboflow](https://universe.roboflow.com/hanine/drowning-testing-auto-labeling). Also: astrocoders (class "Possible-Drowning", 2025) [Roboflow](https://universe.roboflow.com/astrocoders/drowning-detection-nphd4); drowning-7hhhv (drowning and swimming, CC BY 4.0) [Roboflow](https://universe.roboflow.com/drowning-7hhhv/drowning-detection-6dyd9); test-rmit (Drowning and Non-drowning) [Roboflow](https://universe.roboflow.com/test-rmit-drainage-modelling/drowning-detection-qkxke); aquasurvai (public-domain license per snippet) [Roboflow](https://universe.roboflow.com/aquasurvai/drowning-detection-ftspy); uitm-csier "Drowning Isolate DATASET" [Roboflow](https://universe.roboflow.com/uitm-csier/drowning-isolate-dataset); teamx "iSwim" [Roboflow](https://universe.roboflow.com/teamx/iswim); ntu-cpxm9 "Drowning Dataset" [Roboflow](https://universe.roboflow.com/ntu-cpxm9/drowning-93zdg/dataset/1); lifeguarding-project "Lifeguarding w/ Yolov10" [Roboflow](https://universe.roboflow.com/lifeguarding-project/lifeguarding-w-yolov10)
- A 2025 Sensors paper (YOLO11-LiB) built its 2-class (Swimming, Drowning) pool dataset from "Roboflow and open internet resources". It has 2,000 original images augmented to 4,800, split 7:2:1, and does not say whether augmentation came before or after the split. It covers above-water and underwater views (overhead, eye-level, oblique) from surveillance, action and phone cameras. It does not say whether footage is real or staged, states no dataset license, and links code and data at github.com/Mibugi/Drowning-detection — [Sensors 25(17):5552](https://www.mdpi.com/1424-8220/25/17/5552)

### Inferences
- **Most likely source of the user's 3-class model:** the "Drowning / Person out of water / Swimming" family, i.e. object-detection-model/drowning-detection-wqiom (9,984 images) or university-g3h71/swimming-and-drowning-detection (7,295 or 12,365 images). The class name `out_of_water` is probably a rename (Roboflow export, or the user's own label map). team-burraq "Final 3 Classes", alanoud and seph-gide0 also fit, so the source **cannot be pinned to a single project without checking `data.yaml` or the training logs**. The ETASR paper is the only peer-reviewed use of this class set that was found.
- 9,884 ("drowning-swimming-outofwater") and 9,984 (wqiom) are suspiciously close, and both use the same three classes. Treat them, and the University 7,295/12,365 versions, as **one duplicate family** until shown otherwise. The 7,295 vs 12,365 gap is the typical size of a Roboflow 3x augmentation applied to the train split only (unverified).
- Fork-style slugs (`-pu5hs-yndid`, `-diumo`, `section2`) and the many 50–900 image student projects make it likely that the larger sets are merges of the small ones plus internet images. Independent evidence is therefore much thinner than the project count suggests.
- No Roboflow listing seen states the camera perspective, the real vs staged share, or a group-aware split. Assume random image-level splits, which leak near-duplicate video frames between train and test.

### Gaps
- Exact image counts, per-class box counts, versions, augmentation settings and train/valid/test counts for every Roboflow project. The pages return 403 to automated fetches, so a manual browser check is needed.
- Which project is the original upstream of the 3-class family. Thumbnail-level duplicate checks were not possible.
- No Kaggle drowning dataset URL was confirmed. Search summaries mention a Kaggle "infant swimming" set (7,000 images, normal vs drowning) and a 301-image Kaggle indoor-pool swimmer set, but neither URL was verified — [preprints.org swimmer-localisation paper](https://www.preprints.org/manuscript/202402.0446), [ResearchGate infant drowning paper](https://www.researchgate.net/publication/372383973_Automatic_Real-Time_Detection_of_Infant_Drowning_Using_YOLOv5_and_Faster_R-CNN_Models_Based_on_Video_Surveillance)

## Q2. Academic datasets (including underwater) and request-only access

### Takeaway
Few academic drowning datasets are actually downloadable. The Figshare underwater set (5,613 images) is open. The YouTube "Lifeguard" spatio-temporal set ships its labels on GitHub. SwimID (fixed indoor-pool CCTV, the best match for this app) is academic-only behind a signed agreement. Several others are "on request" (Shatnawi 2023, IR-YZ thermal) or have no download found (Hasan 2021 water-behavior set).

### Cited Findings
- **Underwater Drowning Detection Dataset** (Figshare, DOI 10.6084/m9.figshare.29497235, v2, July 2025; authors Alzaabi, Alzaabi, Kohail). 5,613 manually annotated **underwater** images from controlled pools, YOLO format, with "balanced" swimming, struggling and drowning classes. Baseline YOLOv8n mAP@50 97.5%. Source: search summaries (the page returned 403) — [Figshare](https://figshare.com/articles/dataset/Underwater_Drowning_Detection_Dataset/29497235). License not seen.
- Companion paper "Multi-swimmer Drowning Detection Using a Custom Annotated Underwater Dataset and Real-Time AI" (LNCS, 2025/26): **69,512 frames** of normal swimming, struggling and **simulated** drowning; YOLOv8n precision 98.3%; points to the Figshare DOI for the release; not open access — [Zayed Univ. record](https://zuscholars.zu.ac.ae/works/7734), [Springer](https://link.springer.com/chapter/10.1007/978-3-032-10192-1_48)
- **SwimID** ("Detecting Swimming Incidents in Videos: Dataset and Approach"): spatio-temporal benchmark from **fixed CCTV in indoor pools**, with an NVR layout listing channels 1–14. Incidents include struggling, floating and sinking. Dense per-frame boxes, action labels and tracking IDs; annotation file `SwimID-GT.pkl`. Clip, frame and pool counts are not stated, and the page does not say whether footage is real or staged. **Academic research only, commercial use prohibited.** Access requires signing a Release Agreement and emailing it to the maintainer; paper publication status is unclear — [GitHub cv416/SwimID](https://github.com/cv416/SwimID)
- **Hasan et al. 2021, "A Water Behavior Dataset for an Image-Based Drowning Solution"** (IEEE GreenTech/IGESSC 2021): swim, drown and idle classes from **overhead and underwater** cameras. It claims to be the "first public water behavior dataset", but no download link was found — [IEEE Xplore](https://ieeexplore.ieee.org/document/9618700/), [library record](https://opact.sdu.edu.tr/vufind/SummonRecord/FETCH-LOGICAL-i118t-8b68662d70f2944bb432e296083eb5cc6c6f442a709f019e578ca3504059c53a3/Description). A search summary attributes 47 overhead and 44 underwater videos to this dataset (via Shatnawi et al. 2023), unverified — [MDPI Information 14(1):52](https://www.mdpi.com/2078-2489/14/1/52)
- **Shatnawi et al. 2023** (Information 14(1):52): 200 Google-search images (100 drowning, 100 swimming), image-level classes only, 100 train/val split 70/30 plus 100 test; data "available upon request" — [MDPI](https://www.mdpi.com/2078-2489/14/1/52)
- **IR-YZ thermal set** (Sensors 24(11):3321, 2024): 5,736 night thermal images from drone, vessel and shore in natural waters. Its class table lists drowning 1,011 images / 1,021 labels and swimming 2,153 / 3,801, plus person_boat, person_shore, waterhelping, waterplaying, boat and dolphin. Drowning is **staged by expert winter swimmers**. Split 80:20 (4,589 / 1,147). Available on request. The paper itself gives inconsistent totals (5,736 vs 4,186) — [MDPI Sensors](https://www.mdpi.com/1424-8220/24/11/3321)
- **UAV lake set** (arXiv 2604.18088, Apr 2026): 18,518 labeled drone images; classes "prob. ok" and "prob. NOT ok"; 65 volunteers at Lake Partwitz (staged), plus 2,000 synthetic composites of pool swimmers pasted on lake scenes; no public release or license stated — [arXiv/alphaXiv](https://www.alphaxiv.org/abs/2604.18088)
- **Paid set:** "Swimming Posture Judgment … Drowning or swimming" (GitHub lonlonago): 504 images, 292 drowning and 307 swimming boxes, VOC and YOLO formats, **$89 via Stripe**, no license — [GitHub](https://github.com/lonlonago/Dataset-Swimming-Posture-Judgment-Personnel-Inside-Water-Pond-Drowning-Water-or-swimming-Da-06c3c0fa)
- No drowning datasets were found on Zenodo or IEEE DataPort — searches returned none ([search basis](https://figshare.com/articles/dataset/Underwater_Drowning_Detection_Dataset/29497235) only for Figshare).

### Inferences
- The open academic data that is downloadable without a request is mainly **underwater** (Figshare). That is the wrong perspective for an above-water pool camera.
- SwimID is the only dataset found that matches the target deployment (fixed indoor-pool CCTV, tracking IDs, temporal incident labels), and it cannot be used commercially.

### Gaps
- SwimID size, number of pools and cameras, real vs staged share, and split protocol.
- License of the Figshare underwater set (likely CC BY 4.0 as a Figshare default, but not seen).
- Whether Hasan 2021 data is still obtainable.

## Q3. Video datasets with temporal labels (LSTM, TCN or skeleton models)

### Takeaway
Only two usable spatio-temporal drowning video sets were found: the **Z5cc "Lifeguard" YouTube set** (open labels, about 111 clips) and **SwimID** (request-only, academic). Neither gives explicit "onset of distress" timestamps. Their per-frame swim/drown or action labels let onset be derived only roughly. No public pose or skeleton drowning dataset was found.

### Cited Findings
- **Z5cc/drowning-detection "Lifeguard" dataset** (David Nicklaser, 2024, "Drowning Detection via Real-Time Spatio-Temporal Action Localization"): **82 YouTube videos**, mostly from the "Lifeguard Rescue" channel, cut into **111 snippets of about 25 s** at 224×224 and 30 FPS, with about 3 people per snippet. Each person has a hand-drawn box labeled swim or drown in CVAT on every 6th frame, interpolated in between. Labels are in the repo (`dataset_lifeguard/labels`); videos are rebuilt by a script that downloads them from YouTube, or are available from the author on request. Built on YOWOv2 plus ConvLSTM ("2Dseq" variant best). No dataset license (the code is MIT). Per-class counts are not stated — [GitHub Z5cc/drowning-detection](https://github.com/Z5cc/drowning-detection)
- A fork documents the folds: folds 1–9 are the original splits, and **folds 10–14 group snippets by YouTube video ID to reduce train/test leakage** — [GitHub VuongQuocHung fork](https://github.com/VuongQuocHung/Drowing-Dection-System)
- SwimID: dense per-frame action labels and tracking IDs for struggling, floating and sinking — [GitHub cv416/SwimID](https://github.com/cv416/SwimID)
- Skeleton approaches use their own data. A 2026 Chinese paper runs MediaPipe Pose on pool surveillance video and feeds a CNN-LSTM, with no public data found — [Hans Pub SEA 2026](https://pdf.hanspub.org/sea_2691289.pdf). A USQ thesis reports OpenPose-based approaches, citing Hasan 2021 — [USQ thesis](https://sear.unisq.edu.au/52993/2/Proctor_F_Low_Redacted.pdf)

### Inferences
- **Relevant to this app:** its default side-view detector is named `z5cc_s448_final.tflite` (per the project CLAUDE.md), which very likely refers to the Z5cc YouTube "Lifeguard" dataset or repo. If so, that model was trained on mixed-perspective YouTube rescue footage (2 classes) and not on a fixed above-water pool camera.
- For an LSTM or TCN over YOLO tracks, the Z5cc set is the only openly labeled option. It is small (about 111 clips) and has no explicit onset annotation. Onset would have to be taken as the first frame whose label changes from swim to drown.

### Gaps
- No public dataset with explicit distress-onset timestamps was found.
- Swim vs drown frame counts for Z5cc were not stated.
- No public pose or keypoint drowning dataset was found.

## Q4. Real vs staged share, and the realistic drowning:swimming ratio

### Takeaway
Almost all drowning examples in public sets are **staged** (actors, volunteers, winter swimmers, lifeguard training or YouTube rescue demos) or scraped from the internet without provenance. No source quantifies the real-incident share. The published class ratios are near-balanced by design (about 1:1 to 1:2), which is far from the true real-world base rate.

### Cited Findings
- Explicitly staged: the Figshare/LNCS underwater set ("simulated drowning") — [Zayed Univ.](https://zuscholars.zu.ac.ae/works/7734); IR-YZ ("simulated drowning struggles performed by expert winter swimmers") — [Sensors 24:3321](https://www.mdpi.com/1424-8220/24/11/3321); the UAV lake set (65 volunteers) — [arXiv 2604.18088](https://www.alphaxiv.org/abs/2604.18088)
- Internet-scraped, provenance unknown: Shatnawi (Google search) — [MDPI](https://www.mdpi.com/2078-2489/14/1/52); YOLO11-LiB (Roboflow plus internet) — [Sensors 25:5552](https://www.mdpi.com/1424-8220/25/17/5552); Z5cc (YouTube "Lifeguard Rescue" channel; real vs staged not stated) — [GitHub](https://github.com/Z5cc/drowning-detection)
- A paper summary notes that the lack of public drowning data led authors to simulate drowning scenarios themselves — search summary of [Springer J. Supercomputing 2025](https://link.springer.com/article/10.1007/s11227-025-07732-7) (not verified, the page needs a login)
- Stated ratios: Shatnawi 100:100 — [MDPI](https://www.mdpi.com/2078-2489/14/1/52); lonlonago 292:307 boxes — [GitHub](https://github.com/lonlonago/Dataset-Swimming-Posture-Judgment-Personnel-Inside-Water-Pond-Drowning-Water-or-swimming-Da-06c3c0fa); IR-YZ drowning 1,021 vs swimming 3,801 labels (about 1:3.7) — [Sensors](https://www.mdpi.com/1424-8220/24/11/3321); Figshare described as "balanced" — [Figshare](https://figshare.com/articles/dataset/Underwater_Drowning_Detection_Dataset/29497235)

### Inferences
- Models trained on these sets learn "dramatic staged struggling" and will see a near-1:1 prior. Real pool deployments show drowning in a vanishingly small fraction of frames, so expect many false positives unless thresholds and temporal rules are calibrated on real non-incident footage.

### Gaps
- No source gives a measured real vs staged percentage for any Roboflow set.
- Per-class counts for the large Roboflow 3-class family were not seen.

## Q5. Independent test sets from different pools or cameras

### Takeaway
No dataset found ships a test set held out by pool or camera. The nearest is the Z5cc leakage-aware folds grouped by YouTube video ID. SwimID's split protocol is unknown.

### Cited Findings
- Z5cc fork: folds 10–14 group snippets by YouTube video ID — [GitHub fork](https://github.com/VuongQuocHung/Drowing-Dection-System)
- Sensors 2025 YOLO11-LiB uses a 7:2:1 random split with augmentation, and does not say whether it splits before or after augmenting — [Sensors 25:5552](https://www.mdpi.com/1424-8220/25/17/5552)
- IR-YZ uses an 80:20 random split — [Sensors 24:3321](https://www.mdpi.com/1424-8220/24/11/3321)
- The DeclinV README says evaluation on real non-pool aerial footage is still planned, so it has no cross-domain test — [GitHub](https://github.com/DeclinV/drowning-detection-yolov8)

### Inferences
- Published mAP figures on these sets (0.87–0.98) are probably inflated by near-duplicate frames shared between train and test. Users should build a test set from their own pool and camera.

### Gaps
- SwimID split protocol across its 14 NVR channels.

## Q6. Usable for a fixed above-water pool camera vs irrelevant perspectives

### Takeaway
Best fit: **SwimID** (fixed indoor-pool CCTV, academic only). Next, the **Roboflow 3-class family** and **YOLO11-LiB pool set**, which mix above-water views with others (perspective not broken down). Then the **Z5cc YouTube set** (mixed rescue footage). Not relevant for this camera: the Figshare and LNCS underwater sets, IR-YZ (thermal, natural water) and the UAV lake set (drone). The drone sets only fit the app's "Drone" source.

### Cited Findings
| Dataset | Perspective | Real/staged | Annotation | Access / license |
|---|---|---|---|---|
| SwimID — [GitHub](https://github.com/cv416/SwimID) | Fixed indoor-pool CCTV | Not stated | Per-frame boxes, action labels, track IDs | Signed agreement; academic only, no commercial use |
| object-detection-model/drowning-detection-wqiom — [README](https://github.com/DeclinV/drowning-detection-yolov8) | Mixed (pool, ocean, low light; "underwater and aerial") | Not stated | Boxes, 3 classes | Open, CC BY 4.0 (per README) |
| university-g3h71/swimming-and-drowning-detection — [Roboflow](https://universe.roboflow.com/university-g3h71/swimming-and-drowning-detection) | Not stated ("outdoor" per an unverified summary) | Not stated | Boxes, 3 classes | Open; license not seen |
| YOLO11-LiB pool set — [Sensors](https://www.mdpi.com/1424-8220/25/17/5552) | Pool, above-water and underwater | Internet/Roboflow | Boxes, 2 classes | Roboflow and GitHub (Mibugi); license not stated |
| Z5cc Lifeguard — [GitHub](https://github.com/Z5cc/drowning-detection) | YouTube rescue footage, mixed | Not stated | Spatio-temporal boxes, swim/drown | Labels open; videos via YouTube; no license |
| Figshare Underwater — [Figshare](https://figshare.com/articles/dataset/Underwater_Drowning_Detection_Dataset/29497235) | Underwater pool | Simulated | Boxes (YOLO), 3 classes | Open; license not seen |
| IR-YZ — [Sensors](https://www.mdpi.com/1424-8220/24/11/3321) | Thermal; drone, vessel, shore | Staged drowning | Boxes, 8 classes | On request |
| UAV lake — [arXiv](https://www.alphaxiv.org/abs/2604.18088) | Drone over lake | Volunteers plus synthetic | Boxes, 2 classes | Not released |
| Hasan 2021 — [IEEE](https://ieeexplore.ieee.org/document/9618700/) | Overhead and underwater pool | Not stated | Image labels (swim/drown/idle) | "Public" claimed, no link found |
| Shatnawi 2023 — [MDPI](https://www.mdpi.com/2078-2489/14/1/52) | Unknown (Google images) | Unknown | Image-level classes | On request |

### Inferences
- For the app's overhead `ddt_v2` 3-class model, the Roboflow 3-class family is the likely training source. Its mixed perspectives (including beach, ocean and possibly underwater) are a domain mismatch for a fixed above-water pool camera, and fine-tuning on the user's own pool footage is likely needed.
- The `out_of_water` / "Person out of water" class is useful for pool-deck suppression, and only the Roboflow 3-class family provides it.

### Gaps
- Per-dataset perspective breakdown for every Roboflow set (needs a manual thumbnail review).
- Whether the Mibugi GitHub actually hosts the YOLO11-LiB images, and under what license.
