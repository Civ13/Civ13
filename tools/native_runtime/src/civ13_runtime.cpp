#include "byondapi_shim.h"

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <deque>
#include <limits>
#include <string>
#include <string_view>
#include <unordered_map>
#include <unordered_set>
#include <utility>
#include <vector>

namespace {

constexpr char const *kAbiTag = "civ13-native-runtime-v1";
constexpr u4c kMaxReadListLen = 1u << 20;
constexpr u4c kMaxReadListAssocLen = 2u << 20;
constexpr size_t kMaxVisitedNodes = 32768;
#if defined(_WIN32) || defined(WIN32)
constexpr char const *kArchTag = "x86";
#else
constexpr char const *kArchTag = "x86-linux";
#endif

// RAII owner for persistent CByondValue references returned by byondapi (516.1674+).
// Never wrap caller-borrowed argument values unless copied with copy_from() (IncRef),
// and never wrap the final return value handed back to BYOND.
struct OwnedValue {
	CByondValue raw;

	OwnedValue() {
		ByondValue_Clear(&raw);
	}

	OwnedValue(OwnedValue const &) = delete;
	OwnedValue &operator=(OwnedValue const &) = delete;

	OwnedValue(OwnedValue &&other) noexcept : raw(other.raw) {
		ByondValue_Clear(&other.raw);
	}

	OwnedValue &operator=(OwnedValue &&other) noexcept {
		if (this != &other) {
			reset();
			raw = other.raw;
			ByondValue_Clear(&other.raw);
		}
		return *this;
	}

	~OwnedValue() {
		reset();
	}

	static OwnedValue copy_from(CByondValue const *src) {
		OwnedValue out;
		if (src && !ByondValue_IsNull(src)) {
			ByondValue_IncRef(src);
			out.raw = *src;
		}
		return out;
	}

	void reset() {
		if (!ByondValue_IsNull(&raw)) {
			ByondValue_DecRef(&raw);
			ByondValue_Clear(&raw);
		}
	}

	CByondValue *put() {
		reset();
		return &raw;
	}
};

struct OwnedValueVec {
	std::vector<CByondValue> items;

	OwnedValueVec() = default;
	OwnedValueVec(OwnedValueVec const &) = delete;
	OwnedValueVec &operator=(OwnedValueVec const &) = delete;

	~OwnedValueVec() {
		clear();
	}

	void clear() {
		for (auto &elem : items) {
			if (!ByondValue_IsNull(&elem)) {
				ByondValue_DecRef(&elem);
				ByondValue_Clear(&elem);
			}
		}
		items.clear();
	}

