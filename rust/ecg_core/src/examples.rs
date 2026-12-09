//! Bundled, openly-licensed real-patient ECG excerpts (PTB-XL 1.0.3,
//! CC BY 4.0 — attribution required; see docs/DATA-SOURCES.md).
//! Port of src/ecg/example_library.gd. Bytes are embedded at compile time.

use serde_json::Value;
use std::collections::BTreeMap;

static INDEX_JSON: &str = include_str!("../../../assets/data/ecg_examples/index.json");
static SIGNALS_BIN: &[u8] = include_bytes!("../../../assets/data/ecg_examples/signals.bin");

/// One bundled example, decoded and DC-centred per lead at load time.
#[derive(Clone, Debug)]
pub struct ExampleRecord {
    pub id: String,
    pub record_id: String,
    pub group: String,
    pub scp_codes: BTreeMap<String, f64>,
    pub age: i64,
    pub sex_code: i64,
    pub attribution: String,
    pub citation: String,
    pub doi: String,
    pub source_url: String,
    pub source_record: String,
    /// 12 leads, `samples_per_lead` samples each, float millivolts,
    /// per-lead mean removed (int16 µV / 1000 minus DC component).
    pub leads: Vec<Vec<f64>>,
    pub samples_per_lead: usize,
    pub sampling_rate: usize,
}

impl ExampleRecord {
    pub fn duration_s(&self) -> f64 {
        self.samples_per_lead as f64 / self.sampling_rate as f64
    }

    pub fn scp_summary(&self) -> String {
        self.scp_codes
            .iter()
            .map(|(code, magnitude)| format!("{} {:.0}", code, magnitude))
            .collect::<Vec<_>>()
            .join(", ")
    }

    pub fn demographics(&self) -> String {
        let mut parts: Vec<String> = Vec::new();
        if self.age >= 0 {
            parts.push(format!("{} y", self.age));
        }
        if self.sex_code >= 0 {
            parts.push(format!("sex code {}", self.sex_code));
        }
        parts.join(", ")
    }

    pub fn short_label(&self) -> String {
        format!("{} · #{}", self.group, self.record_id)
    }
}

/// Map raw SCP/SCP-ECG statement codes onto PTB-XL diagnostic superclasses.
/// Advisory display labels only — the provenance keeps the raw codes.
pub fn group_for(scp_codes: &BTreeMap<String, f64>) -> String {
    for code in scp_codes.keys() {
        let c = code.to_uppercase();
        if c == "NORM" {
            return "NORM".to_string();
        }
        if c.contains("BBB") || c.contains("IVCD") || c.contains("ABQRS") {
            return "CD".to_string();
        }
        if c.contains("MI") {
            // IPMI/ASMI/IMI/LMI/... end in MI
            return "MI".to_string();
        }
        if c.starts_with("LVH")
            || c.starts_with("RVH")
            || c.starts_with("SEHYP")
            || c.starts_with("RAO")
            || c.starts_with("LAO")
            || c == "RAE"
            || c == "LAE"
            || c == "LAFB"
            || c.contains("RAE")
        {
            return "HYP".to_string();
        }
        if c.starts_with("ISC") || c.starts_with("NDT") || c.starts_with("NST") {
            return "STTC".to_string();
        }
    }
    "OTHER".to_string()
}

#[derive(Clone, Debug)]
pub struct ExampleGroup {
    pub key: String,
    pub title: String,
    /// Indices into `ExampleLibrary::records`.
    pub record_indices: Vec<usize>,
}

#[derive(Clone, Debug)]
pub struct ExampleLibrary {
    pub ok: bool,
    pub error: String,
    pub records: Vec<ExampleRecord>,
    /// Raw `sources` array from the index (name/version/license/doi/…).
    pub sources: Vec<Value>,
}

impl ExampleLibrary {
    pub fn load() -> Self {
        match Self::try_load() {
            Ok(lib) => lib,
            Err(e) => ExampleLibrary {
                ok: false,
                error: e,
                records: Vec::new(),
                sources: Vec::new(),
            },
        }
    }

