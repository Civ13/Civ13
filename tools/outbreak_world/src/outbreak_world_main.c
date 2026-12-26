/* tools/outbreak_world/src/outbreak_world_main.c
 * 64-bit native Outbreak world sidecar powered by Sapphire storage & sim kernels.
 *
 * Keeps all square WAL deltas (LZ4 + CRC32C + HashMap), optional Project Zomboid
 * Knox County SPK tile packs (78 x 63 cells of 256 x 256 -> 19,968 x 16,128 tiles),
 * and full-map 624 x 504 virtual dead/heat simulation grids in 64-bit memory so
 * 32-bit BYOND DreamDaemon spends 0 bytes of VA on world persistence or cold state.
 */
#ifndef _WIN32
#define _POSIX_C_SOURCE 200809L
#define _FILE_OFFSET_BITS 64
#endif
#include "outbreak_world.h"

#include <errno.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#ifdef _WIN32
#include <direct.h>
#include <fcntl.h>
#include <io.h>
#include <windows.h>
#else
#include <fcntl.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <unistd.h>
#endif

#define HM_CAP_POW2     524288u /* Covers all 314,496 squares at <60% load */
#define MAX_PAYLOAD_LEN (4u * 1024u * 1024u)
#define SQUARE_SIDE     32u

typedef struct {
	int          opened;
	uint32_t     width;
	uint32_t     height;
	uint32_t     seed;
	uint32_t     squares_x;
	uint32_t     squares_y;
	uint64_t     total_squares;

	/* Crash-safe WAL + Sapphire HashMap + Sapphire LZ4 + Sapphire CRC32C */
	FILE        *wal_fp;
	uint64_t     wal_write_off;
	OwHashMap    index;
	OwHmEntry   *entries;
	uint32_t    *lz4_scratch;
	uint8_t     *io_scratch;
	size_t       io_scratch_cap;
	uint64_t     live_squares;
	uint64_t     puts_count;
	uint64_t     gets_count;

	/* Optional mounted Sapphire SPK archive (Project Zomboid Knox County tile pack) */
	int          spk_loaded;
	uint8_t     *spk_buf;
	size_t       spk_len;
	OwSpkArchive spk_arch;
	uint8_t     *spk_scratch;
	size_t       spk_scratch_cap;

	/* 64-bit simulation arrays for all squares_x * squares_y squares */
	uint32_t    *dead_counts;
	uint32_t    *heat_milli;
	uint32_t    *heat_ts;
} WorldState;

static WorldState g_state;

static uint32_t read_u32_le(const uint8_t *p) {
	return (uint32_t)p[0] | ((uint32_t)p[1] << 8) | ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24);
}
static uint16_t read_u16_le(const uint8_t *p) {
	return (uint16_t)p[0] | ((uint16_t)p[1] << 8);
}
static void write_u32_le(uint8_t *p, uint32_t v) {
	p[0] = (uint8_t)(v & 0xffu);
	p[1] = (uint8_t)((v >> 8) & 0xffu);
	p[2] = (uint8_t)((v >> 16) & 0xffu);
	p[3] = (uint8_t)((v >> 24) & 0xffu);
}

static uint64_t make_square_key(uint32_t cx, uint32_t cy) {
	return (1ULL << 48) | ((uint64_t)cx << 16) | (uint64_t)cy;
}

static void ensure_dirs(const char *path) {
	char tmp[1024];
	size_t n = strlen(path);
	if (n == 0 || n >= sizeof(tmp)) return;
	memcpy(tmp, path, n + 1);
	for (size_t i = 1; i < n; i++) {
		if (tmp[i] == '/' || tmp[i] == '\\') {
			char saved = tmp[i];
			tmp[i] = '\0';
#ifdef _WIN32
			if (!(i == 2 && tmp[1] == ':')) _mkdir(tmp);
#else
			mkdir(tmp, 0755);
#endif
			tmp[i] = saved;
		}
	}
#ifdef _WIN32
	_mkdir(tmp);
#else
	mkdir(tmp, 0755);
#endif
}

static int file_seek64(FILE *fp, uint64_t off) {
#ifdef _WIN32
	return _fseeki64(fp, (__int64)off, SEEK_SET);
#else
	return fseeko(fp, (off_t)off, SEEK_SET);
#endif
}

static uint64_t file_tell64(FILE *fp) {
#ifdef _WIN32
	__int64 p = _ftelli64(fp);
	return p < 0 ? 0 : (uint64_t)p;
#else
	off_t p = ftello(fp);
	return p < 0 ? 0 : (uint64_t)p;
#endif
}

static int file_sync(FILE *fp) {
	if (!fp) return 0;
	if (fflush(fp) != 0) return -1;
#ifdef _WIN32
	HANDLE h = (HANDLE)_get_osfhandle(_fileno(fp));
	if (h != INVALID_HANDLE_VALUE) FlushFileBuffers(h);
	return 0;
#else
	return fsync(fileno(fp));
#endif
}

static int file_truncate64(FILE *fp, uint64_t size) {
	if (!fp) return -1;
	fflush(fp);
#ifdef _WIN32
	return _chsize_s(_fileno(fp), (__int64)size) == 0 ? 0 : -1;
#else
	return ftruncate(fileno(fp), (off_t)size);
#endif
}

static void state_close(WorldState *s) {
	if (s->wal_fp) {
		file_sync(s->wal_fp);
		fclose(s->wal_fp);
		s->wal_fp = NULL;
	}
	free(s->entries); s->entries = NULL;
	free(s->lz4_scratch); s->lz4_scratch = NULL;
	free(s->io_scratch); s->io_scratch = NULL;
	free(s->spk_buf); s->spk_buf = NULL;
	free(s->spk_scratch); s->spk_scratch = NULL;
	free(s->dead_counts); s->dead_counts = NULL;
	free(s->heat_milli); s->heat_milli = NULL;
	free(s->heat_ts); s->heat_ts = NULL;
	memset(s, 0, sizeof(*s));
}

