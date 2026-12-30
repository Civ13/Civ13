/* tools/outbreak_world/src/outbreak_world.h
 * Shared binary IPC protocol and exact Sapphire C-ABI layout declarations.
 */
#ifndef CIV13_OUTBREAK_WORLD_H
#define CIV13_OUTBREAK_WORLD_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#define OW_ABI_TAG            "civ13-outbreak-world-v1"
#define OW_PROTOCOL_REV       5u
#define OW_SIDECAR_IDENTITY   "outbreak-world-sapphire-v1"

/* Dynamic large-payload framing limits: dense town square JSON up to 4 MiB. */
#define OW_MAX_SQUARE_BYTES   (4u * 1024u * 1024u)
#define OW_MAX_FRAME_BYTES    (OW_MAX_SQUARE_BYTES + 64u * 1024u)
#define OW_MAX_RECORD_PAYLOAD (OW_MAX_SQUARE_BYTES + (OW_MAX_SQUARE_BYTES >> 8) + 128u)

/* Binary IPC opcodes: [u8 op][u32 len][payload...] -> [u8 status][u32 len][payload...] */
enum {
	OW_OP_PING                 = 1,
	OW_OP_OPEN                 = 2,
	OW_OP_PUT_SQUARE           = 3,
	OW_OP_GET_SQUARE           = 4,
	OW_OP_DEL_SQUARE           = 5,
	OW_OP_FLUSH                = 6,
	OW_OP_SIM_SET_DEAD         = 7,
	OW_OP_SIM_GET_DEAD         = 8,
	OW_OP_SIM_WARM             = 9,
	OW_OP_SIM_HOTTEST          = 10,
	OW_OP_SPK_SQUARE           = 11,
	OW_OP_STATS                = 12,
	OW_OP_QUIT                 = 13,
	/* Protocol rev 2 extensions (100% v1 backward compatible) */
	OW_OP_COMPACT              = 14,
	OW_OP_SIM_ADD_DEAD_DELTA   = 15,
	OW_OP_SIM_GET_DEAD_DELTA   = 16,
	OW_OP_SIM_DEAD_DELTAS_DUMP = 17,
	OW_OP_SIM_DEAD_DELTAS_LOAD = 18,
	OW_OP_SIM_HEAT_GET         = 19,
	OW_OP_SIM_HEAT_DECAY_ALL   = 20,
	OW_OP_SIM_DEAD_COME_BACK   = 21,
	OW_OP_SPK_SQUARE_META      = 22,
	OW_OP_SIM_HEAT_SET         = 23,
	OW_OP_SIM_DEAD_SUM_RECT    = 24,
	OW_OP_SIM_HORDE_PULL       = 25,
	/* Protocol rev 3 batched sim extensions (100% v1/v2 backward compatible) */
	OW_OP_SIM_HEAT_BATCH       = 26,
	OW_OP_SIM_WARM_BATCH       = 27,
	OW_OP_SIM_HORDE_PULL_DELTAS = 28,
	/* Protocol rev 4 binary SPK square metadata (zero JSON encode/decode) */
	OW_OP_SPK_SQUARE_META_BIN  = 29,
	/* Protocol rev 5 64-bit Sapphire batched ground_hash kernel */
	OW_OP_SIM_HASH_BATCH       = 30
};

enum {
	OW_STATUS_OK        = 0,
	OW_STATUS_NOT_FOUND = 1,
	OW_STATUS_ERR       = 2
};

/* On-disk WAL / KKV constants matching std/storage/wal.asm & std/storage/kkv.asm */
#define OW_WAL_MAGIC       0x314C4157u /* "WAL1" */
#define OW_REC_PUT_RAW     1u
#define OW_REC_PUT_LZ4     2u
#define OW_REC_DELETE      3u

/* SPK constants matching std/storage/spk.asm */
#define OW_SPK_OK              0
#define OW_SPK_COMP_NONE       0
#define OW_SPK_COMP_LZ4        1
#define OW_SPK_F_CONTENT_DEDUP 1u
#define OW_SPK_LZ4_SCRATCH     4096u
#define OW_SPK_BLAKE3_CTX      1872u

/* Real Project Zomboid 256 x 256 multi-layer binary cell ("PZMC") stored inside .spk */
#define OW_PZMC_MAGIC          0x434D5A50u /* "PZMC" */
#define OW_PZMC_VERSION        1u
#define OW_PZMC_CELL_SIDE      256u
#define OW_PZMC_PLANE_BYTES    (OW_PZMC_CELL_SIDE * OW_PZMC_CELL_SIDE) /* 65,536 */
#define OW_PZMC_L_TERRAIN      (1u << 0)
#define OW_PZMC_L_ROOF_FLAGS   (1u << 1)
#define OW_PZMC_L_PROPS        (1u << 2)
#define OW_PZMC_L_STOREYS      (1u << 3)