    fn try_load() -> Result<Self, String> {
        let doc: Value =
            serde_json::from_str(INDEX_JSON).map_err(|e| format!("index.json did not parse: {e}"))?;
        let lead_count = doc
            .get("lead_order")
            .and_then(Value::as_array)
            .map(Vec::len)
            .unwrap_or(0);
        let per_lead = doc.get("samples_per_lead").and_then(Value::as_u64).unwrap_or(0) as usize;
        let rate = doc.get("sampling_rate").and_then(Value::as_u64).unwrap_or(0) as usize;
        if lead_count != 12 || per_lead == 0 || rate == 0 {
            return Err("unexpected index metadata".to_string());
        }
        let record_bytes = lead_count * per_lead * 2;
        let record_count = doc.get("record_count").and_then(Value::as_u64).unwrap_or(0) as usize;
        if SIGNALS_BIN.len() != record_bytes * record_count {
            return Err(format!(
                "signals.bin size mismatch ({} vs {})",
                SIGNALS_BIN.len(),
                record_bytes * record_count
            ));
        }
        let records_meta = doc
            .get("records")
            .and_then(Value::as_array)
            .ok_or_else(|| "records array missing".to_string())?;
        let mut records = Vec::with_capacity(record_count);
        for (i, meta) in records_meta.iter().enumerate() {
            let base = i * record_bytes;
            let scp_codes = meta
                .get("scp_codes")
                .and_then(Value::as_object)
                .map(|obj| {
                    obj.iter()
                        .map(|(k, v)| (k.clone(), v.as_f64().unwrap_or(0.0)))
                        .collect::<BTreeMap<String, f64>>()
                })
                .unwrap_or_default();
            let mut record = ExampleRecord {
                id: meta
                    .get("id")
                    .and_then(Value::as_str)
                    .unwrap_or("example-")
                    .to_string(),
                record_id: meta
                    .get("record_id")
                    .and_then(Value::as_str)
                    .unwrap_or("?")
                    .to_string(),
                group: group_for(&scp_codes),
                scp_codes,
                age: meta.get("age").and_then(Value::as_i64).unwrap_or(-1),
                sex_code: meta.get("sex_code").and_then(Value::as_i64).unwrap_or(-1),
                attribution: string_field(meta, "attribution"),
                citation: string_field(meta, "citation"),
                doi: string_field(meta, "doi"),
                source_url: string_field(meta, "source_url"),
                source_record: string_field(meta, "source_record"),
                leads: Vec::new(),
                samples_per_lead: per_lead,
                sampling_rate: rate,
            };
            if record.id == "example-" {
                record.id = format!("example-{i}");
            }
            record.leads = decode_record(SIGNALS_BIN, base, lead_count, per_lead);
            records.push(record);
        }
        Ok(ExampleLibrary {
            ok: !records.is_empty(),
            error: String::new(),
            records,
            sources: doc
                .get("sources")
                .and_then(Value::as_array)
                .cloned()
                .unwrap_or_default(),
        })
    }

    pub fn by_id(&self, id: &str) -> Option<&ExampleRecord> {
        self.records.iter().find(|r| r.id == id)
    }

    /// Records grouped for display, in teaching order (controls first).
    pub fn grouped(&self) -> Vec<ExampleGroup> {
        let order = ["NORM", "MI", "STTC", "CD", "HYP", "OTHER"];
        let titles = [
            ("NORM", "NORM — normal"),
            ("MI", "MI — myocardial infarction"),
            ("STTC", "STTC — ST/T changes"),
            ("CD", "CD — conduction disturbance"),
            ("HYP", "HYP — hypertrophy"),
            ("OTHER", "Other"),
        ];
        let mut groups = Vec::new();
        for (key, title) in titles {
            let record_indices: Vec<usize> = self
                .records
                .iter()
                .enumerate()
                .filter(|(_, r)| r.group == key)
                .map(|(i, _)| i)
                .collect();
            if !record_indices.is_empty() {
                groups.push(ExampleGroup {
                    key: key.to_string(),
                    title: title.to_string(),
                    record_indices,
                });
            }
        }
        let _ = order;
        groups
    }
}

fn string_field(meta: &Value, key: &str) -> String {
    meta.get(key)
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_string()
}

fn decode_record(raw: &[u8], base: usize, lead_count: usize, per_lead: usize) -> Vec<Vec<f64>> {
    let mut leads = Vec::with_capacity(lead_count);
    for lead in 0..lead_count {
        let offset = base + lead * per_lead * 2;
        let mut out = Vec::with_capacity(per_lead);
        let mut mean = 0.0;
        for sample in 0..per_lead {
            let o = offset + sample * 2;
            let mv = i16::from_le_bytes([raw[o], raw[o + 1]]) as f64 / 1000.0;
            out.push(mv);
            mean += mv;
        }
        mean /= per_lead as f64;
        for v in &mut out {
            *v -= mean;
        }
        leads.push(out);
    }
    leads
}