static uint32_t wal_record_crc(uint32_t flags, uint32_t payload_len, const uint8_t *payload) {
	uint8_t prefix[8];
	write_u32_le(prefix, flags);
	write_u32_le(prefix + 4, payload_len);
	uint32_t crc = ow_crc32c_hash(prefix, 8);
	if (payload_len > 0) {
		crc = ow_crc32c_update(crc, payload, payload_len);
	}
	return crc;
}

static int wal_replay(WorldState *s) {
	if (file_seek64(s->wal_fp, 0) != 0) return -1;
	uint64_t off = 0;
	s->live_squares = 0;
	for (;;) {
		OwWalRecHdr hdr;
		size_t got = fread(&hdr, 1, sizeof(hdr), s->wal_fp);
		if (got == 0) break;
		if (got < sizeof(hdr) || hdr.magic != OW_WAL_MAGIC || hdr.payload_len < sizeof(OwKkvSubHdr) || hdr.payload_len > MAX_PAYLOAD_LEN) {
			/* Torn tail after crash: truncate cleanly back to last valid record. */
			file_truncate64(s->wal_fp, off);
			break;
		}
		if (hdr.payload_len > s->io_scratch_cap) {
			uint8_t *p = (uint8_t *)realloc(s->io_scratch, hdr.payload_len);
			if (!p) return -1;
			s->io_scratch = p;
			s->io_scratch_cap = hdr.payload_len;
		}
		if (fread(s->io_scratch, 1, hdr.payload_len, s->wal_fp) != hdr.payload_len) {
			file_truncate64(s->wal_fp, off);
			break;
		}
		uint32_t crc = wal_record_crc(hdr.flags, hdr.payload_len, s->io_scratch);
		if (crc != hdr.crc32c) {
			file_truncate64(s->wal_fp, off);
			break;
		}
		OwKkvSubHdr sub;
		memcpy(&sub, s->io_scratch, sizeof(sub));
		uint64_t prev = 0;
		uint64_t existed = ow_hm_get(&s->index, sub.key, &prev);
		if (hdr.flags == OW_REC_DELETE) {
			if (existed) {
				ow_hm_remove(&s->index, sub.key);
				if (s->live_squares > 0) s->live_squares--;
			}
		} else if (hdr.flags == OW_REC_PUT_RAW || hdr.flags == OW_REC_PUT_LZ4) {
			if (!ow_hm_put(&s->index, sub.key, off)) return -1;
			if (!existed) s->live_squares++;
		}
		off += sizeof(hdr) + hdr.payload_len;
	}
	s->wal_write_off = off;
	return file_seek64(s->wal_fp, off);
}

static int kkv_put_bytes(WorldState *s, uint64_t key, const uint8_t *val, uint32_t val_len) {
	if (!s->opened || !s->wal_fp || val_len > MAX_PAYLOAD_LEN - sizeof(OwKkvSubHdr)) return -1;
	uint64_t bound = ow_lz4_compress_bound(val_len);
	size_t need = sizeof(OwKkvSubHdr) + (size_t)(bound > val_len ? bound : val_len);
	if (need > s->io_scratch_cap) {
		uint8_t *p = (uint8_t *)realloc(s->io_scratch, need);
		if (!p) return -1;
		s->io_scratch = p;
		s->io_scratch_cap = need;
	}
	uint32_t rec_flags = OW_REC_PUT_RAW;
	uint32_t stored_len = val_len;
	if (val_len >= 64) {
		OwLz4CompressConfig cfg;
		cfg.src = (uint64_t)(uintptr_t)val;
		cfg.src_len = val_len;
		cfg.dst = (uint64_t)(uintptr_t)(s->io_scratch + sizeof(OwKkvSubHdr));
		cfg.dst_cap = bound;
		cfg.scratch = (uint64_t)(uintptr_t)s->lz4_scratch;
		uint64_t comp_len = 0;
		if (ow_lz4_compress(&cfg, &comp_len) && comp_len > 0 && comp_len < val_len) {
			rec_flags = OW_REC_PUT_LZ4;
			stored_len = (uint32_t)comp_len;
		}
	}
	if (rec_flags == OW_REC_PUT_RAW && val_len > 0) {
		memcpy(s->io_scratch + sizeof(OwKkvSubHdr), val, val_len);
	}
	OwKkvSubHdr sub;
	sub.key = key;
	sub.uncompressed_len = val_len;
	sub.stored_len = stored_len;
	memcpy(s->io_scratch, &sub, sizeof(sub));

	OwWalRecHdr hdr;
	hdr.magic = OW_WAL_MAGIC;
	hdr.flags = rec_flags;
	hdr.payload_len = (uint32_t)(sizeof(sub) + stored_len);
	hdr.crc32c = wal_record_crc(hdr.flags, hdr.payload_len, s->io_scratch);

	uint64_t rec_off = s->wal_write_off;
	if (file_seek64(s->wal_fp, rec_off) != 0) return -1;
	if (fwrite(&hdr, 1, sizeof(hdr), s->wal_fp) != sizeof(hdr)) return -1;
	if (fwrite(s->io_scratch, 1, hdr.payload_len, s->wal_fp) != hdr.payload_len) return -1;
	fflush(s->wal_fp);

	uint64_t prev = 0;
	uint64_t existed = ow_hm_get(&s->index, key, &prev);
	if (!ow_hm_put(&s->index, key, rec_off)) return -1;
	if (!existed) s->live_squares++;
	s->wal_write_off = rec_off + sizeof(hdr) + hdr.payload_len;
	s->puts_count++;
	return 0;
}

