class_name ExampleLibrary
extends RefCounted
## Loads the small set of bundled, openly-licensed real patient ECG excerpts
## (see docs/DATA-SOURCES.md) and exposes them to the UI.
##
## The bytes are int16 microvolts, 12 leads x 1,000 samples each, lead-major,
## in index order, produced by tools/build_ecg_examples.py from PTB-XL 1.0.3
## (licence CC BY 4.0 — attribution required; every consumer of this class must
## display the attribution strings, e.g. the About/credits screen).


## One bundled example, decoded and DC-centred per lead at load time.
class ExampleRecord extends RefCounted:
	var id: String = ""
	var record_id: String = ""
	var group: String = "OTHER"
	var scp_codes: Dictionary = {}
	var age: int = -1
	var sex_code: int = -1
	var attribution: String = ""
	var citation: String = ""
	var doi: String = ""
	var source_url: String = ""
	var source_record: String = ""
	## 12 leads, each 1,000 samples, float millivolts with the per-lead mean
	## removed (signal int16 µV / 1000, minus the DC component).
	var leads: Array[PackedFloat32Array] = []
	var samples_per_lead: int = 1000
	var sampling_rate: int = 100


	func scp_summary() -> String:
		var parts: Array[String] = []
		for code: String in scp_codes:
			parts.append("%s %.0f" % [code, float(scp_codes[code])])
		return ", ".join(parts)


	func demographics() -> String:
		var parts: Array[String] = []
		if age >= 0:
			parts.append("%d y" % age)
		if sex_code >= 0:
			parts.append("sex code %d" % sex_code)
		return ", ".join(parts)


	func short_label() -> String:
		return "%s · #%s" % [group, record_id]

	func duration_s() -> float:
		return float(samples_per_lead) / float(sampling_rate)


static var _instance: ExampleLibrary = null

var ok: bool = false
var error: String = ""
var records: Array[ExampleRecord] = []
var sources: Array = []


static func instance() -> ExampleLibrary:
	if _instance == null:
		_instance = ExampleLibrary.new()
		_instance._load()
	return _instance


## Map raw SCP/SCP-ECG statement codes onto the diagnostic superclass PTB-XL
## uses. Advisory display labels only — the provenance keeps the raw codes.
static func group_for(scp_codes: Dictionary) -> String:
	for code: String in scp_codes:
		var c := code.to_upper()
		if c == "NORM":
			return "NORM"
		if c.find("BBB") >= 0 or c.find("IVCD") >= 0 or c.find("ABQRS") >= 0:
			return "CD"
		if c.find("MI") >= 0:  # IPMI/ASMI/IMI/LMI/... end in MI
			return "MI"
		if c.begins_with("LVH") or c.begins_with("RVH") or c.begins_with("SEHYP") \
				or c.begins_with("RAO") or c.begins_with("LAO") \
				or c in ["RAE", "LAE", "LAFB"] or c.find("RAE") >= 0:
			return "HYP"
		if c.begins_with("ISC") or c.begins_with("NDT") or c.begins_with("NST"):
			return "STTC"
	return "OTHER"


func by_id(id: String) -> ExampleRecord:
	for record: ExampleRecord in records:
		if record.id == id:
			return record
	return null


## Records grouped for display, in teaching order (controls first).
func grouped() -> Array[Dictionary]:
	var order := ["NORM", "MI", "STTC", "CD", "HYP", "OTHER"]
	var titles := {
		"NORM": "NORM — normal",
		"MI": "MI — myocardial infarction",
		"STTC": "STTC — ST/T changes",
		"CD": "CD — conduction disturbance",
		"HYP": "HYP — hypertrophy",
		"OTHER": "Other",
	}
	var groups: Array[Dictionary] = []
	for key: String in order:
		var items: Array[ExampleRecord] = []
		for record: ExampleRecord in records:
			if record.group == key:
				items.append(record)
		if not items.is_empty():
			groups.append({"key": key, "title": titles[key], "items": items})
	return groups


func _load() -> void:
	var index_text := FileAccess.get_file_as_string("res://assets/data/ecg_examples/index.json")
	if index_text.is_empty():
		error = "index.json missing"
		push_warning("EcgExamples: %s" % error)
		return
	var parsed: Variant = JSON.parse_string(index_text)
	if parsed == null or typeof(parsed) != TYPE_DICTIONARY:
		error = "index.json did not parse"
		push_warning("EcgExamples: %s" % error)
		return
	var doc: Dictionary = parsed
	sources = doc.get("sources", [])
	var lead_count := (doc.get("lead_order", []) as Array).size()
	var per_lead := int(doc.get("samples_per_lead", 0))
	var rate := int(doc.get("sampling_rate", 0))
	if lead_count != 12 or per_lead <= 0 or rate <= 0:
		error = "unexpected index metadata"
		push_warning("EcgExamples: %s" % error)
		return
	var raw := FileAccess.get_file_as_bytes("res://assets/data/ecg_examples/signals.bin")
	var record_bytes := lead_count * per_lead * 2
	var record_count := int(doc.get("record_count", 0))
	if raw.size() != record_bytes * record_count:
		error = "signals.bin size mismatch (%d vs %d)" % [raw.size(), record_bytes * record_count]
		push_warning("EcgExamples: %s" % error)
		return
	for i: int in record_count:
		var base := i * record_bytes
		var meta: Dictionary = (doc["records"] as Array)[i]
		var record := ExampleRecord.new()
		record.id = str(meta.get("id", "example-%d" % i))
		record.record_id = str(meta.get("record_id", "?"))
		record.scp_codes = meta.get("scp_codes", {})
		record.age = int(meta.get("age", -1)) if meta.get("age") != null else -1
		record.sex_code = int(meta.get("sex_code", -1)) if meta.get("sex_code") != null else -1
		record.attribution = str(meta.get("attribution", ""))
		record.citation = str(meta.get("citation", ""))
		record.doi = str(meta.get("doi", ""))
		record.source_url = str(meta.get("source_url", ""))
		record.source_record = str(meta.get("source_record", ""))
		record.sampling_rate = rate
		record.samples_per_lead = per_lead
		record.group = group_for(record.scp_codes)
		record.leads = _decode_record(raw, base, lead_count, per_lead)
		records.append(record)
	ok = not records.is_empty()


static func _decode_record(raw: PackedByteArray, base: int, lead_count: int,
		per_lead: int) -> Array[PackedFloat32Array]:
	var leads: Array[PackedFloat32Array] = []
	for lead: int in lead_count:
		var offset := base + lead * per_lead * 2
		var out := PackedFloat32Array()
		out.resize(per_lead)
		var mean := 0.0
		for sample: int in per_lead:
			var mv := raw.decode_s16(offset + sample * 2) / 1000.0
			out[sample] = mv
			mean += mv
		mean /= float(per_lead)
		for sample: int in per_lead:
			out[sample] -= mean
		leads.append(out)
	return leads