	void resize_cleared(size_t n) {
		clear();
		items.resize(n);
		for (auto &elem : items) {
			ByondValue_Clear(&elem);
		}
	}
};

struct StringIdCache {
	u4c dmb_version = 0;
	bool initialized = false;
	u4c type_id = NONE;
	u4c gc_destroyed_camel_id = NONE;
	u4c gc_destroyed_snake_id = NONE;
	u4c vars_id = NONE;
	std::unordered_map<std::string, u4c> var_ids;
};

StringIdCache g_str_cache;

StringIdCache &ensure_str_cache() {
	u4c cur = Byond_GetDMBVersion();
	if (!g_str_cache.initialized || g_str_cache.dmb_version != cur) {
		g_str_cache.dmb_version = cur;
		g_str_cache.initialized = true;
		g_str_cache.type_id = Byond_GetStrId("type");
		g_str_cache.gc_destroyed_camel_id = Byond_GetStrId("gcDestroyed");
		g_str_cache.gc_destroyed_snake_id = Byond_GetStrId("gc_destroyed");
		g_str_cache.vars_id = Byond_GetStrId("vars");
		g_str_cache.var_ids.clear();
	}
	return g_str_cache;
}

u4c get_cached_var_id(StringIdCache &cache, std::string const &name) {
	auto it = cache.var_ids.find(name);
	if (it != cache.var_ids.end()) {
		return it->second;
	}
	u4c sid = Byond_GetStrId(name.c_str());
	if (cache.var_ids.size() < 4096) {
		cache.var_ids.emplace(name, sid);
	}
	return sid;
}

bool read_byond_string(CByondValue const *val, std::string &out) {
	out.clear();
	if (!val || ByondValue_IsNull(val)) {
		return false;
	}
	char buf[256];
	buf[0] = '\0';
	u4c buflen = static_cast<u4c>(sizeof(buf));
	if (Byond_ToString(val, buf, &buflen)) {
		if (buflen == 0) {
			return true;
		}
		buf[sizeof(buf) - 1] = '\0';
		out.assign(buf);
		return true;
	}
	if (buflen <= sizeof(buf) || buflen > (1u << 20)) {
		return false;
	}
	std::vector<char> dyn(buflen);
	if (!Byond_ToString(val, dyn.data(), &buflen) || dyn.empty()) {
		return false;
	}
	dyn.back() = '\0';
	out.assign(dyn.data());
	return true;
}

bool read_list_all(CByondValue const *list_val, OwnedValueVec &out, bool *cap_hit = nullptr) {
	out.clear();
	u4c len = 0;
	if (Byond_ReadList(list_val, nullptr, &len)) {
		return true;
	}
	if (len > kMaxReadListLen) {
		if (cap_hit) {
			*cap_hit = true;
		}
		return false;
	}
	if (len == 0) {
		return false;
	}
	out.resize_cleared(len);
	if (!Byond_ReadList(list_val, out.items.data(), &len)) {
		out.clear();
		return false;
	}
	if (len < out.items.size()) {
		for (size_t i = len; i < out.items.size(); ++i) {
			if (!ByondValue_IsNull(&out.items[i])) {
				ByondValue_DecRef(&out.items[i]);
				ByondValue_Clear(&out.items[i]);
			}
		}
		out.items.resize(len);
	}
	return true;
}

bool read_list_assoc(CByondValue const *list_val, OwnedValueVec &out, bool *cap_hit = nullptr) {
	out.clear();
	u4c len = 0;
	if (Byond_ReadListAssoc(list_val, nullptr, &len)) {
		return true;
	}
	if (len > kMaxReadListAssocLen) {
		if (cap_hit) {
			*cap_hit = true;
		}
		return false;
	}
	if (len == 0) {
		return false;
	}
	out.resize_cleared(len);
	if (!Byond_ReadListAssoc(list_val, out.items.data(), &len)) {
		out.clear();
		return false;
	}
	if (len < out.items.size()) {
		for (size_t i = len; i < out.items.size(); ++i) {
			if (!ByondValue_IsNull(&out.items[i])) {
				ByondValue_DecRef(&out.items[i]);
				ByondValue_Clear(&out.items[i]);
			}
		}
		out.items.resize(len);
	}
	return true;
}

void append_json_escaped(std::string &dst, std::string_view src) {
	dst.push_back('"');
	for (unsigned char ch : src) {
		switch (ch) {
		case '"': dst.append("\\\""); break;
		case '\\': dst.append("\\\\"); break;
		case '\b': dst.append("\\b"); break;
		case '\f': dst.append("\\f"); break;
		case '\n': dst.append("\\n"); break;
		case '\r': dst.append("\\r"); break;
		case '\t': dst.append("\\t"); break;
		default:
			if (ch < 0x20) {
				char esc[8];
				std::snprintf(esc, sizeof(esc), "\\u%04x", static_cast<unsigned int>(ch));
				dst.append(esc);
			} else {
				dst.push_back(static_cast<char>(ch));
			}
			break;
		}
	}
	dst.push_back('"');
}

CByondValue return_str(std::string const &s) {
	CByondValue ret;
	ByondValue_Clear(&ret);
	ByondValue_SetStr(&ret, s.c_str());
	return ret;
}

CByondValue return_error(std::string_view msg) {
	std::string json = "{\"error\":";
	append_json_escaped(json, msg);
	json.push_back('}');
	return return_str(json);
}

bool is_ref_datum_candidate(CByondValue const *val) {
	return !ByondValue_IsNull(val)
		&& !ByondValue_IsNum(val)
		&& !ByondValue_IsStr(val)
		&& !ByondValue_IsList(val);
}

bool is_traversable(CByondValue const *val) {
	return ByondValue_IsList(val) || is_ref_datum_candidate(val);
}

uint64_t node_visit_key(CByondValue const *val) {
	return (static_cast<uint64_t>(ByondValue_Type(val)) << 32)
		| static_cast<uint64_t>(ByondValue_GetRef(val));
}

bool is_skipped_var_name(std::string_view name) {
	return name == "vars"
		|| name == "contents"
		|| name == "locs"
		|| name == "type"
		|| name == "parent_type"
		|| name == "x"
		|| name == "y"
		|| name == "z"
		|| name == "loc";
}

std::string format_key_bracket(CByondValue const *key, size_t fallback_index) {
	if (ByondValue_IsStr(key)) {
		std::string s;
		if (read_byond_string(key, s)) {
			if (s.size() > 48) {
				s.resize(45);
				s.append("...");
			}
			return "[" + s + "]";
		}
	} else if (ByondValue_IsNum(key)) {
		double num = ByondValue_GetNum(key);
		if (std::isfinite(num) && num >= -9007199254740992.0 && num <= 9007199254740992.0) {
			long long iv = static_cast<long long>(num);
			if (static_cast<double>(iv) == num) {
				return "[" + std::to_string(iv) + "]";
			}
		}
		char buf[64];
		if (!std::isfinite(num) || std::fabs(num) >= 1e12) {
			std::snprintf(buf, sizeof(buf), "[%.6g]", num);
		} else {
			std::snprintf(buf, sizeof(buf), "[%.3f]", num);
		}
		return std::string(buf);
	}
	return "[" + std::to_string(fallback_index) + "]";
}

size_t parse_bounded_size(u4c n, CByondValue v[], u4c idx, size_t def_val, size_t min_val, size_t max_val) {
	if (!v || n <= idx || !ByondValue_IsNum(&v[idx])) {
		return def_val;
	}
	double raw = static_cast<double>(ByondValue_GetNum(&v[idx]));
	if (!(raw >= static_cast<double>(min_val))) {
		return min_val;
	}
	if (raw >= static_cast<double>(max_val)) {
		return max_val;
	}
	return static_cast<size_t>(raw);
}

} // namespace