static int kkv_get_bytes(WorldState *s, uint64_t key, uint8_t **out_buf, uint32_t *out_len) {
	*out_buf = NULL;
	*out_len = 0;
	if (!s->opened || !s->wal_fp) return -1;
	uint64_t rec_off = 0;
	if (!ow_hm_get(&s->index, key, &rec_off)) return 0; /* not found */
	if (file_seek64(s->wal_fp, rec_off) != 0) return -1;
	OwWalRecHdr hdr;
	if (fread(&hdr, 1, sizeof(hdr), s->wal_fp) != sizeof(hdr)) return -1;
	if (hdr.magic != OW_WAL_MAGIC || hdr.payload_len < sizeof(OwKkvSubHdr) || hdr.payload_len > MAX_PAYLOAD_LEN) return -1;
	if (hdr.payload_len > s->io_scratch_cap) {
		uint8_t *p = (uint8_t *)realloc(s->io_scratch, hdr.payload_len);
		if (!p) return -1;
		s->io_scratch = p;
		s->io_scratch_cap = hdr.payload_len;
	}
	if (fread(s->io_scratch, 1, hdr.payload_len, s->wal_fp) != hdr.payload_len) return -1;
	if (wal_record_crc(hdr.flags, hdr.payload_len, s->io_scratch) != hdr.crc32c) return -1;

	OwKkvSubHdr sub;
	memcpy(&sub, s->io_scratch, sizeof(sub));
	if (sub.key != key || sub.uncompressed_len > MAX_PAYLOAD_LEN) return -1;
	uint8_t *dst = (uint8_t *)malloc(sub.uncompressed_len ? sub.uncompressed_len : 1);
	if (!dst) return -1;
	if (hdr.flags == OW_REC_PUT_RAW) {
		if (sub.stored_len != sub.uncompressed_len || sizeof(sub) + sub.stored_len > hdr.payload_len) {
			free(dst);
			return -1;
		}
		if (sub.uncompressed_len > 0) memcpy(dst, s->io_scratch + sizeof(sub), sub.uncompressed_len);
	} else if (hdr.flags == OW_REC_PUT_LZ4) {
		uint64_t dec_len = 0;
		OwLz4DecompressReq req;
		req.src = (uint64_t)(uintptr_t)(s->io_scratch + sizeof(sub));
		req.src_len = sub.stored_len;
		req.dst = (uint64_t)(uintptr_t)dst;
		req.dst_cap = sub.uncompressed_len;
		req.out_len = (uint64_t)(uintptr_t)&dec_len;
		if (!ow_lz4_decompress(&req) || dec_len != sub.uncompressed_len) {
			free(dst);
			return -1;
		}
	} else {
		free(dst);
		return -1;
	}
	*out_buf = dst;
	*out_len = sub.uncompressed_len;
	s->gets_count++;
	return 1;
}

static int kkv_del_key(WorldState *s, uint64_t key) {
	if (!s->opened || !s->wal_fp) return -1;
	uint64_t prev = 0;
	if (!ow_hm_get(&s->index, key, &prev)) return 0;
	OwKkvSubHdr sub;
	sub.key = key;
	sub.uncompressed_len = 0;
	sub.stored_len = 0;
	OwWalRecHdr hdr;
	hdr.magic = OW_WAL_MAGIC;
	hdr.flags = OW_REC_DELETE;
	hdr.payload_len = sizeof(sub);
	hdr.crc32c = wal_record_crc(hdr.flags, hdr.payload_len, (const uint8_t *)&sub);
	if (file_seek64(s->wal_fp, s->wal_write_off) != 0) return -1;
	if (fwrite(&hdr, 1, sizeof(hdr), s->wal_fp) != sizeof(hdr)) return -1;
	if (fwrite(&sub, 1, sizeof(sub), s->wal_fp) != sizeof(sub)) return -1;
	fflush(s->wal_fp);
	ow_hm_remove(&s->index, key);
	if (s->live_squares > 0) s->live_squares--;
	s->wal_write_off += sizeof(hdr) + sizeof(sub);
	return 0;
}

static int mount_spk(WorldState *s, const char *spk_path) {
	if (!spk_path || !spk_path[0]) return 0;
	FILE *fp = fopen(spk_path, "rb");
	if (!fp) return -1;
	if (file_seek64(fp, 0) != 0) { fclose(fp); return -1; }
#ifdef _WIN32
	_fseeki64(fp, 0, SEEK_END);
#else
	fseeko(fp, 0, SEEK_END);
#endif
	uint64_t sz = file_tell64(fp);
	if (sz < sizeof(OwSpkHeader) || sz > (1024ULL * 1024ULL * 1024ULL)) { fclose(fp); return -1; }
	file_seek64(fp, 0);
	uint8_t *buf = (uint8_t *)malloc((size_t)sz);
	if (!buf) { fclose(fp); return -1; }
	if (fread(buf, 1, (size_t)sz, fp) != (size_t)sz) { free(buf); fclose(fp); return -1; }
	fclose(fp);

	size_t sc_cap = 256u * 1024u;
	uint8_t *sc = (uint8_t *)malloc(sc_cap);
	if (!sc) { free(buf); return -1; }
	OwSpkArchive arch;
	memset(&arch, 0, sizeof(arch));
	int32_t rc = ow_spk_validate(buf, sz, &arch, sc, sc_cap);
	if (rc != OW_SPK_OK) {
		free(sc);
		free(buf);
		return rc;
	}
	s->spk_buf = buf;
	s->spk_len = (size_t)sz;
	s->spk_arch = arch;
	s->spk_scratch = sc;
	s->spk_scratch_cap = sc_cap;
	s->spk_loaded = 1;
	return 0;
}

