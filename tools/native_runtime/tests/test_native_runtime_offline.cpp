#ifndef CIV13_NATIVE_OFFLINE_TEST
#define CIV13_NATIVE_OFFLINE_TEST
#endif
#include "../src/byondapi_shim.h"

#include <cassert>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <limits>
#include <string>
#include <unordered_map>
#include <vector>

extern "C" {
CByondValue runtime_info(u4c n, CByondValue v[]);
CByondValue audit_refcounts(u4c n, CByondValue v[]);
CByondValue scan_object_refs(u4c n, CByondValue v[]);
}

namespace {

constexpr ByondValueType kTypeNull = 0x00;
constexpr ByondValueType kTypeNum = 0x2A;
constexpr ByondValueType kTypeStr = 0x06;
constexpr ByondValueType kTypeList = 0x0F;
constexpr ByondValueType kTypeDatum = 0x21;

struct MockList {
	bool assoc = false;
	int64_t ext_refs = 0;
	std::vector<std::pair<CByondValue, CByondValue>> entries;
};

struct MockDatum {
	bool alive = true;
	u4c refcount = 1;
	int64_t ext_refs = 0;
	std::string type_path = "/datum";
	std::unordered_map<std::string, CByondValue> vars;
};

struct MockByondEnv {
	u4c major = 516;
	u4c build = 1694;
	u4c dmb_version = 516;
	int64_t active_refs = 0;
	int64_t total_increfs = 0;
	int64_t total_decrefs = 0;
	std::vector<std::string> strings;
	std::unordered_map<std::string, u4c> str_to_id;
	std::vector<MockList> lists;
	std::vector<MockDatum> datums;

	void reset(u4c next_dmb_version = 0) {
		if (next_dmb_version != 0) {
			dmb_version = next_dmb_version;
		} else {
			++dmb_version;
		}
		active_refs = 0;
		total_increfs = 0;
		total_decrefs = 0;
		strings.clear();
		str_to_id.clear();
		lists.clear();
		datums.clear();
		strings.push_back(""); // str id 0 unused (matches NONE/empty)
		// Note: lists and datums intentionally start at ref ID 0 (e.g. [0x21000000])!
	}

	u4c intern(std::string const &s) {
		auto it = str_to_id.find(s);
		if (it != str_to_id.end()) {
			return it->second;
		}
		u4c id = static_cast<u4c>(strings.size());
		strings.push_back(s);
		str_to_id.emplace(s, id);
		return id;
	}

	CByondValue make_null() {
		CByondValue v{};
		v.type = kTypeNull;
		v.data.ref = 0;
		return v;
	}

	CByondValue make_num(float f) {
		CByondValue v{};
		v.type = kTypeNum;
		v.data.num = f;
		return v;
	}

	CByondValue make_str(std::string const &s) {
		CByondValue v{};
		v.type = kTypeStr;
		v.data.ref = intern(s);
		return v;
	}

	CByondValue make_list(bool assoc = false) {
		u4c id = static_cast<u4c>(lists.size());
		lists.push_back(MockList{assoc, 0, {}});
		CByondValue v{};
		v.type = kTypeList;
		v.data.ref = id;
		return v;
	}

	CByondValue make_datum(std::string const &type_path, u4c refcount = 2, bool alive = true) {
		u4c id = static_cast<u4c>(datums.size());
		MockDatum d;
		d.alive = alive;
		d.refcount = refcount;
		d.type_path = type_path;
		datums.push_back(std::move(d));
		intern("type");
		intern("vars");
		intern("gcDestroyed");
		intern("gc_destroyed");
		CByondValue v{};
		v.type = kTypeDatum;
		v.data.ref = id;
		return v;
	}

	void track_incref(CByondValue const *v) {
		if (!v || v->type == kTypeNull || v->type == kTypeNum) return;
		++active_refs;
		++total_increfs;
		if (v->type == kTypeDatum && v->data.ref < datums.size()) {
			++datums[v->data.ref].ext_refs;
		} else if (v->type == kTypeList && v->data.ref < lists.size()) {
			++lists[v->data.ref].ext_refs;
		}
	}

