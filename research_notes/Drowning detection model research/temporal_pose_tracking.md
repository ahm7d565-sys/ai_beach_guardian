# Temporal, Pose and Tracking-Based Drowning Detection (state as of Dec 2026)

Labels used throughout: **[paper]** = paper-reported number, **[vendor]** = manufacturer/marketing claim, **[project]** = unreviewed GitHub/hobby project, **[reasoning]** = my own inference, not from a source.

Research budget note: ~17 tool calls. Several sources (ISO 20380 text, ASTM news page, the IEEE systematic review full text) returned 403 or were abstract-only; those are listed as gaps.

## Q1. Behavioral science of drowning: IDR, duration, posture, silence, passive drowning; what is visible from above water

### Takeaway
Active drowning (Pia's Instinctive Drowning Response) is a short (about 20-60 s, possibly up to 60-90 s), silent, upright, vertically bobbing struggle with lateral arm pressing and no waving; after that the person submerges. It is a *temporal* pattern (repeated airway submersion, no forward progress), not a single distinctive frame. Above water you can see the upright posture, head bobbing/low in water, and then disappearance; you cannot see a body motionless at the bottom except through clear water, which is why commercial "bottom" systems use underwater or overhead cameras with a time-on-bottom trigger.

### Cited Findings
- Pia derived the IDR from film footage of real and near drownings (1971 film, 1974 paper); the body stays upright with no supporting kick, arms press laterally down on the water to lift the mouth, and victims cannot call out or wave because the mouth is not above the surface long enough to exhale, inhale and call — [Wikipedia: Instinctive drowning response](https://en.wikipedia.org/wiki/Instinctive_drowning_response); [DAN Alert Diver: What Drowning Really Looks Like](https://dan.org/alert-diver/article/what-drowning-really-looks-like/)
- Head tilted back is listed among IDR signs in the Wikipedia summary — [Wikipedia](https://en.wikipedia.org/wiki/Instinctive_drowning_response). Tipton & Montgomery's review does **not** mention head tilt — [Tipton & Montgomery 2021, Med Leg J](https://pmc.ncbi.nlm.nih.gov/articles/PMC8928428)
- Tipton & Montgomery, "The experience of drowning", Medico-Legal Journal 2021/2022 (DOI 10.1177/00258172211053127): IDR is "the most widely accepted account of visible drowning behaviour"; visible features are no calling/waving, repeatedly submerged airway, upright body, horizontal arm movements just under the water; Pia concluded people can struggle on the surface "from 20 to 60 s" before submersion — [PMC8928428](https://pmc.ncbi.nlm.nih.gov/articles/PMC8928428)
- Same review: the transition from swimming to struggling is "subtle and often not detected"; in cold water swim failure makes the person more upright and swimming turns into treading water with alternating submersion; Carballo-Fazanes et al. observed high-frequency resurfacing and backward "water milling"; in 4 videos where it was measured, visible above-water drowning behaviour lasted 76-96 s and all persons drowned within 2 min; surface struggle "unlikely to last much longer than 60 to 90 s" — [PMC8928428](https://pmc.ncbi.nlm.nih.gov/articles/PMC8928428)
- Same review: average time to unconsciousness for a struggling person in cold water estimated at ~75 s (modelling + animal data; dogs stopped struggling at an average of 71 s) — [PMC8928428](https://pmc.ncbi.nlm.nih.gov/articles/PMC8928428)
- Onlookers often mistake the IDR for playing in the water — [Wikipedia](https://en.wikipedia.org/wiki/Instinctive_drowning_response)
- Lifeguard guidance quoted in industry material: if a person in distress is identified within 10 s and can be removed and resuscitated within 20 s, they have a good chance of avoiding long-term effects (industry guide, not primary research) — [thewirh.com blog](https://www.thewirh.com/blog/dds-how-do-they-work)

### Inferences
- [reasoning] Visible from a fixed above-water side/elevated camera: upright torso, head low/tilted, high-frequency head bobbing (resurfacing), lack of horizontal displacement, arms near surface, then disappearance. Not reliably visible: underwater leg action (no kick), face expression ("glassy eyes") at distance, a body on the bottom in turbid/glary water, and anything under surface glare.
- [reasoning] Passive/silent drowning (sudden submersion after a medical event, shallow-water blackout, a child slipping under) may have **no** surface IDR phase at all, so a visual-behaviour classifier can never be the only line of defence; a submersion/disappearance timer is the only above-water signal for it. This justifies the user's Rule 3 (disappearance timer) as the primary alarm.
- [reasoning] Because IDR lasts ~20-90 s, a temporal model with a 2-5 s window still has time to fire well inside the struggle; there is no need for single-frame instant decisions.

### Gaps
- Pia's original 1974 paper was not fetched; the 20-60 s figure is an estimate from a small set of films, not a measured population constant (Tipton & Montgomery present it as Pia's conclusion).
- No reliable source found quantifying what fraction of pool drownings are "passive" (no surface struggle) vs IDR. WHO and USCG/Vittone primary pages were not fetched.

## Q2. Papers (2020-2026) using pose/skeleton or temporal models for drowning

### Takeaway
The peer-reviewed field is dominated by single-frame detectors on small private datasets; true temporal/skeleton work is rare, small-scale, and almost never reports detection latency. I found **no** peer-reviewed ST-GCN, PoseC3D, SlowFast, X3D or VideoMAE drowning paper with public weights. The best-documented "pose + tracking + temporal window" pipelines are GitHub projects, not validated studies.

### Cited Findings
- JMIR Rehabil Assist Technol 2026 systematic review (30 studies, 2019-2025): field "dominated by frame-based detection approaches" with "comparatively limited exploration of temporal modeling"; all studies used private datasets, no public benchmarks; 80% (24/30) did not state whether data were real, simulated or synthetic; only 16.7% (5/30) reported real-world data; 43.3% did not report sample size (reported sizes 17-8572 images); accuracy reported in 56.7% (mean 90.9%, range 72.17-100%); precision in 36.7% (73.91-98%); recall in 33.3%; **latency reported in only 1/30 (3.3%)**; real-time claimed in 46.7% but real-time + real-world validation in only 1/30; **no cross-dataset evaluation**; pose-based methods: 2 studies, accuracy 89.4-95% — [PMC13730513](https://pmc.ncbi.nlm.nih.gov/articles/PMC13730513/) / [JMIR](https://rehab.jmir.org/2026/1/e100939). Note: the fetch flagged some citation numbers in the review that appear mismatched to its reference list.
- Same review: temporal/spatiotemporal methods are limited by compute complexity, no standardized metrics, limited validation on continuous video, insufficient latency reporting; recommends public benchmarks, reporting precision/recall/F1/false-alarm rate/latency, and staged pilots under lifeguard oversight — [PMC13730513](https://pmc.ncbi.nlm.nih.gov/articles/PMC13730513/)
- IEEE systematic review of deep learning for drowning detection: 25 peer-reviewed studies (2021-2025) from 243 records; literature fragmented across architectures, datasets and evaluation strategies (abstract only) — [IEEE 11519744](https://ieeexplore.ieee.org/abstract/document/11519744/)
- Zhang, Chen, Shi, "A Pool Drowning Detection Model Based on Improved YOLO", Sensors 2025 [paper]: YOLO11-LiB (YOLO11n-based), 2,000 images (Roboflow + internet) augmented to 4,800, above- and underwater, classes Swimming/Drowning, 7:2:1 split; DmAP50 94.1%, SmAP50 85.6%, P 88.4%, R 89.7%, 80.5 FPS; code/data stated public at GitHub Mibugi/Drowning-detection (not verified by me); authors state YOLO-based systems "fundamentally cannot capture temporal features inherent in continuous dynamic processes" and name temporal modeling/tracking as future work — [MDPI Sensors 25(17):5552](https://www.mdpi.com/1424-8220/25/17/5552)
- Same paper cites Gao et al.: a YOLOv8-POSE system detecting keypoint changes, relying on continuous pose sequences, with response delay up to 1.2 s for sudden drowning; and suggests (does not apply) ST-GCNs — [MDPI Sensors 25(17):5552](https://www.mdpi.com/1424-8220/25/17/5552)
- IEEE 2025 "Drowning Detection Based on YOLOv8-Pose and Human Pose Estimation": extracts YOLOv8-Pose keypoints, normalizes them into keypoint distance vectors and compares to drowning-posture templates by cosine similarity (template matching, not a learned temporal model; metrics not retrieved) — [IEEE 10893825](https://ieeexplore.ieee.org/abstract/document/10893825/)
- Earlier pose work summarized in a USQ thesis: Handalage et al. used YOLOv3 + OpenPose + CNN; another cited work used a shallow RNN to recognize drowning actions; Hasan et al. (2021) found pose estimation the most effective among compared methods — [USQ thesis (Proctor)](https://sear.unisq.edu.au/52993/2/Proctor_F_Low_Redacted.pdf)
- "Drowning Detection System" (ResearchGate): HRNet keypoints, classes normal/idle/drowning; claims pose beat scene classification — [ResearchGate 376683227](https://www.researchgate.net/publication/376683227_Drowning_Detection_System)
- YOLO + DeepSORT on Jetson Nano (2021-era), tracking but not pose — [ResearchGate 357762491](https://www.researchgate.net/publication/357762491_Computer_Vision_Enabled_Drowning_Detection_System); a USPTO patent describes DeepSORT trajectories plus pose/behavior recognition for pool anti-drowning — [USPTO 11756306](https://image-ppubs.uspto.gov/dirsearch-public/print/downloadPdf/11756306)
- [project] AquaGuard: YOLO26-pose + ByteTrack, 90-frame (~3 s) per-track COCO-17 keypoint buffer, 14 biomechanical features (top: wrists above shoulders, body angle, vertical posture), Random Forest (normal/distress/drowning); alert requires danger label to persist 2 s (drowning) / 3 s (distress), 30 s cooldown; 295 windows from 19 videos; **grouped 4-fold CV by video**; drowning P 0.94 / R 0.61, distress P 0.81 / R 0.98, normal P 0.90 / R 0.88, accuracy 84%; danger-vs-normal 260/263 windows flagged; side-on camera only (overhead inverts body angle); only 4 normal videos so false-alarm rate is least reliable; self-described "portfolio prototype, not a certified safety device" — [GitHub 25ethank/aquaguard](https://github.com/25ethank/aquaguard)
- [project] Hydro-Knight: YOLO11-pose + SAHI tiling + ByteTrack, per-swimmer keypoint time series scored by a TCN autoencoder (anomaly detection); tiling raised detections from ~13 to ~50 swimmers/frame on a crowded clip; median track length still ~1 s — [GitHub nickpearlstone/Hydro-Knight](https://github.com/nickpearlstone/Hydro-Knight)
- [project] Lifeguard Drone: YOLO11s-pose on ByteTrack crops; source dataset has no keypoint labels — [Hugging Face triq0/lifeguard-drone-pose](https://huggingface.co/triq0/lifeguard-drone-pose)
- Closest non-drowning analog for skeleton GCNs: three-stream spatial-temporal GCN fall detection — [arXiv 2408.12211](https://arxiv.org/pdf/2408.12211)

### Inferences
- [reasoning] The literature cannot currently answer "how many seconds earlier does a temporal model detect drowning than a single-frame detector": latency is reported in 1/30 studies and none compare on a common benchmark. Any claim of earlier detection is reasoning from the behaviour (IDR is temporal) plus small projects, not measured evidence.
- [reasoning] Reported 90%+ accuracies are mostly per-image on random splits of internet/Roboflow images with likely near-duplicate leakage; they should not be read as per-incident recall or per-hour false-alarm rates. AquaGuard's grouped-by-video CV is the right protocol and shows the drop (drowning recall 0.61) that appears when leakage is removed.
- [reasoning] Short track length (Hydro-Knight median ~1 s) is the practical bottleneck for any temporal model: a 3 s window classifier is useless if tracks fragment every second. Tracking stability matters more than classifier choice.

### Gaps
- No verified ST-GCN / PoseC3D / CNN-LSTM / transformer / VideoMAE drowning paper with dataset, latency and public weights was found. The IEEE systematic review full text (which may list some) was not accessible.
- Metrics for Gao et al. YOLOv8-POSE and the IEEE YOLOv8-Pose template paper were not retrieved.
- Mibugi/Drowning-detection repo contents were not verified.

## Q3. How commercial pool drowning systems work and what they claim

### Takeaway
Two families: (1) **bottom/submersion detectors** (Poseidon, AngelEye, SwimEye, Coral Manta) that alarm when a body is submerged/motionless for roughly 10-15 s (claims range 5-20 s); (2) **overhead surface-behaviour systems** (Lynxight) that claim to flag distress/IDR before full submersion. All timing and accuracy figures found are vendor or press claims; I found no independent field validation. The relevant international standard is ISO 20380:2017 / EN ISO 20380 (computer-vision drowning detection), not EN 15288; a separate draft (ISO/DIS 20288) addresses pre-drowning behaviour recognition.

### Cited Findings
- [vendor] Poseidon: alarm and location when a person is motionless on the bottom for at least 10 s; pool monitored from above down to 2.5 m, underwater cameras added for deeper pools — [poseidon-tech.com](https://poseidon-tech.com/). Another vendor page says 10-15 s; 2001 press described >10-15 s trigger — [Baltimore Sun 2001](https://www.baltimoresun.com/2001/10/08/electronic-lifeguard-watches-pools/); [Premier Aquatics](https://premieraquatics.com/news/view/poseidon)
- [vendor/press] Coral Manta (residential, underwater camera): alerts if a person's head stays below the surface >15 s; CEO: alert within 15 s; requires clear water and direct line of sight of the entire pool — [Fox6](https://www.fox6now.com/news/high-tech-pool-protector-uses-ai-to-prevent-drownings); [Pool & Spa News](https://www.poolspanews.com/?p=24719); [PRWeb](https://www.prweb.com/releases/Coral_Detection_Systems_Unveils_the_First_and_Only_Drowning_Detection_for_Residential_Swimming_Pools/prweb16197955.htm)
- [vendor/press] SwimEye (underwater cameras): 5-20 s to detect a person lying on the bottom, compared with ~1 min 14 s for a lifeguard per unverified "international tests" — [Matrox case study](https://imaging.matrox.com/en/media/case-studies/tools-pools)
- [vendor] Lynxight: off-the-shelf overhead cameras, "covers every tile of the water from at least two angles", flags early distress/IDR before full submersion, alerts to smartwatch with snapshot and location, averages 2-3 alerts per pool per day, claims up to 6x faster lifeguard response; characterizes underwater systems (incl. AngelEye) as acting once a swimmer is fully submerged and motionless; ISO 27001 (information security) is the only certification it cites — [Lynxight: AngelEye vs overhead camera AI](https://www.lynxight.com/content/angeleye-vs-overhead-camera-ai-honest-trade-offs-for-buyers); [Lynxight blog](https://lynxight.com/blog/cameras-vs-wearables-what-can-keep-us-safe-in-pools)
- EU-funded (CORDIS) project goal for Lynxight: alert within the first critical 20 s of a drowning event — [CORDIS 418293](https://cordis.europa.eu/article/id/418293-machine-vision-and-analytics-suite-boosts-safety-standards-and-prevents-drowning)
- Royal Life Saving Australia partnership; Lynxight operational at Gould Adams Park Aquatic Centre, Queensland — [RLSSA](https://www.royallifesaving.com.au/about/news-and-updates/news/2024/dec/royal-life-saving-australia-champions-ai-aquatic-safety-technology-with-lynxight)
- ISO 20380:2017 specifies minimum operational, performance and safety requirements and test methods for computer-vision systems detecting drowning accidents in public pools; adopted unchanged as EN ISO 20380:2017; EN 15288-2 appears only as a related standard — [standards.iteh.ai EN ISO 20380](https://standards.iteh.ai/catalog/standards/cen/4c9a8675-138b-4519-8a1e-ba619d27970e/en-iso-20380-2017); [BSI listing](https://knowledge.bsigroup.com/products/public-swimming-pools-computer-vision-systems-for-the-detection-of-drowning-accidents-in-swimming-pools-safety-requirements-and-test-methods)
- ISO/DIS 20288 draft contains a section on recognition of pre-drowning behaviours by a technical system — [ELOT draft 13927](https://standardsdevelopment.elot.gr/drafts/13927)
- Lynxight states a drowning-prevention protocol for computer-vision pool systems is under development (not a certification) — [Lynxight](https://www.lynxight.com/content/angeleye-vs-overhead-camera-ai-honest-trade-offs-for-buyers)

### Inferences
- [reasoning] Commercial systems that make life-safety claims rely on a **simple, robust temporal rule** (submerged/motionless for N seconds), not on a learned "drowning" class. The user's disappearance timer is the above-water analog of this, and 6 s is more aggressive than the 10-15 s industry claims; that buys earlier alerts at the cost of more false alarms from intentional underwater swimming, duck-dives and handstands.
- [reasoning] Surface-behaviour detection (Lynxight style) is the only way to beat the submersion timer, and vendors present it as an early warning to a human, not as an autonomous alarm. This matches the user's design choice that Rule 1 is warning-only.

### Gaps
- Sightbit (beach/open-water) and AngelEye own specifications were not retrieved; AngelEye details are only as described by a competitor (Lynxight).
- ISO 20380 test conditions (mannequin, depth, required detection time) could not be read (ISO page 403). No vendor certification certificate was verified; "EN 15288 certified" claims could not be confirmed.
- No independent accuracy/false-alarm study of any commercial system was found.

## Q4. Pose estimation on partially submerged swimmers

### Takeaway
Off-the-shelf COCO pose models are unreliable in water: lower-body keypoints are mostly invisible or noisy, partially submerged people are missed, and splashes produce phantom people. Head, shoulders and wrists near the surface are the usable keypoints from an above-water camera. Pose is useful only as confidence-gated features (verticality, head height vs shoulders, wrist height, bob frequency), and works best from a roughly side-on view.

### Cited Findings
- [project] AquaGuard: submerged ankles produce noisy keypoints so leg features are confidence-gated; COCO-trained detectors miss partially submerged people and hallucinate figures in splashes, causing track churn; mitigated with box plausibility filtering, minimum track age and tuned ByteTrack thresholds; author names fine-tuning pose on pool footage as "the real fix"; body-angle features break under overhead views — [GitHub 25ethank/aquaguard](https://github.com/25ethank/aquaguard)
- [project] Hydro-Knight: needed SAHI tiling to raise detections from ~13 to ~50 swimmers/frame in a crowded pool; median track ~1 s — [GitHub nickpearlstone/Hydro-Knight](https://github.com/nickpearlstone/Hydro-Knight)
- [paper] SwimmerNET (underwater 2D swimmer pose): existing pose estimators are not effective at recognizing swimmer poses underwater, and no annotated public datasets of people underwater existed — [PMC9966167](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC9966167/)
- [paper] Cao & Yan, "Pose estimation for swimmers in video surveillance" (Multimedia Tools and Applications 2024): HRNet-based 14-keypoint swimmer pose model and annotated swimmer keypoint dataset; drowning detection named as an application, not evaluated — [Springer](https://link.springer.com/article/10.1007/s11042-023-16618-w); [author PDF](https://cerv.aut.ac.nz/wp-content/uploads/2023/08/springer_XCAO.pdf)
- [paper] Surface/underwater pose recognition via temporal 3D point clouds (non-RGB sensing alternative) — [PMC10762224](https://pmc.ncbi.nlm.nih.gov/articles/PMC10762224/)

### Inferences
- [reasoning] ST-GCN / PoseC3D assume a mostly complete 17-joint skeleton; with legs and often hips missing, the graph is degenerate. A reduced upper-body skeleton (nose, eyes, ears, shoulders, elbows, wrists) or hand-crafted features are more appropriate.
- [reasoning] For the user's app, keeping pose **display-only** is defensible today; promoting it to an alert input requires (a) fine-tuning on their own pool footage and (b) grouped-by-video validation. Using pose only to raise a *warning* (never an alarm) is a low-risk middle step.
- [reasoning] The user's overhead `ddt_v2` mode should not use body-angle pose features at all (AquaGuard reports overhead inverts/breaks them).

### Gaps
- No quantitative keypoint accuracy (PCK/OKS) numbers for above-water views of partially submerged swimmers were found. RTMPose and MediaPipe in-water evaluations were not found.

## Q5. Can a single-frame detector reliably detect drowning? Failure modes

### Takeaway
No. The evidence (behavioural science, both systematic reviews, the authors of a 2025 YOLO11 drowning paper, and grouped-CV project results) says a single frame is ambiguous: IDR-like poses occur in treading water, play, diving entries and handstands, and the defining features (repeated submersion, no progress, duration) are temporal. A single-frame detector is a useful *per-frame evidence source* to feed tracking and temporal rules, not a decision maker.

### Cited Findings
- Sensors 2025 authors: YOLO-based single-frame systems "fundamentally cannot capture temporal features" of drowning — [MDPI Sensors 25(17):5552](https://www.mdpi.com/1424-8220/25/17/5552)
- Label ambiguity in that paper's own class definitions: "imminent drowning" cues (vertical posture, slapping arms, tilted head) can also appear in play, diving or treading water; no rule for borderline cases; no annotation protocol or inter-annotator agreement; unclear whether the split preceded augmentation (possible leakage) — [MDPI Sensors 25(17):5552](https://www.mdpi.com/1424-8220/25/17/5552) (analysis of the paper's methods)
- IDR is easily mistaken for playing — [Wikipedia](https://en.wikipedia.org/wiki/Instinctive_drowning_response); transition from swimming to struggling is "subtle and often not detected"; struggling can look like treading water with alternating submersion — [PMC8928428](https://pmc.ncbi.nlm.nih.gov/articles/PMC8928428)
- [project] Even with a 3 s temporal window, drowning vs distress is the dominant confusion (35/98 drowning windows predicted as distress) — [GitHub aquaguard](https://github.com/25ethank/aquaguard)
- Reviews: no cross-dataset evaluation, mostly private/internet images, latency almost never reported — [PMC13730513](https://pmc.ncbi.nlm.nih.gov/articles/PMC13730513/)

### Inferences
- [reasoning] Main failure modes to expect in the user's z5cc/ddt_v2 detectors: (1) splashing/playing children flagged as drowning (false positives); (2) treading water, resting vertically, bobbing at the deep end (false positives); (3) diving entries and handstands (brief vertical/inverted bodies, then disappearance -> also trips the submersion timer); (4) passive drowning with no struggle (false negative for the detector, caught only by the timer); (5) glare/refraction causing missed detections and track loss (false MISSING); (6) domain shift from internet images to the user's own pool and camera height.
- [reasoning] Per-frame flicker is expected; the user's 2 s rolling average already turns the detector into a temporal evidence signal, which is the literature-consistent use.

### Gaps
- No published per-hour false-alarm rate for any single-frame drowning detector on continuous real pool video was found.

## Q6. Recommended practical pipeline, compute cost, and evaluation of the user's current design

### Takeaway
The most practical temporal architecture for a fixed above-water pool camera, with data trained on an RTX 4050 6 GB and deployed on a phone, is **detector + robust tracker + per-track feature sequences -> lightweight temporal classifier (small 1D-TCN or GRU, or gradient-boosted trees on windowed features) -> rule-based alarm logic**. Heavy video models (SlowFast, X3D, VideoMAE) and full-skeleton GCNs are not justified: there is no public drowning video dataset, skeletons are incomplete in water, and the safety-critical alarm should remain a transparent rule (submersion/stationary timers) as commercial systems do. The user's current design already matches this structure; the main improvements are tracking robustness, timer calibration, and adding a learned per-track temporal warning score validated by grouped-by-video splits.

### Cited Findings
- Commercial alarms are timer rules on submersion/motionlessness: Poseidon >=10 s motionless on bottom, Coral Manta >15 s head under, SwimEye 5-20 s [vendor] — [poseidon-tech.com](https://poseidon-tech.com/); [Fox6](https://www.fox6now.com/news/high-tech-pool-protector-uses-ai-to-prevent-drownings); [Matrox](https://imaging.matrox.com/en/media/case-studies/tools-pools)
- Surface early-warning is positioned as lifeguard assist with ~2-3 alerts/pool/day [vendor] — [Lynxight](https://www.lynxight.com/content/angeleye-vs-overhead-camera-ai-honest-trade-offs-for-buyers)
- Per-track ~3 s keypoint window + interpretable features + persistence requirement (2-3 s) + cooldown is a workable pattern; grouped-by-video CV is necessary because overlapping windows leak [project] — [GitHub aquaguard](https://github.com/25ethank/aquaguard)
- TCN autoencoder (anomaly detection) over per-track pose/velocity is an alternative when labelled drowning data is scarce, but track fragmentation (median ~1 s) limits it [project] — [GitHub Hydro-Knight](https://github.com/nickpearlstone/Hydro-Knight)
- Reviews call for reporting precision, recall, F1, false-alarm rate and latency, and staged pilots with lifeguard oversight — [PMC13730513](https://pmc.ncbi.nlm.nih.gov/articles/PMC13730513/)

### Inferences
All points below are **[reasoning]** unless a source is given.

**Evaluation of the user's current design against the literature**
- Detector as evidence + ByteTrack-style tracker + temporal rules + pose display-only: consistent with what the evidence supports; it avoids the single-frame trap the reviews criticize.
- Rule 1 (2 s rolling drowning-confidence average, warning only, from track age 1.9 s): sensible as a warning. 2 s is short relative to the 20-90 s IDR; a longer secondary window (e.g., 5-10 s fraction-of-time-above-threshold) would reduce splash/play false warnings while still firing early in an IDR. Keep it warning-only (matches Lynxight's lifeguard-assist positioning and the detector's label ambiguity).
- Rule 3 (interior disappearance > 6 s -> alarm, border excluded, Rule 2 re-appearance cancel): this is the literature-consistent primary alarm and the only above-water signal for passive drowning. 6 s is earlier than vendor 10-15 s triggers; expect false alarms from intentional underwater swimming, duck dives and track loss due to glare. Options: keep 6 s as default for a home/child pool, but log false alarms; consider making the timer depend on whether a drowning/IDR warning preceded the disappearance (e.g., 4 s after a warning, 10 s without) — this is my proposal, not a published rule.
- Track-loss vs true submersion is the key risk: Hydro-Knight and AquaGuard both report track churn in water. ByteTrack's low-score association (the user's 0.10 sustain threshold) is the right tool; additionally consider BoT-SORT-style camera-motion compensation only if the camera moves (fixed camera: not needed), and a re-ID-free "re-appearance within 2.5 x box size" rule (already Rule 2).
- Stationary > 8 s -> alarm: catches face-down floating (passive drowning visible at surface) but will also fire on people resting at the wall, sitting on steps, or floating on their back. The border exclusion helps; additionally consider excluding tracks whose box is above the waterline in the zone (standing in shallow end) or requiring low head-height/face-down cues before alarm.
- Pose display-only: keep for alarms. Next step is to log pose-derived features (torso verticality, head-above-shoulder height, wrist height, vertical bob frequency with a hysteresis threshold like AquaGuard's 15%-of-torso rule) per track and use them only to raise or extend a warning after validation. Do not use body-angle features in overhead (drone/ddt_v2) mode.

**Recommended pipeline (practical, fixed above-water camera)**
1. Detector (existing YOLO11 z5cc) at the current confidence 0.10 internal; tracker ByteTrack with low-score association (existing). DeepSORT/BoT-SORT re-ID adds compute with little benefit for swimmers whose appearance is mostly water and heads.
2. Per-track feature vector each frame: class probabilities (swim/drown), box cx/cy/w/h normalized by box size, vertical velocity, head-point oscillation, visibility flag (detected/low-score/lost), distance to zone border, and optional upper-body keypoints when pose confidence is high.
3. Temporal model over 2-5 s windows (e.g., 60-150 frames at 30 fps, or subsample to 10 Hz): a 2-4 layer 1D-TCN or 1-layer GRU with ~10^4-10^5 parameters, or a gradient-boosted tree on window statistics as a baseline. Output a per-track distress score used for WARNING only.
4. Alarm logic stays rule-based (submersion timer, stationary timer), optionally shortened when preceded by a high distress score.
5. Validation: label whole clips from the user's own camera(s), split by video/session/day, report per-event recall, time-to-alert from event onset, and false alarms per pool-hour.

**Compute cost (estimates, not measured)**
- Tiny TCN/GRU on per-track features: negligible (well under 1 ms per track on phone CPU; trains in minutes on an RTX 4050). Easily convertible to TFLite for the Flutter app.
- Upper-body skeleton models (ST-GCN / CTR-GCN on ~11 joints): small (~1-3 M params), trainable on 6 GB, but require reliable keypoints which water does not provide; second priority.
- PoseC3D, SlowFast, X3D, VideoMAE: clip-based 3D/ViT video models; fine-tuning VideoMAE-B at 16x224x224 on 6 GB VRAM would need small batches, mixed precision and gradient checkpointing; inference per person-crop clip on a phone is impractical in real time with several swimmers. More importantly, they need thousands of labelled clips that do not exist publicly. Not recommended for this project now.
- Pose model (yolo11s_pose at 320) every 2nd frame is the main extra cost already present; running pose only on tracks in a warning state would reduce cost.

### Gaps
- No paper directly compares TCN vs GRU vs ST-GCN vs VideoMAE on drowning data; the architecture recommendation is reasoning from data scarcity, pose unreliability and deployment constraints.
- Compute figures above are my estimates; I did not fetch benchmark numbers for ByteTrack, BoT-SORT, RTMPose, MediaPipe, ST-GCN, PoseC3D, SlowFast, X3D or VideoMAE in this session.
- No published evidence quantifies false-alarm rates of a 6 s vs 10 s above-water disappearance timer.