typedef struct {
	uint32_t magic;
	uint16_t version;
	uint16_t cell_size;
	uint32_t layer_mask;
	uint32_t terrain_off;
	uint32_t roof_flags_off;
	uint32_t props_off;
	uint32_t props_count;
	uint32_t storeys_off;
	uint32_t storeys_count;
	uint32_t reserved;
} OwPzmcHeader;

typedef struct {
	uint8_t  local_x;
	uint8_t  local_y;
	uint16_t prop_id;
	uint8_t  dir_flags;
	uint8_t  loot_table;
	uint8_t  loot_tier;
	uint8_t  storey;
} OwPzmcPropRec;

#if defined(__STDC_VERSION__) && __STDC_VERSION__ >= 201112L
_Static_assert(sizeof(OwPzmcHeader) == 40, "PzmcHeader size mismatch");
_Static_assert(sizeof(OwPzmcPropRec) == 8, "PzmcPropRec size mismatch");
#endif

#if defined(__x86_64__) || defined(_M_X64)

typedef struct {
	uint64_t key;
	uint64_t val;
	uint64_t state;
} OwHmEntry;

typedef struct {
	uint64_t entries;
	uint64_t cap_mask;
	uint64_t len;
	uint64_t tombstones;
} OwHashMap;

typedef struct {
	uint64_t src;
	uint64_t src_len;
	uint64_t dst;
	uint64_t dst_cap;
	uint64_t scratch;
} OwLz4CompressConfig;

typedef struct {
	uint64_t src;
	uint64_t src_len;
	uint64_t dst;
	uint64_t dst_cap;
	uint64_t out_len;
} OwLz4DecompressReq;

typedef struct {
	uint64_t heat;
	uint32_t width_sq;
	uint32_t x0;
	uint32_t y0;
	uint32_t x1;
	uint32_t y1;
	uint32_t _pad0;
} OwHotScanReq;

typedef struct {
	uint64_t heat;
	uint64_t ts;
	uint64_t inv_half_q32;
	uint32_t max_dt;
	uint32_t now_ds;
	uint32_t min_keep;
	uint32_t width_sq;
	uint32_t x0;
	uint32_t y0;
	uint32_t x1;
	uint32_t y1;
	uint64_t _pad0;
} OwHeatDecayReq;

typedef struct {
	uint64_t dead;
	uint32_t width_sq;
	uint32_t height_sq;
	uint32_t center_x;
	uint32_t center_y;
	uint32_t rings;
	uint32_t share_q16;
} OwHordePullReq;

typedef struct {
	uint64_t dead_moved;
	uint64_t heat_milli;
	uint64_t home_mask;
	uint64_t total_sq;
	uint32_t return_q16;
	uint32_t rng_state;
} OwDeadReturnReq;

typedef struct {
	uint64_t ab_pairs;
	uint64_t out_hashes;
	uint64_t count;
	uint32_t seed;
	uint32_t salt;
} OwHashBatchReq;

typedef struct {
	uint32_t magic;
	uint16_t format_version;
	uint8_t  page_shift;
	uint8_t  default_codec;
	uint32_t flags;
	uint32_t chunk_bytes;
	uint64_t meta_off;
	uint64_t meta_bytes;
	uint64_t payload_off;
	uint64_t payload_bytes;
	uint64_t file_bytes;
	uint32_t dir_count;
	uint32_t header_crc32c;
} OwSpkHeader;

typedef struct {
	uint64_t dir_off;
	uint64_t blobs_off;
	uint64_t chunks_off;
	uint64_t strings_off;
	uint64_t strings_bytes;
	uint32_t blob_count;
	uint32_t chunk_count;
	uint16_t pack_tier;
	uint16_t reserved0;
	uint32_t reserved1;
	uint32_t meta_crc32c;
	uint32_t reserved2;
} OwSpkMetaHeader;

typedef struct {
	uint64_t path_hash64;
	uint32_t path_str_off;
	uint16_t path_str_len;
	uint16_t asset_magic_kind;
	uint32_t blob_index;
	uint32_t flags;
} OwSpkDirEntry;

typedef struct {
	uint8_t  blake3_256[32];
	uint64_t logical_bytes;
	uint64_t payload_off;
	uint64_t stored_bytes;
	uint32_t first_chunk;
	uint32_t chunk_count;
	uint8_t  codec;
	uint8_t  flags;
	uint16_t reserved0;
	uint32_t reserved1;
} OwSpkBlobEntry;