static int state_open(WorldState *s, const char *folder, uint32_t width, uint32_t height, uint32_t seed, const char *spk_path) {
	state_close(s);
	if (!folder || !folder[0] || width < SQUARE_SIDE || height < SQUARE_SIDE) return -1;
	ensure_dirs(folder);

	s->width = width;
	s->height = height;
	s->seed = seed;
	s->squares_x = width / SQUARE_SIDE;
	s->squares_y = height / SQUARE_SIDE;
	s->total_squares = (uint64_t)s->squares_x * (uint64_t)s->squares_y;
	if (s->total_squares == 0 || s->total_squares > 4000000ULL) return -1;

	s->entries = (OwHmEntry *)calloc(HM_CAP_POW2, sizeof(OwHmEntry));
	s->lz4_scratch = (uint32_t *)calloc(1024, sizeof(uint32_t));
	s->io_scratch_cap = 65536u;
	s->io_scratch = (uint8_t *)malloc(s->io_scratch_cap);
	s->dead_counts = (uint32_t *)calloc((size_t)s->total_squares, sizeof(uint32_t));
	s->heat_milli = (uint32_t *)calloc((size_t)s->total_squares, sizeof(uint32_t));
	s->heat_ts = (uint32_t *)calloc((size_t)s->total_squares, sizeof(uint32_t));
	if (!s->entries || !s->lz4_scratch || !s->io_scratch || !s->dead_counts || !s->heat_milli || !s->heat_ts) {
		state_close(s);
		return -1;
	}
	if (!ow_hm_init(&s->index, s->entries, HM_CAP_POW2)) {
		state_close(s);
		return -1;
	}

	char wal_path[1024];
	size_t flen = strlen(folder);
	int has_sep = (flen > 0 && (folder[flen - 1] == '/' || folder[flen - 1] == '\\'));
	snprintf(wal_path, sizeof(wal_path), "%s%ssquares.kkv", folder, has_sep ? "" : "/");
	s->wal_fp = fopen(wal_path, "r+b");
	if (!s->wal_fp) s->wal_fp = fopen(wal_path, "w+b");
	if (!s->wal_fp) {
		state_close(s);
		return -1;
	}
	if (wal_replay(s) != 0) {
		state_close(s);
		return -1;
	}
	if (spk_path && spk_path[0]) {
		if (mount_spk(s, spk_path) != 0) {
			state_close(s);
			return -2;
		}
	}
	s->opened = 1;
	return 0;
}

static int spk_read_square(WorldState *s, uint32_t cx, uint32_t cy, uint8_t **out_buf, uint32_t *out_len) {
	*out_buf = NULL;
	*out_len = 0;
	if (!s->spk_loaded) return 0;
	char key[64];
	int klen = snprintf(key, sizeof(key), "sq/%u_%u.bin", cx, cy);
	uint32_t dir_idx = 0;
	if (ow_spk_find(&s->spk_arch, key, (uint64_t)klen, &dir_idx) != OW_SPK_OK) {
		/* Also check 256x256 Project Zomboid cell packing ("cell/<ci>_<cj>.bin") */
		uint32_t ci = cx / 8u;
		uint32_t cj = cy / 8u;
		klen = snprintf(key, sizeof(key), "cell/%u_%u.bin", ci, cj);
		if (ow_spk_find(&s->spk_arch, key, (uint64_t)klen, &dir_idx) != OW_SPK_OK) {
			return 0;
		}
		OwSpkDirEntry dir;
		OwSpkBlobEntry blob;
		if (ow_spk_get_dir(&s->spk_arch, dir_idx, &dir) != OW_SPK_OK) return -1;
		if (ow_spk_get_blob(&s->spk_arch, dir.blob_index, &blob) != OW_SPK_OK) return -1;
		if (blob.logical_bytes < 65536u) return -1;
		uint32_t sub_x = (cx % 8u) * 32u;
		uint32_t sub_y = (cy % 8u) * 32u;
		uint8_t *sq = (uint8_t *)malloc(1024u);
		if (!sq) return -1;
		for (uint32_t row = 0; row < 32u; row++) {
			OwSpkReadRange rr;
			rr.dir_idx = dir_idx;
			rr._pad0 = 0;
			rr.off = (uint64_t)(sub_y + row) * 256u + sub_x;
			rr.dst = (uint64_t)(uintptr_t)(sq + row * 32u);
			rr.len = 32u;
			rr.scratch = (uint64_t)(uintptr_t)s->spk_scratch;
			rr.scratch_cap = s->spk_scratch_cap;
			if (ow_spk_read_range(&s->spk_arch, &rr) != OW_SPK_OK) {
				free(sq);
				return -1;
			}
		}
		*out_buf = sq;
		*out_len = 1024u;
		return 1;
	}
	OwSpkDirEntry dir;
	OwSpkBlobEntry blob;
	if (ow_spk_get_dir(&s->spk_arch, dir_idx, &dir) != OW_SPK_OK) return -1;
	if (ow_spk_get_blob(&s->spk_arch, dir.blob_index, &blob) != OW_SPK_OK) return -1;
	if (blob.logical_bytes > MAX_PAYLOAD_LEN) return -1;
	uint8_t *dst = (uint8_t *)malloc((size_t)(blob.logical_bytes ? blob.logical_bytes : 1));
	if (!dst) return -1;
	OwSpkReadRange rr;
	rr.dir_idx = dir_idx;
	rr._pad0 = 0;
	rr.off = 0;
	rr.dst = (uint64_t)(uintptr_t)dst;
	rr.len = blob.logical_bytes;
	rr.scratch = (uint64_t)(uintptr_t)s->spk_scratch;
	rr.scratch_cap = s->spk_scratch_cap;
	if (ow_spk_read_range(&s->spk_arch, &rr) != OW_SPK_OK) {
		free(dst);
		return -1;
	}
	*out_buf = dst;
	*out_len = (uint32_t)blob.logical_bytes;
	return 1;
}

/* Pack a real Project Zomboid-sized (78 x 63 cells of 256 x 256 = 19,968 x 16,128 tiles)
 * Knox County demo SPK archive using Sapphire's SPK builder + LZ4 + BLAKE3 content dedup! */
