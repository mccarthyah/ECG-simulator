# ECG data sources — commercial-use review

**Requirement:** the ECG data we use must be usable in a commercial product.

This document is the allowlist. If a dataset is not listed here with a licence
that permits commercial use, it does not go into this repository or the web
build. Everything listed is Open Access (no credentialing, no fee) and allows
commercial use **with attribution**. Strictly public-domain (CC0) large 12-lead
ECG corpora do not exist; CC BY 4.0 and ODC-By 1.0 are the practical equivalents.

Last reviewed: 2026-12-08 (licence texts fetched from the licence pages linked below).

## Allowlist

| Dataset | Records | Leads / length / rate | Licence (SPDX) | Commercial use | Attribution requirement |
| --- | --- | --- | --- | --- | --- |
| **PTB-XL** (v1.0.3) — [physionet.org/content/ptb-xl/1.0.3/](https://physionet.org/content/ptb-xl/1.0.3/) | 21,799 ECGs, 18,869 patients | 12-lead · 10 s · 500 Hz (100 Hz version included) | CC BY 4.0 | ✔ Yes | Credit authors + link + licence notice; mark changes |
| **PTB-XL+** (v1.0.1) — [physionet.org/content/ptb-xl-plus/1.0.1/](https://physionet.org/content/ptb-xl-plus/1.0.1/) | same cohort, feature/median-beat supplement | derived features; not needed for waveforms | CC BY 4.0 | ✔ Yes | Same as PTB-XL |
| **PTB Diagnostic ECG (ptbdb)** (v1.0.0) — [physionet.org/content/ptbdb/1.0.0/](https://physionet.org/content/ptbdb/1.0.0/) | 549 records, 290 patients (148 MI, 18 cardiomyopathy/HF, 15 BBB, 14 dysrhythmia, 52 controls) | 15 leads (12 + Frank vx vy vz) · 32–120 s · 1 kHz | ODC-By 1.0 | ✔ Yes | Retain attribution + ODC-By notice; keep per-record provenance |
| **Chapman–Shaoxing/Ningbo (`ecg-arrhythmia`)** (v1.0.0) — [physionet.org/content/ecg-arrhythmia/1.0.0/](https://physionet.org/content/ecg-arrhythmia/1.0.0/) | 45,152 patients | 12-lead · 10 s · 500 Hz | CC BY 4.0 | ✔ Yes | Credit authors + link + licence notice; mark changes |
| **PhysioNet/CinC Challenge 2020** (v1.0.2) — [physionet.org/content/challenge-2020/1.0.2/](https://physionet.org/content/challenge-2020/1.0.2/) | ~43k public records (CPSC 2018, INCART, Georgia, PTB, PTB-XL) | 12-lead · 6–60 s · variable rate | CC BY 4.0 | ✔ Yes | Credit Challenge organisers + per-source citations |
| **MIT-BIH Arrhythmia** (v1.0.0) — [physionet.org/content/mitdb/1.0.0/](https://physionet.org/content/mitdb/1.0.0/) | 48 × ~30 min excerpts, 47 patients | 2 leads (MLII + V1..V5) · 360 Hz | ODC-By 1.0 | ✔ Yes | Retain attribution + ODC-By notice |

### Why these licences work commercially

- **CC BY 4.0**, §2(a)(1): the licence grants everyone the right to use, share and adapt the material *for any purpose, including commercially*, provided you give attribution, link the licence, and indicate if you changed anything. No share-alike obligation.
  - Licence text: <https://creativecommons.org/licenses/by/4.0/legalcode>
- **ODC-By 1.0**, §3.1: grants a worldwide, royalty-free, non-exclusive right to use the database, explicitly including commercial use; §4 requires attribution (name, version, licence, link). No share-alike obligation.
  - Licence text: <https://opendatacommons.org/licenses/by/1.0/>

## Not allowed (do not bundle or ship)

| Dataset | Why not |
| --- | --- |
| **MIMIC-IV-ECG** (~800k records) — [physionet.org/content/mimic-iv-ecg/](https://physionet.org/content/mimic-iv-ecg/) | PhysioNet Credentialed Health Data License; requires signed DUA and credentialed access; redistribution obligations are not compatible with shipping data inside a web app. |
| **Georgia 12-lead ECG Challenge** standalone | Only distributed within CinC Challenge 2020 (covered above); do not pull from third-party re-uploads with unclear provenance. |
| Any GitHub/Kaggle "mirror" of the above | The mirror's licence says nothing about the PhysioNet licence. Download from PhysioNet only, and keep the upstream URLs + DOIs in the provenance files the build tool writes. |
| PhysioNet datasets with a *custom* or *NC* licence | Out of scope until individually reviewed here. |
| Journal supplementary figures / images of ECGs | Not waveform data; all-rights-reserved by default. |

## What we ship, and how

The app bundles **only a small curated set of 10-second excerpts** produced by
[`tools/build_ecg_examples.py`](../tools/build_ecg_examples.py) from the allowlist.
Raw corpora stay out of the repository and out of the web build (they are
multi-GB).

Per-record provenance (kept in the generated `index.json`):

- source dataset + version + DOI,
- original record id,
- diagnosis statements (PTB-XL SCP labels / SNOMED CT) and age/sex if present,
- licence and the attribution string to display.

Displayed credit (web UI footer / About panel, and here):

> Example ECGs from the PTB-XL dataset (Wagner et al., Scientific Data 7, 154, 2020; v1.0.3),
> CC BY 4.0, https://physionet.org/content/ptb-xl/1.0.3/.
> Full attribution list: docs/DATA-SOURCES.md.
> ⚕️ Education only — not a medical device.

ODC-By attribution for the ptbdb examples (if used):

> Example ECGs from the PTB Diagnostic ECG Database (Goldberger et al., Circulation 101(23):e215–e220, 2000; v1.0.0),
> ODC-By 1.0, https://physionet.org/content/ptbdb/1.0.0/.

## Regenerating the examples (CI or any networked machine)

Generation runs in CI (the coding sandbox could not reach physionet.org):
`.github/workflows/generate-examples.yml` installs `wfdb`/`pandas`, runs
[`tools/build_ecg_examples.py`](../tools/build_ecg_examples.py), uploads the
result as a workflow artifact, and commits it back to its own branch (never
`main`). Manual dispatch is available for refreshes. Locally:

```bash
pip install wfdb pandas
python3 tools/build_ecg_examples.py            # writes assets/data/ecg_examples/
```

The tool:

1. reads `ptbxl_database.csv` and `scp_statements.csv` from PhysioNet,
2. selects clear single-purpose teaching cases (abnormal superclasses
   MI / STTC / CD / HYP plus a NORM control group) with high classifier
   likelihood, capped so the total stays well under ~2 MB,
3. downloads the 100 Hz waveforms (1,000 samples/lead), quantises to int16 µV,
   writes `signals.bin` + `index.json` with full provenance,
4. **refuses any source not on the allowlist above** (`ALLOWED_SOURCES`).

The generated excerpts (20 records, ~480 KB) are committed on the branch and
ship inside the web export.

## Commercial checklist for shipping the examples

- [x] Every record in `index.json` has `license` ∈ {CC BY 4.0, ODC-By 1.0} and a `source_url` + `doi`.
- [x] In-app About/credit screen (`I` key / Controls sheet footer) shows the attribution strings above, and the monitor strip shows a per-record "REAL PATIENT — PTB-XL #id · CC BY 4.0" tag while an example is playing.
- [ ] No MIMIC or credentialed-DUA content, ever.
- [ ] If you add a new source: license reviewed, this file updated, tool allowlist updated — in the same PR.
- [ ] Trademarks/branding: PhysioNet is a research resource; don't imply endorsement ("built using data from PhysioNet" ≠ "a PhysioNet product").