typedef struct {
	OwSpkHeader     hdr;
	OwSpkMetaHeader meta;
	uint64_t        data;
	uint64_t        len;
} OwSpkArchive;

typedef struct {
	uint32_t dir_idx;
	uint32_t _pad0;
	uint64_t off;
	uint64_t dst;
	uint64_t len;
	uint64_t scratch;
	uint64_t scratch_cap;
} OwSpkReadRange;

typedef struct {
	uint64_t out_buf;
	uint64_t out_cap;
	uint64_t work_buf;
	uint64_t work_cap;
	uint32_t max_entries;
	uint32_t max_blobs;
	uint32_t max_chunks;
	uint32_t strings_cap;
	uint32_t flags;
	uint32_t chunk_bytes;
	uint16_t pack_tier;
	uint8_t  page_shift;
	uint8_t  default_codec;
	uint8_t  corphish_tier;
	uint8_t  corphish_facade;
	uint16_t _pad0;
} OwSpkBuildConfig;

typedef struct {
	uint64_t path;
	uint64_t path_len;
	uint64_t payload;
	uint64_t payload_len;
	uint16_t asset_magic_kind;
	uint8_t  codec;
	uint8_t  align_page;
	uint8_t  corphish_tier;
	uint8_t  corphish_facade;
	uint8_t  blob_flags;
	uint8_t  _pad0;
} OwSpkBuildAddReq;

typedef struct {
	uint64_t out_buf;
	uint64_t out_cap;
	uint64_t payload_off;
	uint64_t payload_cur;
	uint64_t dirs;
	uint64_t blobs;
	uint64_t chunks;
	uint64_t strings;
	uint64_t enc_scratch;
	uint64_t enc_cap;
	uint64_t b3_ctx;
	uint32_t dir_count;
	uint32_t dir_cap;
	uint32_t blob_count;
	uint32_t blob_cap;
	uint32_t chunk_count;
	uint32_t chunk_cap;
	uint32_t strings_len;
	uint32_t strings_cap;
	uint32_t flags;
	uint32_t chunk_bytes;
	uint16_t pack_tier;
	uint8_t  page_shift;
	uint8_t  default_codec;
	uint8_t  corphish_tier;
	uint8_t  corphish_facade;
	uint16_t _pad0;
} OwSpkBuilder;

typedef struct {
	uint32_t magic;
	uint32_t flags;
	uint32_t payload_len;
	uint32_t crc32c;
} OwWalRecHdr;

typedef struct {
	uint64_t key;
	uint32_t uncompressed_len;
	uint32_t stored_len;
} OwKkvSubHdr;

#if defined(__STDC_VERSION__) && __STDC_VERSION__ >= 201112L
_Static_assert(sizeof(OwHmEntry) == 24, "HmEntry size mismatch");
_Static_assert(sizeof(OwHashMap) == 32, "HashMap size mismatch");
_Static_assert(sizeof(OwLz4CompressConfig) == 40, "Lz4CompressConfig size mismatch");
_Static_assert(sizeof(OwLz4DecompressReq) == 40, "Lz4DecompressReq size mismatch");
_Static_assert(sizeof(OwHotScanReq) == 32, "HotScanReq size mismatch");
_Static_assert(sizeof(OwHeatDecayReq) == 64, "HeatDecayReq size mismatch");
_Static_assert(sizeof(OwHordePullReq) == 32, "HordePullReq size mismatch");
_Static_assert(sizeof(OwDeadReturnReq) == 40, "DeadReturnReq size mismatch");
_Static_assert(sizeof(OwSpkHeader) == 64, "SpkHeader size mismatch");
_Static_assert(sizeof(OwSpkMetaHeader) == 64, "SpkMetaHeader size mismatch");
_Static_assert(sizeof(OwSpkDirEntry) == 24, "SpkDirEntry size mismatch");
_Static_assert(sizeof(OwSpkBlobEntry) == 72, "SpkBlobEntry size mismatch");
_Static_assert(sizeof(OwSpkArchive) == 144, "SpkArchive size mismatch");
_Static_assert(sizeof(OwSpkReadRange) == 48, "SpkReadRange size mismatch");
_Static_assert(sizeof(OwSpkBuildConfig) == 64, "SpkBuildConfig size mismatch");
_Static_assert(sizeof(OwSpkBuildAddReq) == 40, "SpkBuildAddReq size mismatch");
_Static_assert(sizeof(OwSpkBuilder) == 136, "SpkBuilder size mismatch");
_Static_assert(sizeof(OwWalRecHdr) == 16, "WalRecHdr size mismatch");
_Static_assert(sizeof(OwKkvSubHdr) == 16, "KkvSubHdr size mismatch");
_Static_assert(sizeof(OwHashBatchReq) == 32, "HashBatchReq size mismatch");
#endif