static int pack_knox_demo_spk(const char *out_path) {
	const uint32_t cells_x = 78u;
	const uint32_t cells_y = 63u;
	const uint32_t total_cells = cells_x * cells_y; /* 4,914 cells */
	const size_t out_cap = 32u * 1024u * 1024u;
	const size_t work_cap = 4u * 1024u * 1024u;
	uint8_t *out_buf = (uint8_t *)malloc(out_cap);
	uint8_t *work_buf = (uint8_t *)malloc(work_cap);
	uint8_t *cell_buf = (uint8_t *)malloc(65536u);
	if (!out_buf || !work_buf || !cell_buf) {
		free(out_buf); free(work_buf); free(cell_buf);
		return -1;
	}
	OwSpkBuildConfig cfg;
	memset(&cfg, 0, sizeof(cfg));
	cfg.out_buf = (uint64_t)(uintptr_t)out_buf;
	cfg.out_cap = out_cap;
	cfg.work_buf = (uint64_t)(uintptr_t)work_buf;
	cfg.work_cap = work_cap;
	cfg.max_entries = total_cells + 16u;
	cfg.max_blobs = total_cells + 16u;
	cfg.max_chunks = total_cells * 2u + 32u;
	cfg.strings_cap = total_cells * 24u + 4096u;
	cfg.flags = OW_SPK_F_CONTENT_DEDUP;
	cfg.chunk_bytes = 65536u;
	cfg.page_shift = 12u;
	cfg.default_codec = OW_SPK_COMP_LZ4;

	OwSpkBuilder builder;
	memset(&builder, 0, sizeof(builder));
	int32_t rc = ow_spk_build_init(&builder, &cfg);
	if (rc != OW_SPK_OK) {
		fprintf(stderr, "spk_build_init failed: %d\n", rc);
		free(out_buf); free(work_buf); free(cell_buf);
		return -1;
	}

	/* Populate all 78 x 63 Knox County cells (322,043,904 tiles total):
	 * Terrain codes: 1=grass, 2=road, 3=road_center, 4=water (Ohio River north edge),
	 * 5=sand/shore, 6=gravel, 7=concrete/sidewalk, 8=wood_floor, 9=wood_wall.
	 * Dedup folds identical forest cells into a handful of LZ4 blobs! */
	for (uint32_t cj = 0; cj < cells_y; cj++) {
		for (uint32_t ci = 0; ci < cells_x; ci++) {
			uint8_t base = (cj >= 59u) ? 4u : ((cj == 58u) ? 5u : 1u);
			memset(cell_buf, base, 65536u);
			/* Highway 31W (west-east) and Dixie Hwy (north-south) */
			if (cj == 31u || cj == 45u) {
				for (uint32_t y = 124u; y <= 132u; y++) {
					uint8_t code = (y == 128u) ? 3u : ((y == 124u || y == 132u) ? 6u : 2u);
					memset(cell_buf + y * 256u, code, 256u);
				}
			}
			if (ci == 35u || ci == 52u) {
				for (uint32_t y = 0; y < 256u; y++) {
					cell_buf[y * 256u + 124u] = 6u;
					cell_buf[y * 256u + 125u] = 2u;
					cell_buf[y * 256u + 126u] = 2u;
					cell_buf[y * 256u + 127u] = 2u;
					cell_buf[y * 256u + 128u] = 3u;
					cell_buf[y * 256u + 129u] = 2u;
					cell_buf[y * 256u + 130u] = 2u;
					cell_buf[y * 256u + 131u] = 2u;
					cell_buf[y * 256u + 132u] = 6u;
				}
			}
			/* Town grid in Muldraugh (35,31) and West Point (52,45) */
			if ((ci == 35u && cj == 31u) || (ci == 52u && cj == 45u)) {
				for (uint32_t y = 40u; y < 80u; y++) {
					for (uint32_t x = 40u; x < 80u; x++) {
						uint8_t c = (x == 40u || x == 79u || y == 40u || y == 79u) ? 9u : 8u;
						cell_buf[y * 256u + x] = c;
					}
				}
			}
			char path[64];
			int plen = snprintf(path, sizeof(path), "cell/%u_%u.bin", ci, cj);
			OwSpkBuildAddReq req;
			memset(&req, 0, sizeof(req));
			req.path = (uint64_t)(uintptr_t)path;
			req.path_len = (uint64_t)plen;
			req.payload = (uint64_t)(uintptr_t)cell_buf;
			req.payload_len = 65536u;
			req.codec = OW_SPK_COMP_LZ4;
			rc = ow_spk_build_add(&builder, &req);
			if (rc != OW_SPK_OK) {
				fprintf(stderr, "spk_build_add failed at %s: %d\n", path, rc);
				free(out_buf); free(work_buf); free(cell_buf);
				return -1;
			}
		}
	}

	uint64_t file_bytes = 0;
	rc = ow_spk_build_finish(&builder, &file_bytes);
	if (rc != OW_SPK_OK) {
		fprintf(stderr, "spk_build_finish failed: %d\n", rc);
		free(out_buf); free(work_buf); free(cell_buf);
		return -1;
	}
	FILE *fp = fopen(out_path, "wb");
	if (!fp || fwrite(out_buf, 1, (size_t)file_bytes, fp) != (size_t)file_bytes) {
		if (fp) fclose(fp);
		free(out_buf); free(work_buf); free(cell_buf);
		return -1;
	}
	fclose(fp);
	printf("PACKED_KNOX_SPK path=%s cells=%ux%u tiles=%ux%u bytes=%llu\n",
		out_path, cells_x, cells_y, cells_x * 256u, cells_y * 256u, (unsigned long long)file_bytes);
	free(out_buf); free(work_buf); free(cell_buf);
	return 0;
}

