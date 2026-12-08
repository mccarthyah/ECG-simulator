#!/usr/bin/env python3
"""Build the small set of real CC BY / ODC-By ECG excerpts bundled with the app.

Run on any machine with network access to physionet.org (the CI runner can;
a sandboxed coding agent may not be able to):

    pip install wfdb pandas
    python3 tools/build_ecg_examples.py [--per-class 4] [--out assets/data/ecg_examples]

The ``generate-examples`` GitHub workflow runs exactly this on a push of this file
or on manual dispatch and commits the result back to the branch.

What it does
------------
1. Downloads PTB-XL metadata (`ptbxl_database.csv`, `scp_statements.csv`).
2. Selects clear teaching cases: the four abnormal SCP diagnostic superclasses
   (MI, STTC, CD, HYP) plus NORM controls, up to `--per-class` records each,
   preferring records with the strongest statement likelihood and purity.
3. Downloads the 100 Hz waveforms (1,000 samples per lead), scales to int16
   microvolts, and writes ``signals.bin`` (little-endian int16, records in
   index order, 12 leads x 1,000 samples each).
4. Writes ``index.json`` with full per-record provenance and the attribution
   strings the app must display (see docs/DATA-SOURCES.md).

Licence guard: only sources on ALLOWED_SOURCES below are ever fetched, so this
tool cannot accidentally vendor non-commercial or unreviewed data. If you want
to add a source, first get its licence reviewed and added to
docs/DATA-SOURCES.md, then extend ALLOWED_SOURCES in the same PR.
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

PTB_XL_BASE = "https://physionet.org/files/ptb-xl/1.0.3"

# Commercial-use allowlist (see docs/DATA-SOURCES.md). Do not extend without a
# reviewed licence + doc update in the same PR.
ALLOWED_SOURCES = {
    "ptb-xl": {
        "name": "PTB-XL",
        "version": "1.0.3",
        "license": "CC BY 4.0",
        "doi": "10.13026/kfzx-aw45",
        "source_url": "https://physionet.org/content/ptb-xl/1.0.3/",
        "citation": (
            "Wagner P, Strodthoff N, Bousseljot R, Samek W, Schaeffter T. "
            "PTB-XL, a large publicly available electrocardiography dataset. "
            "Scientific Data 7, 154 (2020)."
        ),
        "attribution": (
            "Wagner et al., PTB-XL, CC BY 4.0, https://physionet.org/content/ptb-xl/1.0.3/"
        ),
    },
}

LEAD_ORDER = ["I", "II", "III", "AVR", "AVL", "AVF", "V1", "V2", "V3", "V4", "V5", "V6"]
SUPERCLASSES = ["MI", "STTC", "CD", "HYP", "NORM"]


def fetch_metadata():
    import pandas as pd  # noqa: PLC0415 - optional at tool runtime

    records = pd.read_csv(f"{PTB_XL_BASE}/ptbxl_database.csv", index_col="ecg_id")
    statements = pd.read_csv(f"{PTB_XL_BASE}/scp_statements.csv", index_col=0)
    statements = statements[statements.diagnostic == 1]
    return records, statements


def select_records(records, statements, per_class: int):
    """Pick clear single-label records per diagnostic superclass."""
    import ast  # noqa: PLC0415

    stmt_to_class = statements.diagnostic_class.to_dict()

    picked: list[int] = []
    for klass in SUPERCLASSES:
        candidates = []
        for ecg_id, row in records.iterrows():
            try:
                scp = ast.literal_eval(row.scp_codes)
            except (ValueError, SyntaxError):
                continue
            member = {code for code in scp if stmt_to_class.get(code) == klass}
            if not member:
                continue
            # Keep records where the class dominates the statement set.
            total = sum(scp.values())
            mine = sum(scp[code] for code in member)
            purity = mine / total if total else 0.0
            likelihood = max(scp[code] for code in member)
            n_stmt = len(scp)
            candidates.append((likelihood, purity, -n_stmt, ecg_id))
        candidates.sort(reverse=True)
        chosen = [c[3] for c in candidates[:per_class]]
        print(f"  {klass}: {len(candidates)} candidates -> picked {chosen}")
        picked.extend(chosen)
    return picked


def download_signals(ecg_ids, records):
    import numpy as np  # noqa: PLC0415
    import wfdb  # noqa: PLC0415

    source = ALLOWED_SOURCES["ptb-xl"]
    blob = bytearray()
    index = []
    for ecg_id in ecg_ids:
        row = records.loc[ecg_id]
        record_name = row.filename_lr  # 100 Hz
        print(f"  fetching #{ecg_id}: {record_name}")
        rec = wfdb.rdrecord(record_name, pn_dir="ptb-xl/1.0.3")
        if list(rec.sig_name) != LEAD_ORDER:
            # Normalise to the app's lead order instead of assuming.
            order = [list(rec.sig_name).index(lead) for lead in LEAD_ORDER]
            data = rec.p_signal[:, order]
        else:
            data = rec.p_signal
        data = data[:1000]
        if data.shape != (1000, 12):
            print(f"  !! skipping #{ecg_id}: unexpected shape {data.shape}")
            continue
        # PTB-XL p_signal is in millivolts (per the record headers).
        # 1 mV = 1000 µV -> int16 microvolts. Transpose to lead-major
        # (12 leads x 1000 samples) to match the documented layout.
        quantised = np.clip(np.rint(data.T * 1e3), -32768, 32767).astype("<i2")
        blob += quantised.tobytes()
        scp = row.scp_codes
        import ast  # noqa: PLC0415 - local import is deliberate

        index.append(
            {
                "id": f"ptbxl-{ecg_id}",
                "source": "ptb-xl",
                "record_id": str(ecg_id),
                "source_record": record_name,
                "sampling_rate": 100,
                "samples_per_lead": 1000,
                "leads": LEAD_ORDER,
                "scp_codes": ast.literal_eval(scp) if isinstance(scp, str) else scp,
                "age": None if row.age != row.age else int(row.age),
                # Raw PTB-XL sex code as published in ptbxl_database.csv; we do
                # not reinterpret it, so provenance never misstates demographics.
                "sex_code": None if row.sex != row.sex else int(row.sex),
                "licence": source["license"],
                "doi": source["doi"],
                "source_url": source["source_url"],
                "citation": source["citation"],
                "attribution": source["attribution"],
            }
        )
    return bytes(blob), index


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--per-class", type=int, default=4,
                        help="records per diagnostic superclass (default: 4 -> ~20 records, <2 MB)")
    parser.add_argument("--out", type=Path, default=Path("assets/data/ecg_examples"))
    args = parser.parse_args()

    source = ALLOWED_SOURCES.get("ptb-xl")
    assert source is not None  # guarded; keeps the allowlist honest
    print(f"selections: {SUPERCLASSES} × up to {args.per_class} records from PTB-XL ({source['license']})")
    records, statements = fetch_metadata()
    picked = select_records(records, statements, args.per_class)
    blob, index = download_signals(picked, records)

    args.out.mkdir(parents=True, exist_ok=True)
    (args.out / "signals.bin").write_bytes(blob)
    index_doc = {
        "version": 1,
        "encoding": "int16-le-microvolt",
        "lead_order": LEAD_ORDER,
        "samples_per_lead": 1000,
        "sampling_rate": 100,
        "record_count": len(index),
        "sources": list(ALLOWED_SOURCES.values()),
        "records": index,
    }
    (args.out / "index.json").write_text(json.dumps(index_doc, indent=2))
    size_kb = len(blob) / 1024
    print(f"wrote {args.out}/signals.bin ({size_kb:.0f} KiB) and index.json ({len(index)} records)")
    print("\nAttribution string the app must display:\n  " + source["attribution"])
    print("Done. Commit assets/data/ecg_examples/ if you want them bundled.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