	void track_decref(CByondValue const *v) {
		if (!v || v->type == kTypeNull || v->type == kTypeNum) return;
		assert(active_refs > 0);
		--active_refs;
		++total_decrefs;
		if (v->type == kTypeDatum && v->data.ref < datums.size()) {
			assert(datums[v->data.ref].ext_refs > 0);
			--datums[v->data.ref].ext_refs;
		} else if (v->type == kTypeList && v->data.ref < lists.size()) {
			assert(lists[v->data.ref].ext_refs > 0);
			--lists[v->data.ref].ext_refs;
		}
	}

	void assert_no_leaks() const {
		assert(active_refs == 0);
		for (auto const &d : datums) {
			assert(d.ext_refs == 0);
		}
		for (auto const &l : lists) {
			assert(l.ext_refs == 0);
		}
	}
};

MockByondEnv g_env;

// Mimics BYOND taking ownership of the returned CByondValue and releasing it after use.
std::string consume_ret_str(CByondValue v) {
	assert(v.type == kTypeStr);
	assert(v.data.ref < g_env.strings.size());
	std::string out = g_env.strings[v.data.ref];
	ByondValue_DecRef(&v);
	return out;
}

} // namespace

extern "C" {

void Byond_GetVersion(u4c *version, u4c *build) {
	if (version) *version = g_env.major;
	if (build) *build = g_env.build;
}

u4c Byond_GetDMBVersion() {
	return g_env.dmb_version;
}

u4c Byond_GetStrId(char const *str) {
	if (!str) return NONE;
	auto it = g_env.str_to_id.find(str);
	if (it == g_env.str_to_id.end()) {
		return NONE;
	}
	return it->second;
}

bool Byond_ReadVarByStrId(CByondValue const *loc, u4c varname, CByondValue *result) {
	if (!loc || !result || loc->type != kTypeDatum) return false;
	if (loc->data.ref >= g_env.datums.size()) return false;
	MockDatum const &d = g_env.datums[loc->data.ref];
	if (!d.alive || varname >= g_env.strings.size()) return false;
	std::string const &name = g_env.strings[varname];
	if (name == "type") {
		*result = g_env.make_str(d.type_path);
		g_env.track_incref(result);
		return true;
	}
	if (name == "vars") {
		CByondValue vl = g_env.make_list(false);
		MockList &ml = g_env.lists[vl.data.ref];
		ml.entries.push_back({g_env.make_str("type"), g_env.make_null()});
		ml.entries.push_back({g_env.make_str("vars"), g_env.make_null()});
		ml.entries.push_back({g_env.make_str("loc"), g_env.make_null()});
		ml.entries.push_back({g_env.make_str("contents"), g_env.make_null()});
		for (auto const &kv : d.vars) {
			ml.entries.push_back({g_env.make_str(kv.first), g_env.make_null()});
		}
		*result = vl;
		g_env.track_incref(result);
		return true;
	}
	auto it = d.vars.find(name);
	if (it == d.vars.end()) {
		*result = g_env.make_null();
		return true;
	}
	*result = it->second;
	g_env.track_incref(result);
	return true;
}

bool Byond_ReadList(CByondValue const *loc, CByondValue *list, u4c *len) {
	if (!loc || !len || loc->type != kTypeList || loc->data.ref >= g_env.lists.size()) {
		if (len) *len = 0;
		return false;
	}
	MockList const &ml = g_env.lists[loc->data.ref];
	u4c needed = static_cast<u4c>(ml.entries.size());
	if (!list || *len < needed) {
		*len = needed;
		return needed == 0;
	}
	for (u4c i = 0; i < needed; ++i) {
		list[i] = ml.entries[i].first;
		g_env.track_incref(&list[i]);
	}
	*len = needed;
	return true;
}

bool Byond_ReadListAssoc(CByondValue const *loc, CByondValue *list, u4c *len) {
	if (!loc || !len || loc->type != kTypeList || loc->data.ref >= g_env.lists.size()) {
		if (len) *len = 0;
		return false;
	}
	MockList const &ml = g_env.lists[loc->data.ref];
	u4c needed = static_cast<u4c>(ml.entries.size() * 2);
	if (!list || *len < needed) {
		*len = needed;
		return needed == 0;
	}
	for (size_t i = 0; i < ml.entries.size(); ++i) {
		list[i * 2] = ml.entries[i].first;
		list[i * 2 + 1] = ml.entries[i].second;
		g_env.track_incref(&list[i * 2]);
		g_env.track_incref(&list[i * 2 + 1]);
	}
	*len = needed;
	return true;
}

bool Byond_Refcount(CByondValue const *src, u4c *result) {
	if (!src || !result || src->type != kTypeDatum) return false;
	if (src->data.ref >= g_env.datums.size()) return false;
	MockDatum const &d = g_env.datums[src->data.ref];
	if (!d.alive) return false;
	*result = d.refcount + static_cast<u4c>(d.ext_refs);
	return true;
}

bool Byond_TestRef(CByondValue *src) {
	if (!src) return false;
	if (src->type == kTypeDatum) {
		if (src->data.ref >= g_env.datums.size() || !g_env.datums[src->data.ref].alive) {
			g_env.track_decref(src);
			*src = g_env.make_null();
			return false;
		}
		return true;
	}
	if (src->type == kTypeList) {
		return src->data.ref < g_env.lists.size();
	}
	return true;
}

bool Byond_ToString(CByondValue const *src, char *buf, u4c *buflen) {
	if (!src || !buflen) return false;
	std::string s;
	if (src->type == kTypeStr && src->data.ref < g_env.strings.size()) {
		s = g_env.strings[src->data.ref];
	} else if (src->type == kTypeNum) {
		s = std::to_string(src->data.num);
	} else if (src->type == kTypeDatum && src->data.ref < g_env.datums.size()) {
		s = g_env.datums[src->data.ref].type_path;
	} else {
		*buflen = 0;
		return false;
	}
	u4c needed = static_cast<u4c>(s.size() + 1);
	if (!buf || *buflen < needed) {
		*buflen = needed;
		return false;
	}
	std::memcpy(buf, s.c_str(), needed);
	*buflen = needed;
	return true;
}

void ByondValue_Clear(CByondValue *v) {
	if (v) *v = g_env.make_null();
}

ByondValueType ByondValue_Type(CByondValue const *v) {
	return v ? v->type : kTypeNull;
}

bool ByondValue_IsNull(CByondValue const *v) {
	return !v || v->type == kTypeNull;
}

bool ByondValue_IsNum(CByondValue const *v) {
	return v && v->type == kTypeNum;
}

bool ByondValue_IsStr(CByondValue const *v) {
	return v && v->type == kTypeStr;
}

bool ByondValue_IsList(CByondValue const *v) {
	return v && v->type == kTypeList;
}

float ByondValue_GetNum(CByondValue const *v) {
	return (v && v->type == kTypeNum) ? v->data.num : 0.0f;
}

u4c ByondValue_GetRef(CByondValue const *v) {
	if (!v || v->type == kTypeNull || v->type == kTypeNum) return 0;
	return v->data.ref;
}

void ByondValue_SetNum(CByondValue *v, float f) {
	if (v) *v = g_env.make_num(f);
}

void ByondValue_SetStr(CByondValue *v, char const *str) {
	if (v) {
		*v = g_env.make_str(str ? str : "");
		g_env.track_incref(v);
	}
}

bool ByondValue_Equals(CByondValue const *a, CByondValue const *b) {
	if (!a || !b) return false;
	if (a->type != b->type) return false;
	if (a->type == kTypeNull) return true;
	if (a->type == kTypeNum) return a->data.num == b->data.num;
	return a->data.ref == b->data.ref;
}

void ByondValue_IncRef(CByondValue const *src) {
	g_env.track_incref(src);
}

void ByondValue_DecRef(CByondValue const *src) {
	g_env.track_decref(src);
}

} // extern "C"