static int run_self_test(const char *tmp_dir) {
	ensure_dirs(tmp_dir);
	char spk_path[1024];
	snprintf(spk_path, sizeof(spk_path), "%s/knox_demo.spk", tmp_dir);
	if (pack_knox_demo_spk(spk_path) != 0) {
		fprintf(stderr, "FAIL: pack_knox_demo_spk\n");
		return 1;
	}
	if (state_open(&g_state, tmp_dir, 19968u, 16128u, 424242u, spk_path) != 0) {
		fprintf(stderr, "FAIL: state_open\n");
		return 1;
	}
	/* 1. KKV LZ4 round-trip across multiple squares + reopen recovery */
	const char *sample = "{\"v\":1,\"tiles\":{\"17\":{\"t\":\"/turf/floor/wood\",\"m\":[{\"t\":\"/obj/structure/closet/cabinet\",\"v\":{\"ground_stock\":\"100,100\"}}]},\"18\":{\"t\":\"/turf/floor/wood\"}}}";
	uint32_t slen = (uint32_t)strlen(sample);
	for (uint32_t i = 0; i < 64u; i++) {
		if (kkv_put_bytes(&g_state, make_square_key(i * 9u, i * 7u), (const uint8_t *)sample, slen) != 0) {
			fprintf(stderr, "FAIL: kkv_put_bytes\n");
			return 1;
		}
	}
	file_sync(g_state.wal_fp);
	/* Reopen to verify crash-safe WAL replay */
	if (state_open(&g_state, tmp_dir, 19968u, 16128u, 424242u, spk_path) != 0) {
		fprintf(stderr, "FAIL: state_open replay\n");
		return 1;
	}
	if (g_state.live_squares != 64u) {
		fprintf(stderr, "FAIL: expected 64 live squares after replay, got %llu\n", (unsigned long long)g_state.live_squares);
		return 1;
	}
	uint8_t *got = NULL;
	uint32_t got_len = 0;
	if (kkv_get_bytes(&g_state, make_square_key(90u, 70u), &got, &got_len) != 1 || got_len != slen || memcmp(got, sample, slen) != 0) {
		fprintf(stderr, "FAIL: kkv_get_bytes mismatch\n");
		free(got);
		return 1;
	}
	free(got);

	/* 2. SPK Knox County 19,968 x 16,128 streaming check (Muldraugh cell 35,31 -> square 281,249) */
	uint8_t *sq = NULL;
	uint32_t sq_len = 0;
	if (spk_read_square(&g_state, 35u * 8u + 1u, 31u * 8u + 1u, &sq, &sq_len) != 1 || sq_len != 1024u) {
		fprintf(stderr, "FAIL: spk_read_square Muldraugh\n");
		free(sq);
		return 1;
	}
	if (sq[8u * 32u + 8u] != 9u || sq[9u * 32u + 9u] != 8u) {
		fprintf(stderr, "FAIL: spk tile mismatch (%u, %u)\n", sq[8u * 32u + 8u], sq[9u * 32u + 9u]);
		free(sq);
		return 1;
	}
	free(sq);

	/* 3. Sapphire 64-bit dead sum & hottest square spatial scan */
	g_state.dead_counts[100u + 200u * g_state.squares_x] = 35u;
	g_state.dead_counts[623u + 503u * g_state.squares_x] = 65u;
	uint64_t dsum = ow_dead_sum(g_state.dead_counts, g_state.total_squares);
	if (dsum != 100u) {
		fprintf(stderr, "FAIL: ow_dead_sum=%llu expected 100\n", (unsigned long long)dsum);
		return 1;
	}
	g_state.heat_milli[250u + 250u * g_state.squares_x] = 42000u;
	g_state.heat_milli[253u + 249u * g_state.squares_x] = 95000u;
	OwHotScanReq hreq = { (uint64_t)(uintptr_t)g_state.heat_milli, g_state.squares_x, 240u, 240u, 260u, 260u, 0u };
	uint64_t hres = ow_hottest_scan(&hreq);
	uint32_t bh = (uint32_t)(hres >> 32);
	uint32_t bx = (uint32_t)((hres >> 16) & 0xffffu);
	uint32_t by = (uint32_t)(hres & 0xffffu);
	if (bh != 95000u || bx != 253u || by != 249u) {
		fprintf(stderr, "FAIL: ow_hottest_scan bh=%u bx=%u by=%u\n", bh, bx, by);
		return 1;
	}
	state_close(&g_state);
	printf("PASS outbreak_world self-test: KKV+LZ4+WAL replay(64), SPK Knox 78x63(19968x16128), dead_sum=%llu, hottest=(%u,%u,%u)\n",
		(unsigned long long)dsum, bx, by, bh);
	return 0;
}

/* ---------- Binary framed IPC loop on stdin / stdout ---------- */

static int read_exact(void *buf, size_t n) {
	uint8_t *p = (uint8_t *)buf;
	while (n > 0) {
		size_t got = fread(p, 1, n, stdin);
		if (got == 0) return 0;
		p += got;
		n -= got;
	}
	return 1;
}

static int write_reply(uint8_t status, const void *data, uint32_t len) {
	uint8_t hdr[5];
	hdr[0] = status;
	write_u32_le(hdr + 1, len);
	if (fwrite(hdr, 1, 5, stdout) != 5) return 0;
	if (len > 0 && fwrite(data, 1, len, stdout) != len) return 0;
	fflush(stdout);
	return 1;
}

static int write_reply_str(uint8_t status, const char *s) {
	return write_reply(status, s, (uint32_t)strlen(s));
}

static uint32_t decay_heat(uint32_t val, uint32_t prev_ts, uint32_t now_ds, uint32_t half_life_ds) {
	if (val == 0 || now_ds <= prev_ts || half_life_ds == 0) return val;
	double dt = (double)(now_ds - prev_ts) / (double)half_life_ds;
	if (dt >= 30.0) return 0;
	return (uint32_t)((double)val * pow(2.0, -dt));
}