extern "C" {

BYOND_EXPORT CByondValue runtime_info(u4c /*n*/, CByondValue /*v*/[]) {
	ensure_str_cache();
	u4c major = 0;
	u4c build = 0;
	Byond_GetVersion(&major, &build);
	u4c dmb = Byond_GetDMBVersion();

	std::string json;
	json.reserve(160);
	json.append("{\"abi\":");
	append_json_escaped(json, kAbiTag);
	json.append(",\"byond_major\":");
	json.append(std::to_string(major));
	json.append(",\"byond_build\":");
	json.append(std::to_string(build));
	json.append(",\"dmb_version\":");
	json.append(std::to_string(dmb));
	json.append(",\"arch\":");
	append_json_escaped(json, kArchTag);
	json.push_back('}');
	return return_str(json);
}

BYOND_EXPORT CByondValue audit_refcounts(u4c n, CByondValue v[]) {
	if (!v || n < 1 || !ByondValue_IsList(&v[0])) {
		return return_error("expected list as argument 1");
	}
	StringIdCache &cache = ensure_str_cache();
	size_t max_scan = parse_bounded_size(n, v, 1, 1000, 1, 10000);

	OwnedValueVec items;
	if (!read_list_all(&v[0], items)) {
		return return_error("failed to read input list");
	}

	bool truncated = items.items.size() > max_scan;
	size_t limit = std::min(items.items.size(), max_scan);

	size_t scanned = 0;
	size_t alive = 0;
	size_t invalid = 0;
	size_t non_ref = 0;
	u4c min_rc = 0;
	u4c max_rc = 0;
	bool has_rc = false;

	struct TypeAgg {
		u4c count = 0;
		u4c max_refcount = 0;
	};
	std::unordered_map<std::string, TypeAgg> by_type;

	for (size_t i = 0; i < limit; ++i) {
		++scanned;
		CByondValue &item = items.items[i];
		if (!is_ref_datum_candidate(&item)) {
			++non_ref;
			continue;
		}
		if (!Byond_TestRef(&item)) {
			++invalid;
			continue;
		}

		u4c rc = 0;
		bool got_rc = Byond_Refcount(&item, &rc);
		if (got_rc) {
			if (!has_rc) {
				min_rc = rc;
				max_rc = rc;
				has_rc = true;
			} else {
				if (rc < min_rc) {
					min_rc = rc;
				}
				if (rc > max_rc) {
					max_rc = rc;
				}
			}
		}

		std::string type_name = "(unknown)";
		if (cache.type_id != NONE) {
			OwnedValue tval;
			if (Byond_ReadVarByStrId(&item, cache.type_id, tval.put())) {
				std::string resolved;
				if (read_byond_string(&tval.raw, resolved) && !resolved.empty()) {
					type_name = std::move(resolved);
				}
			}
		}

		++alive;
		TypeAgg &agg = by_type[type_name];
		++agg.count;
		if (got_rc && rc > agg.max_refcount) {
			agg.max_refcount = rc;
		}
	}

	struct TypeRow {
		std::string type;
		u4c count;
		u4c max_refcount;
	};
	std::vector<TypeRow> rows;
	rows.reserve(by_type.size());
	for (auto const &kv : by_type) {
		rows.push_back(TypeRow{kv.first, kv.second.count, kv.second.max_refcount});
	}
	std::sort(rows.begin(), rows.end(), [](TypeRow const &a, TypeRow const &b) {
		if (a.count != b.count) {
			return a.count > b.count;
		}
		return a.type < b.type;
	});
	if (rows.size() > 64) {
		rows.resize(64);
		truncated = true;
	}

	std::string json;
	json.reserve(256 + rows.size() * 48);
	json.append("{\"scanned\":");
	json.append(std::to_string(scanned));
	json.append(",\"alive\":");
	json.append(std::to_string(alive));
	json.append(",\"invalid\":");
	json.append(std::to_string(invalid));
	json.append(",\"non_ref\":");
	json.append(std::to_string(non_ref));
	json.append(",\"min_refcount\":");
	json.append(std::to_string(has_rc ? min_rc : 0));
	json.append(",\"max_refcount\":");
	json.append(std::to_string(has_rc ? max_rc : 0));
	json.append(",\"truncated\":");
	json.append(truncated ? "true" : "false");
	json.append(",\"by_type\":[");
	for (size_t i = 0; i < rows.size(); ++i) {
		if (i > 0) {
			json.push_back(',');
		}
		json.append("{\"type\":");
		append_json_escaped(json, rows[i].type);
		json.append(",\"count\":");
		json.append(std::to_string(rows[i].count));
		json.append(",\"max_refcount\":");
		json.append(std::to_string(rows[i].max_refcount));
		json.push_back('}');
	}
	json.append("]}");
	return return_str(json);
}

BYOND_EXPORT CByondValue scan_object_refs(u4c n, CByondValue v[]) {
	if (!v || n < 2 || !ByondValue_IsList(&v[0])) {
		return return_error("expected roots_list and target");
	}
	if (ByondValue_IsNull(&v[1])) {
		return return_str("{\"found\":0,\"slots\":0,\"truncated\":false,\"paths\":[]}");
	}

	StringIdCache &cache = ensure_str_cache();
	CByondValue const target = v[1];
	size_t max_depth = parse_bounded_size(n, v, 2, 6, 1, 16);
	size_t max_slots = parse_bounded_size(n, v, 3, 2048, 1, 8192);

	struct QueueItem {
		OwnedValue node;
		size_t depth;
		std::string path;
	};

	std::deque<QueueItem> queue;
	std::unordered_set<uint64_t> visited;
	visited.reserve(256);

	visited.insert(node_visit_key(&v[0]));
	queue.push_back(QueueItem{OwnedValue::copy_from(&v[0]), 0, "root"});

	size_t found = 0;
	size_t slots = 0;
	bool truncated = false;
	std::vector<std::string> paths;
	paths.reserve(16);

	auto record_match = [&](std::string const &p) {
		++found;
		if (paths.size() < 16) {
			paths.push_back(p);
		}
	};

	auto enqueue_child = [&](CByondValue const &child, size_t child_depth, std::string const &child_path) {
		if (!is_traversable(&child)) {
			return;
		}
		if (child_depth > max_depth || visited.size() >= kMaxVisitedNodes) {
			truncated = true;
			return;
		}
		if (visited.insert(node_visit_key(&child)).second) {
			queue.push_back(QueueItem{OwnedValue::copy_from(&child), child_depth, child_path});
		}
	};

	OwnedValueVec pairs;
	OwnedValueVec flat;
	OwnedValueVec var_names;
	size_t const max_nodes = std::min<size_t>(kMaxVisitedNodes, max_slots * 4 + 64);
	size_t nodes_popped = 0;

	while (!queue.empty()) {
		if (slots >= max_slots || nodes_popped >= max_nodes) {
			truncated = true;
			break;
		}
		++nodes_popped;
		QueueItem cur = std::move(queue.front());
		queue.pop_front();

		if (ByondValue_IsList(&cur.node.raw)) {
			bool cap_hit = false;
			if (read_list_assoc(&cur.node.raw, pairs, &cap_hit) && (pairs.items.size() % 2 == 0)) {
				size_t pair_count = pairs.items.size() / 2;
				for (size_t i = 0; i < pair_count; ++i) {
					if (slots >= max_slots) {
						truncated = true;
						break;
					}
					++slots;
					CByondValue const &key = pairs.items[i * 2];
					CByondValue const &assoc = pairs.items[i * 2 + 1];
					bool const key_hit = ByondValue_Equals(&key, &target);
					bool const has_assoc = !ByondValue_IsNull(&assoc);
					bool const assoc_hit = has_assoc && ByondValue_Equals(&assoc, &target);
					bool const key_child = is_traversable(&key);
					bool const assoc_child = has_assoc && is_traversable(&assoc);
					if (key_hit || assoc_hit || key_child || assoc_child) {
						std::string elem_path = cur.path + format_key_bracket(&key, i + 1);
						if (key_hit) {
							record_match(has_assoc ? (elem_path + "(key)") : elem_path);
						}
						if (assoc_hit) {
							record_match(elem_path);
						}
						if (key_child) {
							enqueue_child(key, cur.depth + 1, elem_path);
						}
						if (assoc_child) {
							enqueue_child(assoc, cur.depth + 1, elem_path);
						}
					}
				}
				pairs.clear();
			} else if (read_list_all(&cur.node.raw, flat, &cap_hit)) {
				for (size_t i = 0; i < flat.items.size(); ++i) {
					if (slots >= max_slots) {
						truncated = true;
						break;
					}
					++slots;
					CByondValue const &elem = flat.items[i];
					bool const elem_hit = ByondValue_Equals(&elem, &target);
					bool const elem_child = is_traversable(&elem);
					if (elem_hit || elem_child) {
						std::string elem_path = cur.path + "[" + std::to_string(i + 1) + "]";
						if (elem_hit) {
							record_match(elem_path);
						}
						if (elem_child) {
							enqueue_child(elem, cur.depth + 1, elem_path);
						}
					}
				}
				flat.clear();
			} else if (cap_hit) {
				truncated = true;
			}
		} else if (is_ref_datum_candidate(&cur.node.raw)) {
			if (!Byond_TestRef(&cur.node.raw)) {
				continue;
			}
			if (cache.vars_id == NONE) {
				continue;
			}
			OwnedValue vars_list;
			if (!Byond_ReadVarByStrId(&cur.node.raw, cache.vars_id, vars_list.put())
				|| !ByondValue_IsList(&vars_list.raw)) {
				continue;
			}
			bool vars_cap_hit = false;
			if (!read_list_all(&vars_list.raw, var_names, &vars_cap_hit)) {
				if (vars_cap_hit) {
					truncated = true;
				}
				continue;
			}
			for (size_t i = 0; i < var_names.items.size(); ++i) {
				std::string vname;
				if (!read_byond_string(&var_names.items[i], vname) || vname.empty()) {
					continue;
				}
				if (is_skipped_var_name(vname)) {
					continue;
				}
				if (slots >= max_slots) {
					truncated = true;
					break;
				}
				++slots;
				u4c vid = get_cached_var_id(cache, vname);
				if (vid == NONE) {
					continue;
				}
				OwnedValue val;
				if (!Byond_ReadVarByStrId(&cur.node.raw, vid, val.put())) {
					continue;
				}
				bool const val_hit = ByondValue_Equals(&val.raw, &target);
				bool const val_child = is_traversable(&val.raw);
				if (val_hit || val_child) {
					std::string field_path = cur.path + "." + vname;
					if (val_hit) {
						record_match(field_path);
					}
					if (val_child) {
						enqueue_child(val.raw, cur.depth + 1, field_path);
					}
				}
			}
			var_names.clear();
		}
	}

	std::string json;
	json.reserve(128 + paths.size() * 48);
	json.append("{\"found\":");
	json.append(std::to_string(found));
	json.append(",\"slots\":");
	json.append(std::to_string(slots));
	json.append(",\"truncated\":");
	json.append(truncated ? "true" : "false");
	json.append(",\"paths\":[");
	for (size_t i = 0; i < paths.size(); ++i) {
		if (i > 0) {
			json.push_back(',');
		}
		append_json_escaped(json, paths[i]);
	}
	json.append("]}");
	return return_str(json);
}

} // extern "C"