namespace {

void test_runtime_info_and_dmb_cache_invalidation() {
	g_env.reset(516);
	std::string s = consume_ret_str(runtime_info(0, nullptr));
	assert(s.find("\"abi\":\"civ13-native-runtime-v1\"") != std::string::npos);
	assert(s.find("\"byond_major\":516") != std::string::npos);
	assert(s.find("\"byond_build\":1694") != std::string::npos);
	assert(s.find("\"dmb_version\":516") != std::string::npos);
	g_env.assert_no_leaks();

	// Bump DMB version and re-intern strings with shifted IDs to verify cache invalidation + ref-0 datum.
	g_env.reset(517);
	g_env.intern("padding_shift_1");
	g_env.intern("padding_shift_2");
	CByondValue d0 = g_env.make_datum("/obj/test_shifted_ref0", 4, true);
	assert(d0.data.ref == 0);
	CByondValue lst = g_env.make_list(false);
	assert(lst.data.ref == 0);
	g_env.lists[lst.data.ref].entries.push_back({d0, g_env.make_null()});
	CByondValue args[1] = {lst};
	std::string audit = consume_ret_str(audit_refcounts(1, args));
	assert(audit.find("\"alive\":1") != std::string::npos);
	assert(audit.find("\"non_ref\":0") != std::string::npos);
	assert(audit.find("\"/obj/test_shifted_ref0\"") != std::string::npos);
	g_env.assert_no_leaks();
}

void test_audit_refcounts() {
	g_env.reset();
	CByondValue d0 = g_env.make_datum("/obj/item/ref0_sword", 2, true);
	assert(d0.data.ref == 0);
	CByondValue d1 = g_env.make_datum("/obj/item/sword", 3, true);
	CByondValue d2 = g_env.make_datum("/obj/item/sword", 7, true);
	CByondValue d3 = g_env.make_datum("/mob/living/human", 12, true);
	CByondValue dead = g_env.make_datum("/obj/dead", 1, false);
	CByondValue sublist = g_env.make_list(false);

	CByondValue lst = g_env.make_list(false);
	auto &e = g_env.lists[lst.data.ref].entries;
	e.push_back({d0, g_env.make_null()});
	e.push_back({d1, g_env.make_null()});
	e.push_back({d2, g_env.make_null()});
	e.push_back({d3, g_env.make_null()});
	e.push_back({dead, g_env.make_null()});
	e.push_back({g_env.make_str("not_a_ref"), g_env.make_null()});
	e.push_back({g_env.make_num(42.0f), g_env.make_null()});
	e.push_back({sublist, g_env.make_null()});
	e.push_back({g_env.make_null(), g_env.make_null()});

	CByondValue args[2] = {lst, g_env.make_num(100.0f)};
	std::string json = consume_ret_str(audit_refcounts(2, args));
	assert(json.find("\"scanned\":9") != std::string::npos);
	assert(json.find("\"alive\":4") != std::string::npos);
	assert(json.find("\"invalid\":1") != std::string::npos);
	assert(json.find("\"non_ref\":4") != std::string::npos);
	assert(json.find("\"min_refcount\":") != std::string::npos);
	assert(json.find("\"truncated\":false") != std::string::npos);
	assert(json.find("\"/obj/item/ref0_sword\"") != std::string::npos);
	assert(json.find("{\"type\":\"/obj/item/sword\",\"count\":2,") != std::string::npos);
	g_env.assert_no_leaks();

	// Test max_scan truncation + >64 type cap.
	CByondValue many = g_env.make_list(false);
	for (int i = 0; i < 70; ++i) {
		CByondValue item = g_env.make_datum("/datum/t_" + std::to_string(i), 2, true);
		g_env.lists[many.data.ref].entries.push_back({item, g_env.make_null()});
	}
	CByondValue args2[2] = {many, g_env.make_num(70.0f)};
	std::string capped = consume_ret_str(audit_refcounts(2, args2));
	assert(capped.find("\"alive\":70") != std::string::npos);
	assert(capped.find("\"truncated\":true") != std::string::npos);
	g_env.assert_no_leaks();

	// Invalid arg test.
	CByondValue bad[1] = {g_env.make_num(1.0f)};
	std::string err = consume_ret_str(audit_refcounts(1, bad));
	assert(err.find("\"error\"") != std::string::npos);
	g_env.assert_no_leaks();
}

void test_scan_object_refs_and_cycles() {
	g_env.reset();
	// Ref-0 datum as target AND ref-0 list as root!
	CByondValue target = g_env.make_datum("/obj/target_ref0", 5, true);
	assert(target.data.ref == 0);
	CByondValue holder = g_env.make_datum("/datum/holder", 2, true);
	CByondValue decoy = g_env.make_datum("/datum/decoy", 2, true);

	// Skipped virtual field ("loc") must NOT trigger a match.
	g_env.datums[decoy.data.ref].vars["loc"] = target;
	g_env.datums[holder.data.ref].vars["held"] = target;

	// Ref-0 holder test as well (holder_ref0 at datum index 0 would also traverse; test nested ref-0 list).
	CByondValue roots = g_env.make_list(true);
	assert(roots.data.ref == 0);

	// Nested assoc list + self-referential cycle.
	CByondValue leaf = g_env.make_list(true);
	g_env.lists[leaf.data.ref].entries.push_back({g_env.make_str("leak"), target});

	CByondValue branch = g_env.make_list(true);
	g_env.lists[branch.data.ref].entries.push_back({g_env.make_str("inner"), leaf});
	g_env.lists[branch.data.ref].entries.push_back({g_env.make_str("self"), branch});

	g_env.lists[roots.data.ref].entries.push_back({g_env.make_str("branch"), branch});
	g_env.lists[roots.data.ref].entries.push_back({g_env.make_str("holder"), holder});
	g_env.lists[roots.data.ref].entries.push_back({g_env.make_str("decoy"), decoy});

	CByondValue args[4] = {roots, target, g_env.make_num(6.0f), g_env.make_num(512.0f)};
	for (int iter = 0; iter < 5; ++iter) {
		std::string json = consume_ret_str(scan_object_refs(4, args));
		assert(json.find("\"found\":2") != std::string::npos);
		assert(json.find("\"truncated\":false") != std::string::npos);
		assert(json.find("root[holder].held") != std::string::npos);
		assert(json.find("root[branch][inner][leak]") != std::string::npos);
		assert(json.find(".loc") == std::string::npos);
		g_env.assert_no_leaks();
	}

	// Verify ref-0 datum as a holder (traversed from roots).
	g_env.reset();
	CByondValue holder_ref0 = g_env.make_datum("/datum/holder_ref0", 2, true);
	assert(holder_ref0.data.ref == 0);
	CByondValue target2 = g_env.make_datum("/obj/target2", 3, true);
	g_env.datums[holder_ref0.data.ref].vars["held"] = target2;
	CByondValue roots0 = g_env.make_list(false);
	g_env.lists[roots0.data.ref].entries.push_back({holder_ref0, g_env.make_null()});
	CByondValue args0[4] = {roots0, target2, g_env.make_num(6.0f), g_env.make_num(512.0f)};
	std::string json0 = consume_ret_str(scan_object_refs(4, args0));
	assert(json0.find("\"found\":1") != std::string::npos);
	assert(json0.find("root[1].held") != std::string::npos);
	g_env.assert_no_leaks();

	// Slot limit truncation test (also ensures queued items are DecRef'd on early break!).
	CByondValue args_small[4] = {roots0, target2, g_env.make_num(6.0f), g_env.make_num(2.0f)};
	std::string trunc = consume_ret_str(scan_object_refs(4, args_small));
	assert(trunc.find("\"slots\":2") != std::string::npos);
	assert(trunc.find("\"truncated\":true") != std::string::npos);
	g_env.assert_no_leaks();
}

void test_ffi_bounds_and_edge_cases() {
	g_env.reset();
	// Null argument vector must not dereference.
	assert(consume_ret_str(audit_refcounts(2, nullptr)).find("\"error\"") != std::string::npos);
	assert(consume_ret_str(scan_object_refs(2, nullptr)).find("\"error\"") != std::string::npos);
	g_env.assert_no_leaks();

	// NaN / Inf keys and huge numeric bounds must not trigger float->int UB.
	CByondValue target = g_env.make_datum("/obj/edge_target", 2, true);
	CByondValue roots = g_env.make_list(true);
	g_env.lists[roots.data.ref].entries.push_back({g_env.make_num(std::numeric_limits<float>::quiet_NaN()), target});
	g_env.lists[roots.data.ref].entries.push_back({g_env.make_num(std::numeric_limits<float>::infinity()), target});
	g_env.lists[roots.data.ref].entries.push_back({g_env.make_num(1e30f), target});
	CByondValue args[4] = {roots, target, g_env.make_num(std::numeric_limits<float>::quiet_NaN()), g_env.make_num(1e30f)};
	std::string json = consume_ret_str(scan_object_refs(4, args));
	assert(json.find("\"found\":3") != std::string::npos);
	assert(json.find("\"truncated\":false") != std::string::npos);
	assert(json.find("root[1e+30]") != std::string::npos);
	g_env.assert_no_leaks();
}

} // namespace

int main() {
	test_runtime_info_and_dmb_cache_invalidation();
	test_audit_refcounts();
	test_scan_object_refs_and_cycles();
	test_ffi_bounds_and_edge_cases();
	std::printf("test_native_runtime_offline: PASS (total_increfs=%lld, total_decrefs=%lld)\n",
		static_cast<long long>(g_env.total_increfs),
		static_cast<long long>(g_env.total_decrefs));
	return 0;
}