int main(int argc, char **argv) {
	if (argc >= 3 && strcmp(argv[1], "--pack-knox-demo") == 0) {
		return pack_knox_demo_spk(argv[2]) == 0 ? 0 : 1;
	}
	if (argc >= 3 && strcmp(argv[1], "--self-test") == 0) {
		return run_self_test(argv[2]);
	}

#ifdef _WIN32
	_setmode(_fileno(stdin), _O_BINARY);
	_setmode(_fileno(stdout), _O_BINARY);
#endif

	uint8_t *req_buf = NULL;
	size_t req_cap = 0;

	for (;;) {
		uint8_t hdr[5];
		if (!read_exact(hdr, 5)) break;
		uint8_t op = hdr[0];
		uint32_t len = read_u32_le(hdr + 1);
		if (len > MAX_PAYLOAD_LEN) {
			write_reply_str(OW_STATUS_ERR, "ERR:payload too large");
			break;
		}
		if (len > req_cap) {
			uint8_t *p = (uint8_t *)realloc(req_buf, len ? len : 1);
			if (!p) {
				write_reply_str(OW_STATUS_ERR, "ERR:oom");
				break;
			}
			req_buf = p;
			req_cap = len;
		}
		if (len > 0 && !read_exact(req_buf, len)) break;

		if (op == OW_OP_PING) {
			write_reply_str(OW_STATUS_OK, OW_SIDECAR_IDENTITY);
		} else if (op == OW_OP_OPEN) {
			if (len < 16u) {
				write_reply_str(OW_STATUS_ERR, "ERR:short open");
				continue;
			}
			uint32_t w = read_u32_le(req_buf + 0);
			uint32_t h = read_u32_le(req_buf + 4);
			uint32_t seed = read_u32_le(req_buf + 8);
			uint16_t flen = read_u16_le(req_buf + 12);
			uint16_t slen = read_u16_le(req_buf + 14);
			if (16u + flen + slen > len) {
				write_reply_str(OW_STATUS_ERR, "ERR:bad open lengths");
				continue;
			}
			char folder[1024];
			char spk_path[1024];
			if (flen >= sizeof(folder) || slen >= sizeof(spk_path)) {
				write_reply_str(OW_STATUS_ERR, "ERR:path too long");
				continue;
			}
			memcpy(folder, req_buf + 16u, flen);
			folder[flen] = '\0';
			memcpy(spk_path, req_buf + 16u + flen, slen);
			spk_path[slen] = '\0';
			int rc = state_open(&g_state, folder, w, h, seed, spk_path[0] ? spk_path : NULL);
			if (rc != 0) {
				char msg[128];
				snprintf(msg, sizeof(msg), "ERR:open failed rc=%d", rc);
				write_reply_str(OW_STATUS_ERR, msg);
			} else {
				char resp[256];
				snprintf(resp, sizeof(resp),
					"{\"ok\":1,\"width\":%u,\"height\":%u,\"squares_x\":%u,\"squares_y\":%u,\"live\":%llu,\"spk\":%d,\"spk_entries\":%u}",
					g_state.width, g_state.height, g_state.squares_x, g_state.squares_y,
					(unsigned long long)g_state.live_squares,
					g_state.spk_loaded, g_state.spk_loaded ? g_state.spk_arch.hdr.dir_count : 0u);
				write_reply_str(OW_STATUS_OK, resp);
			}
		} else if (op == OW_OP_PUT_SQUARE) {
			if (len < 8u || !g_state.opened) {
				write_reply_str(OW_STATUS_ERR, "ERR:not open or short put");
				continue;
			}
			uint32_t cx = read_u32_le(req_buf);
			uint32_t cy = read_u32_le(req_buf + 4);
			if (kkv_put_bytes(&g_state, make_square_key(cx, cy), req_buf + 8, len - 8u) == 0) {
				write_reply_str(OW_STATUS_OK, "OK");
			} else {
				write_reply_str(OW_STATUS_ERR, "ERR:kkv put failed");
			}
		} else if (op == OW_OP_GET_SQUARE) {
			if (len < 8u || !g_state.opened) {
				write_reply_str(OW_STATUS_ERR, "ERR:not open or short get");
				continue;
			}
			uint32_t cx = read_u32_le(req_buf);
			uint32_t cy = read_u32_le(req_buf + 4);
			uint8_t *val = NULL;
			uint32_t vlen = 0;
			int rc = kkv_get_bytes(&g_state, make_square_key(cx, cy), &val, &vlen);
			if (rc == 1) {
				write_reply(OW_STATUS_OK, val, vlen);
				free(val);
			} else if (rc == 0) {
				write_reply(OW_STATUS_NOT_FOUND, NULL, 0);
			} else {
				write_reply_str(OW_STATUS_ERR, "ERR:kkv get failed");
			}
		} else if (op == OW_OP_DEL_SQUARE) {
			if (len < 8u || !g_state.opened) {
				write_reply_str(OW_STATUS_ERR, "ERR:not open");
				continue;
			}
			uint32_t cx = read_u32_le(req_buf);
			uint32_t cy = read_u32_le(req_buf + 4);
			if (kkv_del_key(&g_state, make_square_key(cx, cy)) == 0) {
				write_reply_str(OW_STATUS_OK, "OK");
			} else {
				write_reply_str(OW_STATUS_ERR, "ERR:kkv del failed");
			}
		} else if (op == OW_OP_FLUSH) {
			if (!g_state.opened || file_sync(g_state.wal_fp) != 0) {
				write_reply_str(OW_STATUS_ERR, "ERR:flush failed");
			} else {
				write_reply_str(OW_STATUS_OK, "OK");
			}
		} else if (op == OW_OP_SIM_SET_DEAD) {
			if (len < 12u || !g_state.opened) { write_reply_str(OW_STATUS_ERR, "ERR:bad dead set"); continue; }
			uint32_t cx = read_u32_le(req_buf), cy = read_u32_le(req_buf + 4), cnt = read_u32_le(req_buf + 8);
			if (cx >= g_state.squares_x || cy >= g_state.squares_y) { write_reply_str(OW_STATUS_ERR, "ERR:oob"); continue; }
			g_state.dead_counts[(uint64_t)cy * g_state.squares_x + cx] = cnt;
			write_reply_str(OW_STATUS_OK, "OK");
		} else if (op == OW_OP_SIM_GET_DEAD) {
			if (len < 8u || !g_state.opened) { write_reply_str(OW_STATUS_ERR, "ERR:bad dead get"); continue; }
			uint32_t cx = read_u32_le(req_buf), cy = read_u32_le(req_buf + 4);
			uint8_t out[4];
			uint32_t v = (cx < g_state.squares_x && cy < g_state.squares_y) ? g_state.dead_counts[(uint64_t)cy * g_state.squares_x + cx] : 0u;
			write_u32_le(out, v);
			write_reply(OW_STATUS_OK, out, 4u);
		} else if (op == OW_OP_SIM_WARM) {
			if (len < 20u || !g_state.opened) { write_reply_str(OW_STATUS_ERR, "ERR:bad warm"); continue; }
			uint32_t cx = read_u32_le(req_buf), cy = read_u32_le(req_buf + 4);
			uint32_t amt = read_u32_le(req_buf + 8), now_ds = read_u32_le(req_buf + 12), half_ds = read_u32_le(req_buf + 16);
			if (cx >= g_state.squares_x || cy >= g_state.squares_y) { write_reply_str(OW_STATUS_ERR, "ERR:oob"); continue; }
			uint64_t idx = (uint64_t)cy * g_state.squares_x + cx;
			uint32_t cur = decay_heat(g_state.heat_milli[idx], g_state.heat_ts[idx], now_ds, half_ds);
			uint64_t sum = (uint64_t)cur + (uint64_t)amt;
			g_state.heat_milli[idx] = sum > 0xffffffffULL ? 0xffffffffu : (uint32_t)sum;
			g_state.heat_ts[idx] = now_ds;
			uint8_t out[4];
			write_u32_le(out, g_state.heat_milli[idx]);
			write_reply(OW_STATUS_OK, out, 4u);
		} else if (op == OW_OP_SIM_HOTTEST) {
			if (len < 20u || !g_state.opened) { write_reply_str(OW_STATUS_ERR, "ERR:bad hottest"); continue; }
			uint32_t cx = read_u32_le(req_buf), cy = read_u32_le(req_buf + 4);
			uint32_t rad = read_u32_le(req_buf + 8), now_ds = read_u32_le(req_buf + 12), half_ds = read_u32_le(req_buf + 16);
			uint32_t x0 = cx > rad ? cx - rad : 0u;
			uint32_t y0 = cy > rad ? cy - rad : 0u;
			uint32_t x1 = cx + rad < g_state.squares_x ? cx + rad : g_state.squares_x - 1u;
			uint32_t y1 = cy + rad < g_state.squares_y ? cy + rad : g_state.squares_y - 1u;
			/* Decay cells in the query window before invoking Sapphire ow_hottest_scan */
			for (uint32_t y = y0; y <= y1; y++) {
				uint64_t row = (uint64_t)y * g_state.squares_x;
				for (uint32_t x = x0; x <= x1; x++) {
					uint64_t idx = row + x;
					if (g_state.heat_milli[idx] && g_state.heat_ts[idx] < now_ds) {
						g_state.heat_milli[idx] = decay_heat(g_state.heat_milli[idx], g_state.heat_ts[idx], now_ds, half_ds);
						g_state.heat_ts[idx] = now_ds;
					}
				}
			}
			OwHotScanReq hreq = { (uint64_t)(uintptr_t)g_state.heat_milli, g_state.squares_x, x0, y0, x1, y1, 0u };
			uint64_t res = ow_hottest_scan(&hreq);
			uint8_t out[12];
			write_u32_le(out + 0, (uint32_t)((res >> 16) & 0xffffu));
			write_u32_le(out + 4, (uint32_t)(res & 0xffffu));
			write_u32_le(out + 8, (uint32_t)(res >> 32));
			write_reply(OW_STATUS_OK, out, 12u);
		} else if (op == OW_OP_SPK_SQUARE) {
			if (len < 8u || !g_state.opened) { write_reply_str(OW_STATUS_ERR, "ERR:not open"); continue; }
			uint32_t cx = read_u32_le(req_buf), cy = read_u32_le(req_buf + 4);
			uint8_t *sq = NULL;
			uint32_t sq_len = 0;
			int rc = spk_read_square(&g_state, cx, cy, &sq, &sq_len);
			if (rc == 1) {
				write_reply(OW_STATUS_OK, sq, sq_len);
				free(sq);
			} else if (rc == 0) {
				write_reply(OW_STATUS_NOT_FOUND, NULL, 0);
			} else {
				write_reply_str(OW_STATUS_ERR, "ERR:spk read failed");
			}
		} else if (op == OW_OP_STATS) {
			uint64_t dsum = g_state.opened ? ow_dead_sum(g_state.dead_counts, g_state.total_squares) : 0ULL;
			char resp[320];
			snprintf(resp, sizeof(resp),
				"{\"opened\":%d,\"width\":%u,\"height\":%u,\"live_squares\":%llu,\"puts\":%llu,\"gets\":%llu,\"wal_bytes\":%llu,\"spk_loaded\":%d,\"spk_entries\":%u,\"dead_total\":%llu}",
				g_state.opened, g_state.width, g_state.height,
				(unsigned long long)g_state.live_squares,
				(unsigned long long)g_state.puts_count,
				(unsigned long long)g_state.gets_count,
				(unsigned long long)g_state.wal_write_off,
				g_state.spk_loaded,
				g_state.spk_loaded ? g_state.spk_arch.hdr.dir_count : 0u,
				(unsigned long long)dsum);
			write_reply_str(OW_STATUS_OK, resp);
		} else if (op == OW_OP_QUIT) {
			state_close(&g_state);
			write_reply_str(OW_STATUS_OK, "OK");
			break;
		} else {
			write_reply_str(OW_STATUS_ERR, "ERR:unknown op");
		}
	}

	free(req_buf);
	state_close(&g_state);
	return 0;
}