/* Sapphire exported symbols from world_store.asm */
uint64_t ow_hm_init(OwHashMap *hm, OwHmEntry *entries, uint64_t cap_pow2);
uint64_t ow_hm_get(const OwHashMap *hm, uint64_t key, uint64_t *out_val);
uint64_t ow_hm_put(OwHashMap *hm, uint64_t key, uint64_t val);
uint64_t ow_hm_remove(OwHashMap *hm, uint64_t key);
void     ow_hm_clear(OwHashMap *hm);
uint64_t ow_hm_next_entry(const OwHashMap *hm, uint64_t *cursor, uint64_t *out_key, uint64_t *out_val);
uint64_t ow_hm_rehash(OwHashMap *hm, OwHmEntry *new_entries, uint64_t new_cap);
uint64_t ow_lz4_compress_bound(uint64_t src_len);
uint64_t ow_lz4_compress(const OwLz4CompressConfig *cfg, uint64_t *out_len);
uint64_t ow_lz4_decompress(const OwLz4DecompressReq *req);
uint32_t ow_crc32c_hash(const void *src, uint64_t len);
uint32_t ow_crc32c_update(uint32_t crc, const void *src, uint64_t len);
int32_t  ow_spk_validate(const void *data, uint64_t len, OwSpkArchive *out_arch, void *scratch, uint64_t scratch_cap);
int32_t  ow_spk_get_dir(const OwSpkArchive *arch, uint32_t dir_idx, OwSpkDirEntry *out_dir);
int32_t  ow_spk_get_blob(const OwSpkArchive *arch, uint32_t blob_idx, OwSpkBlobEntry *out_blob);
int32_t  ow_spk_find(const OwSpkArchive *arch, const char *path, uint64_t path_len, uint32_t *out_dir_idx);
int32_t  ow_spk_slice_raw(const OwSpkArchive *arch, uint32_t dir_idx, const uint8_t **out_ptr, uint64_t *out_len);
int32_t  ow_spk_read_range(const OwSpkArchive *arch, const OwSpkReadRange *req);
int32_t  ow_spk_build_init(OwSpkBuilder *b, const OwSpkBuildConfig *cfg);
int32_t  ow_spk_build_add(OwSpkBuilder *b, const OwSpkBuildAddReq *req);
int32_t  ow_spk_build_finish(OwSpkBuilder *b, uint64_t *out_file_bytes);
uint64_t ow_dead_sum(const uint32_t *counts, uint64_t len);
uint64_t ow_dead_range_sum(const OwHotScanReq *req);
uint64_t ow_dead_sum_rect(const OwHotScanReq *req);
int64_t  ow_dead_delta_sum(const int32_t *deltas, uint64_t len);
uint64_t ow_dead_come_back(const OwDeadReturnReq *req);
uint64_t ow_hottest_scan(const OwHotScanReq *req);
uint64_t ow_heat_decay_rect(const OwHeatDecayReq *req);
uint64_t ow_heat_decay_batch(const OwHeatDecayReq *req);
uint64_t ow_horde_pull_ring(const OwHordePullReq *req);
uint64_t ow_ground_hash_batch(const OwHashBatchReq *req);

#else /* 32-bit x86 shim declarations matching std/i386/proc.asm */

#define OW_DETACHED_STDIO_INHERIT 1u

typedef struct {
	uint32_t handle;
	uint32_t pid;
	uint32_t session;
	uint32_t status;
	uint32_t exit_code;
	uint32_t reserved0;
	uint32_t reserved1;
} OwDetachedProc;

typedef struct {
	const char  *path;
	const char  *argv;
	const char  *env;
	const char  *cwd;
	uint32_t     stdin_h;
	uint32_t     stdout_h;
	uint32_t     stderr_h;
	uint32_t     flags;
	uint32_t     reserved;
} OwDetachedSpawn;

int32_t sapphire_detached_query(OwDetachedProc *out);
int32_t sapphire_spawn_detached(const OwDetachedSpawn *options, OwDetachedProc *out);
int32_t sapphire_detached_close(OwDetachedProc *process);

#endif

#ifdef __cplusplus
}
#endif

#endif /* CIV13_OUTBREAK_WORLD_H */
