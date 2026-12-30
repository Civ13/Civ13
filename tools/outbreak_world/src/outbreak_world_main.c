/* tools/outbreak_world/src/outbreak_world_main.c
 * 64-bit native Outbreak world sidecar powered by Sapphire storage & sim kernels.
 *
 * Keeps all square WAL deltas (LZ4 + CRC32C + HashMap + atomic WAL compaction),
 * optional Project Zomboid Knox County PZMC/SPK tile packs (78 x 63 cells of
 * 256 x 256 -> 19,968 x 16,128 tiles = 322,043,904 tiles), and full-map 624 x 504
 * virtual dead/moved/heat simulation grids in 64-bit memory so 32-bit BYOND
 * DreamDaemon spends 0 bytes of VA on world persistence or cold state.
 */
#ifndef _WIN32
#define _POSIX_C_SOURCE 200809L
#define _FILE_OFFSET_BITS 64
#endif
#include "outbreak_world.h"

#include <ctype.h>
#include <errno.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#include <direct.h>
#include <fcntl.h>
#include <io.h>
#include <windows.h>
#else
#include <fcntl.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <time.h>
#include <unistd.h>
#endif

#define HM_CAP_INIT             16384u /* 384 KiB L2-resident; grows dynamically via hm_maybe_rehash */
#define SQUARE_SIDE             32u
#define AUTO_COMPACT_MIN_BYTES  (16ULL * 1024ULL * 1024ULL)

/* HashMap value packs [rec_total_bytes (24 bits) << 40 | rec_off (40 bits)] */
#define HM_PACK_VAL(off, bytes) ((((uint64_t)(bytes) & 0xFFFFFFULL) << 40) | ((uint64_t)(off) & 0xFFFFFFFFFFULL))
#define HM_VAL_OFF(v)           ((uint64_t)(v) & 0xFFFFFFFFFFULL)
#define HM_VAL_BYTES(v)         ((uint32_t)((uint64_t)(v) >> 40))

#define SPK_CELL_CACHE_SLOTS 64u

typedef struct {
	int      valid;
	uint32_t ci;
	uint32_t cj;
	int      is_pzmc;
	uint64_t last_use;
	uint8_t *buf;
	size_t   len;
	size_t   cap;
} SpkCellSlot;

typedef struct {
	int          opened;
	uint32_t     width;
	uint32_t     height;
	uint32_t     seed;
	uint32_t     squares_x;
	uint32_t     squares_y;
	uint64_t     total_squares;

	char         folder[1024];
	char         wal_path[1088];

	/* Crash-safe WAL + Sapphire HashMap + Sapphire LZ4 + Sapphire CRC32C */
	FILE        *wal_fp;
	uint64_t     wal_write_off;
	uint64_t     live_wal_bytes;
	uint64_t     torn_tail_bytes;
	uint64_t     compactions;
	uint64_t     lz4_raw_bytes;
	uint64_t     lz4_stored_bytes;
	uint64_t     hm_cap;
	OwHashMap    index;
	OwHmEntry   *entries;
	uint32_t    *lz4_scratch;
	uint8_t     *io_scratch;
	size_t       io_scratch_cap;
	uint64_t     live_squares;
	uint64_t     puts_count;
	uint64_t     gets_count;

	/* Optional mounted Sapphire SPK archive (zero-copy mmap) + 64-cell LRU decompressed cache */
	int          spk_loaded;
	int          spk_mapped;
#ifdef _WIN32
	HANDLE       spk_file_h;
	HANDLE       spk_map_h;
#endif
	uint8_t     *spk_buf;
	size_t       spk_len;
	OwSpkArchive spk_arch;
	uint8_t     *spk_scratch;
	size_t       spk_scratch_cap;

	SpkCellSlot  spk_cache[SPK_CELL_CACHE_SLOTS];
	uint64_t     spk_cache_clock;
	uint64_t     spk_cache_hits;
	uint64_t     spk_cache_misses;

	/* 64-bit simulation arrays for all squares_x * squares_y squares */
	uint32_t    *dead_counts;
	int32_t     *dead_moved;
	uint32_t    *heat_milli;
	uint32_t    *heat_ts;
	uint8_t     *home_mask;
} WorldState;

static WorldState g_state;

static uint64_t now_us(void) {
#ifdef _WIN32
	static LARGE_INTEGER freq;
	if (freq.QuadPart == 0) QueryPerformanceFrequency(&freq);
	LARGE_INTEGER ctr;
	QueryPerformanceCounter(&ctr);
	return (uint64_t)((ctr.QuadPart * 1000000ULL) / (uint64_t)freq.QuadPart);
#else
	struct timespec ts;
	clock_gettime(CLOCK_MONOTONIC, &ts);
	return (uint64_t)ts.tv_sec * 1000000ULL + (uint64_t)ts.tv_nsec / 1000ULL;
#endif
}

static uint32_t read_u32_le(const uint8_t *p) {
	return (uint32_t)p[0] | ((uint32_t)p[1] << 8) | ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24);
}
static int32_t read_i32_le(const uint8_t *p) {
	return (int32_t)read_u32_le(p);
}
static uint16_t read_u16_le(const uint8_t *p) {
	return (uint16_t)p[0] | ((uint16_t)p[1] << 8);
}
static void write_u16_le(uint8_t *p, uint16_t v) {
	p[0] = (uint8_t)(v & 0xffu);
	p[1] = (uint8_t)((v >> 8) & 0xffu);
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

static int file_seek_end(FILE *fp) {
#ifdef _WIN32
	return _fseeki64(fp, 0, SEEK_END);
#else
	return fseeko(fp, 0, SEEK_END);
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
	if (h != INVALID_HANDLE_VALUE && !FlushFileBuffers(h)) return -1;
	return 0;
#else
	return fsync(fileno(fp));
#endif
}

static void sync_dir(const char *dir_path) {
#ifndef _WIN32
	if (!dir_path || !dir_path[0]) return;
	int fd = open(dir_path, O_RDONLY);
	if (fd >= 0) {
		(void)fsync(fd);
		close(fd);
	}
#else
	(void)dir_path;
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

static int atomic_replace_file(const char *src_tmp, const char *dst_path, const char *parent_dir) {
#ifdef _WIN32
	if (!MoveFileExA(src_tmp, dst_path, MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH)) {
		return -1;
	}
	(void)parent_dir;
	return 0;
#else
	if (rename(src_tmp, dst_path) != 0) return -1;
	sync_dir(parent_dir);
	return 0;
#endif
}

static int ensure_io_scratch(WorldState *s, size_t need) {
	if (need <= s->io_scratch_cap) return 0;
	size_t cap = s->io_scratch_cap ? s->io_scratch_cap : 65536u;
	while (cap < need) {
		if (cap > (size_t)OW_MAX_RECORD_PAYLOAD) {
			cap = need;
			break;
		}
		cap *= 2u;
	}
	if (cap < need) cap = need;
	uint8_t *p = (uint8_t *)realloc(s->io_scratch, cap);
	if (!p) return -1;
	s->io_scratch = p;
	s->io_scratch_cap = cap;
	return 0;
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
	if (s->spk_buf) {
		if (s->spk_mapped) {
#ifdef _WIN32
			UnmapViewOfFile(s->spk_buf);
			if (s->spk_map_h) CloseHandle(s->spk_map_h);
			if (s->spk_file_h && s->spk_file_h != INVALID_HANDLE_VALUE) CloseHandle(s->spk_file_h);
#else
			munmap(s->spk_buf, s->spk_len);
#endif
		} else {
			free(s->spk_buf);
		}
		s->spk_buf = NULL;
	}
	free(s->spk_scratch); s->spk_scratch = NULL;
	for (uint32_t ci = 0; ci < SPK_CELL_CACHE_SLOTS; ci++) {
		free(s->spk_cache[ci].buf);
		s->spk_cache[ci].buf = NULL;
	}
	free(s->dead_counts); s->dead_counts = NULL;
	free(s->dead_moved); s->dead_moved = NULL;
	free(s->heat_milli); s->heat_milli = NULL;
	free(s->heat_ts); s->heat_ts = NULL;
	free(s->home_mask); s->home_mask = NULL;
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

static int hm_maybe_rehash(WorldState *s) {
	uint64_t used = s->index.len + s->index.tombstones;
	if (used * 4ULL < s->hm_cap * 3ULL) return 0;
	uint64_t new_cap = (s->index.len * 2ULL >= s->hm_cap) ? (s->hm_cap * 2ULL) : s->hm_cap;
	if (new_cap < HM_CAP_INIT) new_cap = HM_CAP_INIT;
	OwHmEntry *ne = (OwHmEntry *)malloc((size_t)new_cap * sizeof(OwHmEntry));
	if (!ne) return -1;
	if (!ow_hm_rehash(&s->index, ne, new_cap)) {
		free(ne);
		return -1;
	}
	free(s->entries);
	s->entries = ne;
	s->hm_cap = new_cap;
	return 0;
}

static int wal_replay(WorldState *s) {
	if (file_seek_end(s->wal_fp) != 0) return -1;
	uint64_t file_size = file_tell64(s->wal_fp);
	if (file_seek64(s->wal_fp, 0) != 0) return -1;

	uint64_t off = 0;
	s->live_squares = 0;
	s->live_wal_bytes = 0;
	s->torn_tail_bytes = 0;
	int truncated = 0;

	for (;;) {
		OwWalRecHdr hdr;
		size_t got = fread(&hdr, 1, sizeof(hdr), s->wal_fp);
		if (got == 0) break;
		if (got < sizeof(hdr)
			|| hdr.magic != OW_WAL_MAGIC
			|| (hdr.flags != OW_REC_PUT_RAW && hdr.flags != OW_REC_PUT_LZ4 && hdr.flags != OW_REC_DELETE)
			|| hdr.payload_len < sizeof(OwKkvSubHdr)
			|| hdr.payload_len > OW_MAX_RECORD_PAYLOAD) {
			truncated = 1;
			break;
		}
		if (ensure_io_scratch(s, hdr.payload_len) != 0) return -1;
		if (fread(s->io_scratch, 1, hdr.payload_len, s->wal_fp) != hdr.payload_len) {
			truncated = 1;
			break;
		}
		uint32_t crc = wal_record_crc(hdr.flags, hdr.payload_len, s->io_scratch);
		if (crc != hdr.crc32c) {
			truncated = 1;
			break;
		}
		OwKkvSubHdr sub;
		memcpy(&sub, s->io_scratch, sizeof(sub));
		if ((uint64_t)sizeof(sub) + (uint64_t)sub.stored_len != (uint64_t)hdr.payload_len
			|| sub.uncompressed_len > OW_MAX_SQUARE_BYTES
			|| (hdr.flags == OW_REC_PUT_RAW && sub.stored_len != sub.uncompressed_len)
			|| (hdr.flags == OW_REC_DELETE && (sub.stored_len != 0 || sub.uncompressed_len != 0))) {
			truncated = 1;
			break;
		}

		uint32_t rec_total = (uint32_t)(sizeof(hdr) + hdr.payload_len);
		uint64_t prev = 0;
		uint64_t existed = ow_hm_get(&s->index, sub.key, &prev);
		if (hdr.flags == OW_REC_DELETE) {
			if (existed) {
				uint32_t prev_bytes = HM_VAL_BYTES(prev);
				ow_hm_remove(&s->index, sub.key);
				if (s->live_squares > 0) s->live_squares--;
				if (s->live_wal_bytes >= prev_bytes) s->live_wal_bytes -= prev_bytes;
				else s->live_wal_bytes = 0;
			}
		} else {
			if (hm_maybe_rehash(s) != 0) return -1;
			if (!ow_hm_put(&s->index, sub.key, HM_PACK_VAL(off, rec_total))) return -1;
			if (existed) {
				uint32_t prev_bytes = HM_VAL_BYTES(prev);
				if (s->live_wal_bytes >= prev_bytes) s->live_wal_bytes -= prev_bytes;
				else s->live_wal_bytes = 0;
			} else {
				s->live_squares++;
			}
			s->live_wal_bytes += rec_total;
		}
		off += rec_total;
	}

	if (truncated && file_size > off) {
		if (file_truncate64(s->wal_fp, off) != 0) return -1;
		(void)file_sync(s->wal_fp);
		s->torn_tail_bytes = file_size - off;
	}
	s->wal_write_off = off;
	return file_seek64(s->wal_fp, off);
}

static int wal_compact(WorldState *s, uint64_t *out_before, uint64_t *out_after, uint64_t *out_tombs, uint64_t *out_us) {
	if (!s->opened || !s->wal_fp) return -1;
	uint64_t t0 = now_us();
	uint64_t before_bytes = s->wal_write_off;
	uint64_t tombs_before = s->index.tombstones;

	if (file_sync(s->wal_fp) != 0) return -1;

	char tmp_path[1120];
	snprintf(tmp_path, sizeof(tmp_path), "%s.compact", s->wal_path);
	FILE *cfp = fopen(tmp_path, "w+b");
	if (!cfp) return -1;
	(void)setvbuf(cfp, NULL, _IOFBF, 262144u);

	uint64_t new_cap = HM_CAP_INIT;
	while (new_cap < s->live_squares * 2ULL) new_cap *= 2ULL;
	OwHmEntry *new_entries = (OwHmEntry *)malloc((size_t)new_cap * sizeof(OwHmEntry));
	if (!new_entries) {
		fclose(cfp);
		remove(tmp_path);
		return -1;
	}
	OwHashMap new_index;
	memset(&new_index, 0, sizeof(new_index));
	if (!ow_hm_init(&new_index, new_entries, new_cap)) {
		free(new_entries);
		fclose(cfp);
		remove(tmp_path);
		return -1;
	}

	uint64_t off = 0;
	uint64_t new_off = 0;
	uint64_t live_copied = 0;
	int failed = 0;

	/* Single sequential forward scan of the WAL: eliminates random fseek() seeks across live entries. */
	if (file_seek64(s->wal_fp, 0) != 0) failed = 1;
	while (!failed && off < before_bytes) {
		OwWalRecHdr hdr;
		if (fread(&hdr, 1, sizeof(hdr), s->wal_fp) != sizeof(hdr)) { failed = 1; break; }
		if (hdr.magic != OW_WAL_MAGIC
			|| (hdr.flags != OW_REC_PUT_RAW && hdr.flags != OW_REC_PUT_LZ4 && hdr.flags != OW_REC_DELETE)
			|| hdr.payload_len < sizeof(OwKkvSubHdr)
			|| hdr.payload_len > OW_MAX_RECORD_PAYLOAD) {
			failed = 1;
			break;
		}
		if (ensure_io_scratch(s, hdr.payload_len) != 0) { failed = 1; break; }
		if (fread(s->io_scratch, 1, hdr.payload_len, s->wal_fp) != hdr.payload_len) { failed = 1; break; }
		uint32_t rec_total = (uint32_t)(sizeof(hdr) + hdr.payload_len);
		if (hdr.flags != OW_REC_DELETE) {
			OwKkvSubHdr sub;
			memcpy(&sub, s->io_scratch, sizeof(sub));
			uint64_t cur_val = 0;
			if (ow_hm_get(&s->index, sub.key, &cur_val) && HM_VAL_OFF(cur_val) == off) {
				if (wal_record_crc(hdr.flags, hdr.payload_len, s->io_scratch) != hdr.crc32c
					|| (uint64_t)sizeof(sub) + (uint64_t)sub.stored_len != (uint64_t)hdr.payload_len) {
					failed = 1;
					break;
				}
				if (fwrite(&hdr, 1, sizeof(hdr), cfp) != sizeof(hdr)
					|| fwrite(s->io_scratch, 1, hdr.payload_len, cfp) != hdr.payload_len) {
					failed = 1;
					break;
				}
				if (!ow_hm_put(&new_index, sub.key, HM_PACK_VAL(new_off, rec_total))) { failed = 1; break; }
				new_off += rec_total;
				live_copied++;
			}
		}
		off += rec_total;
	}
	if (!failed && live_copied != s->live_squares) {
		failed = 1;
	}

	if (!failed && file_sync(cfp) != 0) failed = 1;
	if (fclose(cfp) != 0) failed = 1;
	if (failed) {
		free(new_entries);
		remove(tmp_path);
		(void)file_seek64(s->wal_fp, s->wal_write_off);
		return -1;
	}

	/* Close old WAL handle before atomic rename (required on Windows) */
	fclose(s->wal_fp);
	s->wal_fp = NULL;

	if (atomic_replace_file(tmp_path, s->wal_path, s->folder) != 0) {
		free(new_entries);
		remove(tmp_path);
		s->wal_fp = fopen(s->wal_path, "r+b");
		if (s->wal_fp) (void)file_seek64(s->wal_fp, s->wal_write_off);
		return -1;
	}

	s->wal_fp = fopen(s->wal_path, "r+b");
	if (!s->wal_fp) {
		free(new_entries);
		s->opened = 0;
		return -1;
	}
	(void)setvbuf(s->wal_fp, NULL, _IOFBF, 262144u);
	(void)file_seek64(s->wal_fp, new_off);

	free(s->entries);
	s->entries = new_entries;
	s->index = new_index;
	s->hm_cap = new_cap;
	s->live_squares = live_copied;
	s->wal_write_off = new_off;
	s->live_wal_bytes = new_off;
	s->compactions++;

	uint64_t elapsed = now_us() - t0;
	if (out_before) *out_before = before_bytes;
	if (out_after) *out_after = new_off;
	if (out_tombs) *out_tombs = tombs_before;
	if (out_us) *out_us = elapsed;
	return 0;
}

/* Compaction is invoked explicitly via OW_OP_COMPACT / sidecar_maybe_compact() so hot PUT/DEL never stall ticks. */

static int kkv_put_bytes(WorldState *s, uint64_t key, const uint8_t *val, uint32_t val_len) {
	if (!s->opened || !s->wal_fp || val_len > OW_MAX_SQUARE_BYTES) return -1;
	uint64_t bound = ow_lz4_compress_bound(val_len);
	size_t need = sizeof(OwKkvSubHdr) + (size_t)(bound > val_len ? bound : val_len);
	if (ensure_io_scratch(s, need) != 0) return -1;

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

	if (hm_maybe_rehash(s) != 0) return -1;

	uint64_t rec_off = s->wal_write_off;
	if (file_seek64(s->wal_fp, rec_off) != 0) return -1;
	if (fwrite(&hdr, 1, sizeof(hdr), s->wal_fp) != sizeof(hdr)
		|| fwrite(s->io_scratch, 1, hdr.payload_len, s->wal_fp) != hdr.payload_len
		|| fflush(s->wal_fp) != 0) {
		(void)file_truncate64(s->wal_fp, rec_off);
		(void)file_seek64(s->wal_fp, rec_off);
		return -1;
	}

	uint32_t rec_total = (uint32_t)(sizeof(hdr) + hdr.payload_len);
	uint64_t prev = 0;
	uint64_t existed = ow_hm_get(&s->index, key, &prev);
	if (!ow_hm_put(&s->index, key, HM_PACK_VAL(rec_off, rec_total))) {
		(void)file_truncate64(s->wal_fp, rec_off);
		(void)file_seek64(s->wal_fp, rec_off);
		return -1;
	}
	if (existed) {
		uint32_t prev_bytes = HM_VAL_BYTES(prev);
		if (s->live_wal_bytes >= prev_bytes) s->live_wal_bytes -= prev_bytes;
		else s->live_wal_bytes = 0;
	} else {
		s->live_squares++;
	}
	s->live_wal_bytes += rec_total;
	s->wal_write_off = rec_off + rec_total;
	s->lz4_raw_bytes += val_len;
	s->lz4_stored_bytes += stored_len;
	s->puts_count++;
	return 0;
}

static int kkv_get_bytes(WorldState *s, uint64_t key, uint8_t **out_buf, uint32_t *out_len) {
	*out_buf = NULL;
	*out_len = 0;
	if (!s->opened || !s->wal_fp) return -1;
	uint64_t packed = 0;
	if (!ow_hm_get(&s->index, key, &packed)) return 0; /* not found */
	uint64_t rec_off = HM_VAL_OFF(packed);
	if (file_seek64(s->wal_fp, rec_off) != 0) return -1;
	OwWalRecHdr hdr;
	if (fread(&hdr, 1, sizeof(hdr), s->wal_fp) != sizeof(hdr)) return -1;
	if (hdr.magic != OW_WAL_MAGIC
		|| (hdr.flags != OW_REC_PUT_RAW && hdr.flags != OW_REC_PUT_LZ4)
		|| hdr.payload_len < sizeof(OwKkvSubHdr)
		|| hdr.payload_len > OW_MAX_RECORD_PAYLOAD) {
		return -1;
	}
	if (ensure_io_scratch(s, hdr.payload_len) != 0) return -1;
	if (fread(s->io_scratch, 1, hdr.payload_len, s->wal_fp) != hdr.payload_len) return -1;
	if (wal_record_crc(hdr.flags, hdr.payload_len, s->io_scratch) != hdr.crc32c) return -1;

	OwKkvSubHdr sub;
	memcpy(&sub, s->io_scratch, sizeof(sub));
	if (sub.key != key
		|| sub.uncompressed_len > OW_MAX_SQUARE_BYTES
		|| (uint64_t)sizeof(sub) + (uint64_t)sub.stored_len > (uint64_t)hdr.payload_len) {
		return -1;
	}
	uint8_t *dst = (uint8_t *)malloc(sub.uncompressed_len ? sub.uncompressed_len : 1);
	if (!dst) return -1;
	if (hdr.flags == OW_REC_PUT_RAW) {
		if (sub.stored_len != sub.uncompressed_len) {
			free(dst);
			return -1;
		}
		if (sub.uncompressed_len > 0) memcpy(dst, s->io_scratch + sizeof(sub), sub.uncompressed_len);
	} else {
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
	uint64_t rec_off = s->wal_write_off;
	if (file_seek64(s->wal_fp, rec_off) != 0) return -1;
	if (fwrite(&hdr, 1, sizeof(hdr), s->wal_fp) != sizeof(hdr)
		|| fwrite(&sub, 1, sizeof(sub), s->wal_fp) != sizeof(sub)
		|| fflush(s->wal_fp) != 0) {
		(void)file_truncate64(s->wal_fp, rec_off);
		(void)file_seek64(s->wal_fp, rec_off);
		return -1;
	}
	uint32_t prev_bytes = HM_VAL_BYTES(prev);
	ow_hm_remove(&s->index, key);
	if (s->live_squares > 0) s->live_squares--;
	if (s->live_wal_bytes >= prev_bytes) s->live_wal_bytes -= prev_bytes;
	else s->live_wal_bytes = 0;
	s->wal_write_off = rec_off + sizeof(hdr) + sizeof(sub);
	return 0;
}

static int mount_spk(WorldState *s, const char *spk_path) {
	if (!spk_path || !spk_path[0]) return 0;
	uint8_t *buf = NULL;
	uint64_t sz = 0;
	int mapped = 0;
#ifdef _WIN32
	HANDLE fh = CreateFileA(spk_path, GENERIC_READ, FILE_SHARE_READ, NULL, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, NULL);
	if (fh == INVALID_HANDLE_VALUE) return -1;
	LARGE_INTEGER fsz;
	if (!GetFileSizeEx(fh, &fsz) || fsz.QuadPart < (LONGLONG)sizeof(OwSpkHeader) || (uint64_t)fsz.QuadPart > (1024ULL * 1024ULL * 1024ULL)) {
		CloseHandle(fh);
		return -1;
	}
	sz = (uint64_t)fsz.QuadPart;
	HANDLE mh = CreateFileMappingA(fh, NULL, PAGE_READONLY, 0, 0, NULL);
	if (!mh) { CloseHandle(fh); return -1; }
	buf = (uint8_t *)MapViewOfFile(mh, FILE_MAP_READ, 0, 0, 0);
	if (!buf) { CloseHandle(mh); CloseHandle(fh); return -1; }
	mapped = 1;
#else
	int fd = open(spk_path, O_RDONLY);
	if (fd < 0) return -1;
	struct stat st;
	if (fstat(fd, &st) != 0 || st.st_size < (off_t)sizeof(OwSpkHeader) || (uint64_t)st.st_size > (1024ULL * 1024ULL * 1024ULL)) {
		close(fd);
		return -1;
	}
	sz = (uint64_t)st.st_size;
	void *mv = mmap(NULL, (size_t)sz, PROT_READ, MAP_PRIVATE, fd, 0);
	close(fd);
	if (mv == MAP_FAILED) return -1;
	buf = (uint8_t *)mv;
	mapped = 1;
#endif

	size_t sc_cap = 256u * 1024u;
	uint8_t *sc = (uint8_t *)malloc(sc_cap);
	if (!sc) {
#ifdef _WIN32
		UnmapViewOfFile(buf); CloseHandle(mh); CloseHandle(fh);
#else
		munmap(buf, (size_t)sz);
#endif
		return -1;
	}
	OwSpkArchive arch;
	memset(&arch, 0, sizeof(arch));
	int32_t rc = ow_spk_validate(buf, sz, &arch, sc, sc_cap);
	if (rc != OW_SPK_OK) {
		free(sc);
#ifdef _WIN32
		UnmapViewOfFile(buf); CloseHandle(mh); CloseHandle(fh);
#else
		munmap(buf, (size_t)sz);
#endif
		return rc;
	}
	s->spk_buf = buf;
	s->spk_len = (size_t)sz;
	s->spk_mapped = mapped;
#ifdef _WIN32
	s->spk_file_h = fh;
	s->spk_map_h = mh;
#endif
	s->spk_arch = arch;
	s->spk_scratch = sc;
	s->spk_scratch_cap = sc_cap;
	s->spk_loaded = 1;
	for (uint32_t ci = 0; ci < SPK_CELL_CACHE_SLOTS; ci++) {
		s->spk_cache[ci].valid = 0;
	}
	s->spk_cache_clock = 0;
	s->spk_cache_hits = 0;
	s->spk_cache_misses = 0;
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

	/* Start L2-resident (384 KiB) and grow on demand via hm_maybe_rehash; ow_hm_init zeroes states */
	s->hm_cap = HM_CAP_INIT;

	s->entries = (OwHmEntry *)malloc((size_t)s->hm_cap * sizeof(OwHmEntry));
	s->lz4_scratch = (uint32_t *)malloc(1024u * sizeof(uint32_t));
	s->io_scratch_cap = 65536u;
	s->io_scratch = (uint8_t *)malloc(s->io_scratch_cap);
	s->dead_counts = (uint32_t *)calloc((size_t)s->total_squares, sizeof(uint32_t));
	s->dead_moved = (int32_t *)calloc((size_t)s->total_squares, sizeof(int32_t));
	s->heat_milli = (uint32_t *)calloc((size_t)s->total_squares, sizeof(uint32_t));
	s->heat_ts = (uint32_t *)calloc((size_t)s->total_squares, sizeof(uint32_t));
	s->home_mask = NULL; /* lazily allocated on first come_back call */
	if (!s->entries || !s->lz4_scratch || !s->io_scratch
		|| !s->dead_counts || !s->dead_moved || !s->heat_milli || !s->heat_ts) {
		state_close(s);
		return -1;
	}
	if (!ow_hm_init(&s->index, s->entries, s->hm_cap)) {
		state_close(s);
		return -1;
	}

	snprintf(s->folder, sizeof(s->folder), "%s", folder);
	size_t flen = strlen(s->folder);
	int has_sep = (flen > 0 && (s->folder[flen - 1] == '/' || s->folder[flen - 1] == '\\'));
	snprintf(s->wal_path, sizeof(s->wal_path), "%s%ssquares.kkv", s->folder, has_sep ? "" : "/");

	/* Clean up any stale interrupted compaction file from a prior crash */
	char stale_tmp[1120];
	snprintf(stale_tmp, sizeof(stale_tmp), "%s.compact", s->wal_path);
	(void)remove(stale_tmp);

	s->wal_fp = fopen(s->wal_path, "r+b");
	if (!s->wal_fp) s->wal_fp = fopen(s->wal_path, "w+b");
	if (!s->wal_fp) {
		state_close(s);
		return -1;
	}
	(void)setvbuf(s->wal_fp, NULL, _IOFBF, 262144u);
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

/* ---------- SPK 32-Cell LRU Cache & PZMC Multi-Layer Reader ---------- */

static int spk_validate_pzmc_buf(const uint8_t *buf, size_t len, OwPzmcHeader *out_hdr) {
	if (len < sizeof(OwPzmcHeader)) return 0;
	OwPzmcHeader h;
	memcpy(&h, buf, sizeof(h));
	if (h.magic != OW_PZMC_MAGIC || h.version != OW_PZMC_VERSION || h.cell_size != OW_PZMC_CELL_SIDE) {
		return 0;
	}
	if (!(h.layer_mask & OW_PZMC_L_TERRAIN)) return 0;
	if ((uint64_t)h.terrain_off + OW_PZMC_PLANE_BYTES > len) return 0;
	if ((h.layer_mask & OW_PZMC_L_ROOF_FLAGS) && (uint64_t)h.roof_flags_off + OW_PZMC_PLANE_BYTES > len) return 0;
	if ((h.layer_mask & OW_PZMC_L_PROPS) && (uint64_t)h.props_off + (uint64_t)h.props_count * sizeof(OwPzmcPropRec) > len) return 0;
	if (out_hdr) *out_hdr = h;
	return 1;
}

/* Loads and caches full decompressed 256 x 256 cell (ci, cj) in a 32-slot LRU in 64-bit RAM.
 * Returns 1 if found & cached (*out_slot set), 0 if cell absent, -1 on error. */
static int spk_load_cell_cached(WorldState *s, uint32_t ci, uint32_t cj, const SpkCellSlot **out_slot) {
	*out_slot = NULL;
	if (!s->spk_loaded) return 0;
	uint32_t victim = 0u;
	uint64_t oldest = UINT64_MAX;
	int found_empty = 0;
	for (uint32_t i = 0; i < SPK_CELL_CACHE_SLOTS; i++) {
		SpkCellSlot *slot = &s->spk_cache[i];
		if (slot->valid && slot->ci == ci && slot->cj == cj) {
			slot->last_use = ++s->spk_cache_clock;
			s->spk_cache_hits++;
			*out_slot = slot;
			return 1;
		}
		if (!slot->valid && !found_empty) {
			victim = i;
			found_empty = 1;
		} else if (!found_empty && slot->last_use < oldest) {
			oldest = slot->last_use;
			victim = i;
		}
	}

	char key[64];
	uint32_t dir_idx = 0;
	int klen = snprintf(key, sizeof(key), "cell/%u_%u.pzmc", ci, cj);
	if (ow_spk_find(&s->spk_arch, key, (uint64_t)klen, &dir_idx) != OW_SPK_OK) {
		klen = snprintf(key, sizeof(key), "cell/%u_%u.bin", ci, cj);
		if (ow_spk_find(&s->spk_arch, key, (uint64_t)klen, &dir_idx) != OW_SPK_OK) {
			return 0;
		}
	}
	OwSpkDirEntry dir;
	OwSpkBlobEntry blob;
	if (ow_spk_get_dir(&s->spk_arch, dir_idx, &dir) != OW_SPK_OK) return -1;
	if (ow_spk_get_blob(&s->spk_arch, dir.blob_index, &blob) != OW_SPK_OK) return -1;
	if (blob.logical_bytes < OW_PZMC_PLANE_BYTES || blob.logical_bytes > OW_MAX_FRAME_BYTES) return -1;

	SpkCellSlot *slot = &s->spk_cache[victim];
	if (blob.logical_bytes > slot->cap) {
		uint8_t *p = (uint8_t *)realloc(slot->buf, (size_t)blob.logical_bytes);
		if (!p) return -1;
		slot->buf = p;
		slot->cap = (size_t)blob.logical_bytes;
	}
	OwSpkReadRange rr;
	rr.dir_idx = dir_idx;
	rr._pad0 = 0;
	rr.off = 0;
	rr.dst = (uint64_t)(uintptr_t)slot->buf;
	rr.len = blob.logical_bytes;
	rr.scratch = (uint64_t)(uintptr_t)s->spk_scratch;
	rr.scratch_cap = s->spk_scratch_cap;
	if (ow_spk_read_range(&s->spk_arch, &rr) != OW_SPK_OK) {
		slot->valid = 0;
		return -1;
	}
	slot->len = (size_t)blob.logical_bytes;
	slot->ci = ci;
	slot->cj = cj;
	slot->is_pzmc = spk_validate_pzmc_buf(slot->buf, slot->len, NULL);
	slot->last_use = ++s->spk_cache_clock;
	slot->valid = 1;
	s->spk_cache_misses++;
	*out_slot = slot;
	return 1;
}

static int spk_read_square(WorldState *s, uint32_t cx, uint32_t cy, uint8_t **out_buf, uint32_t *out_len) {
	*out_buf = NULL;
	*out_len = 0;
	if (!s->spk_loaded) return 0;

	/* Optional single-square override "sq/<cx>_<cy>.bin" */
	char key[64];
	int klen = snprintf(key, sizeof(key), "sq/%u_%u.bin", cx, cy);
	uint32_t dir_idx = 0;
	if (ow_spk_find(&s->spk_arch, key, (uint64_t)klen, &dir_idx) == OW_SPK_OK) {
		OwSpkDirEntry dir;
		OwSpkBlobEntry blob;
		if (ow_spk_get_dir(&s->spk_arch, dir_idx, &dir) != OW_SPK_OK) return -1;
		if (ow_spk_get_blob(&s->spk_arch, dir.blob_index, &blob) != OW_SPK_OK) return -1;
		if (blob.logical_bytes > OW_MAX_SQUARE_BYTES) return -1;
		uint8_t *dst = (uint8_t *)malloc((size_t)(blob.logical_bytes ? blob.logical_bytes : 1));
		if (!dst) return -1;
		OwSpkReadRange rr = { dir_idx, 0, 0, (uint64_t)(uintptr_t)dst, blob.logical_bytes, (uint64_t)(uintptr_t)s->spk_scratch, s->spk_scratch_cap };
		if (ow_spk_read_range(&s->spk_arch, &rr) != OW_SPK_OK) {
			free(dst);
			return -1;
		}
		*out_buf = dst;
		*out_len = (uint32_t)blob.logical_bytes;
		return 1;
	}

	uint32_t ci = cx / 8u;
	uint32_t cj = cy / 8u;
	const SpkCellSlot *slot = NULL;
	int rc = spk_load_cell_cached(s, ci, cj, &slot);
	if (rc <= 0) return rc;

	const uint8_t *terrain = slot->buf;
	if (slot->is_pzmc) {
		OwPzmcHeader h;
		memcpy(&h, slot->buf, sizeof(h));
		terrain = slot->buf + h.terrain_off;
	}
	uint32_t sub_x = (cx % 8u) * 32u;
	uint32_t sub_y = (cy % 8u) * 32u;
	uint8_t *sq = (uint8_t *)malloc(1024u);
	if (!sq) return -1;
	for (uint32_t row = 0; row < 32u; row++) {
		memcpy(sq + row * 32u, terrain + (size_t)(sub_y + row) * 256u + sub_x, 32u);
	}
	*out_buf = sq;
	*out_len = 1024u;
	return 1;
}

typedef struct {
	char  *data;
	size_t len;
	size_t cap;
} StrBuf;

static int sb_reserve(StrBuf *sb, size_t extra) {
	if (sb->len + extra + 1u <= sb->cap) return 0;
	size_t ncap = sb->cap ? sb->cap : 4096u;
	while (ncap < sb->len + extra + 1u) ncap *= 2u;
	char *p = (char *)realloc(sb->data, ncap);
	if (!p) return -1;
	sb->data = p;
	sb->cap = ncap;
	return 0;
}

static int sb_append_n(StrBuf *sb, const char *s, size_t n) {
	if (sb_reserve(sb, n) != 0) return -1;
	memcpy(sb->data + sb->len, s, n);
	sb->len += n;
	sb->data[sb->len] = '\0';
	return 0;
}

static int sb_append(StrBuf *sb, const char *s) {
	return sb_append_n(sb, s, strlen(s));
}

static uint8_t encode_safe_code(uint8_t b) {
	uint8_t c = (uint8_t)(b & 0x3fu);
	/* Keep '@' + c JSON-safe (avoid '\\' = 92 = '@'+28) */
	if (c >= 28u) c = 1u;
	return (uint8_t)('@' + c);
}

static int spk_read_square_meta_json(WorldState *s, uint32_t cx, uint32_t cy, char **out_json, uint32_t *out_len) {
	*out_json = NULL;
	*out_len = 0;
	if (!s->spk_loaded) return 0;
	uint32_t ci = cx / 8u;
	uint32_t cj = cy / 8u;
	const SpkCellSlot *slot = NULL;
	int rc = spk_load_cell_cached(s, ci, cj, &slot);
	if (rc <= 0) return rc;

	uint32_t sub_x = (cx % 8u) * 32u;
	uint32_t sub_y = (cy % 8u) * 32u;
	const uint8_t *terrain = slot->buf;
	const uint8_t *roofs = NULL;
	const OwPzmcPropRec *props = NULL;
	uint32_t props_count = 0;

	if (slot->is_pzmc) {
		OwPzmcHeader h;
		memcpy(&h, slot->buf, sizeof(h));
		terrain = slot->buf + h.terrain_off;
		if (h.layer_mask & OW_PZMC_L_ROOF_FLAGS) {
			roofs = slot->buf + h.roof_flags_off;
		}
		if ((h.layer_mask & OW_PZMC_L_PROPS) && h.props_count > 0) {
			props = (const OwPzmcPropRec *)(slot->buf + h.props_off);
			props_count = h.props_count;
		}
	}

	char t_str[1025];
	char r_str[1025];
	int has_roof = 0;
	for (uint32_t row = 0; row < 32u; row++) {
		size_t off = (size_t)(sub_y + row) * 256u + sub_x;
		for (uint32_t col = 0; col < 32u; col++) {
			uint32_t idx = row * 32u + col;
			t_str[idx] = (char)encode_safe_code(terrain[off + col]);
			if (roofs) {
				uint8_t rv = roofs[off + col];
				if (rv) has_roof = 1;
				r_str[idx] = (char)encode_safe_code(rv);
			}
		}
	}
	t_str[1024] = '\0';
	r_str[1024] = '\0';

	StrBuf sb = { NULL, 0, 0 };
	if (sb_append(&sb, "{\"t\":\"") != 0 || sb_append_n(&sb, t_str, 1024u) != 0 || sb_append(&sb, "\"") != 0) {
		free(sb.data);
		return -1;
	}
	if (has_roof) {
		if (sb_append(&sb, ",\"r\":\"") != 0 || sb_append_n(&sb, r_str, 1024u) != 0 || sb_append(&sb, "\"") != 0) {
			free(sb.data);
			return -1;
		}
	}
	if (sb_append(&sb, ",\"p\":[") != 0) {
		free(sb.data);
		return -1;
	}
	if (props && props_count > 0) {
		uint32_t target_sub = (cy % 8u) * 8u + (cx % 8u);
		/* Binary search assuming sorted by sub-square; verify monotonicity gracefully */
		uint32_t lo = 0, hi = props_count;
		int sorted = 1;
		if (props_count >= 2) {
			uint32_t s0 = (props[0].local_y / 32u) * 8u + (props[0].local_x / 32u);
			uint32_t sl = (props[props_count - 1].local_y / 32u) * 8u + (props[props_count - 1].local_x / 32u);
			if (s0 > sl) sorted = 0;
		}
		if (sorted) {
			while (lo < hi) {
				uint32_t mid = lo + (hi - lo) / 2u;
				uint32_t sm = (props[mid].local_y / 32u) * 8u + (props[mid].local_x / 32u);
				if (sm < target_sub) lo = mid + 1u;
				else hi = mid;
			}
		} else {
			lo = 0;
		}
		int first = 1;
		for (uint32_t i = lo; i < props_count; i++) {
			uint32_t sm = (props[i].local_y / 32u) * 8u + (props[i].local_x / 32u);
			if (sorted && sm > target_sub) break;
			if (sm != target_sub) continue;
			uint32_t lx = props[i].local_x - sub_x;
			uint32_t ly = props[i].local_y - sub_y;
			uint32_t idx1 = ly * 32u + lx + 1u;
			char item[96];
			int ilen = snprintf(item, sizeof(item), "%s[%u,%u,%u,%u,%u,%u]",
				first ? "" : ",",
				(unsigned)idx1,
				(unsigned)props[i].prop_id,
				(unsigned)props[i].dir_flags,
				(unsigned)props[i].loot_table,
				(unsigned)props[i].loot_tier,
				(unsigned)props[i].storey);
			if (sb_append_n(&sb, item, (size_t)ilen) != 0) {
				free(sb.data);
				return -1;
			}
			first = 0;
		}
	}
	if (sb_append(&sb, "]}") != 0) {
		free(sb.data);
		return -1;
	}
	*out_json = sb.data;
	*out_len = (uint32_t)sb.len;
	return 1;
}

/* Binary PZMC square metadata (Protocol rev 4, zero JSON encode/decode):
 * [1024B terrain ('@'+safe_code)][u8 has_roof][optional 1024B roof][u32 prop_count][prop_count * 8B]
 * Each 8B prop record: [u16 idx1][u16 prop_id][u8 dir_flags][u8 loot_table][u8 loot_tier][u8 storey]. */
static int spk_read_square_meta_bin(WorldState *s, uint32_t cx, uint32_t cy, uint8_t **out_buf, uint32_t *out_len) {
	*out_buf = NULL;
	*out_len = 0;
	if (!s->spk_loaded) return 0;
	uint32_t ci = cx / 8u;
	uint32_t cj = cy / 8u;
	const SpkCellSlot *slot = NULL;
	int rc = spk_load_cell_cached(s, ci, cj, &slot);
	if (rc <= 0) return rc;

	uint32_t sub_x = (cx % 8u) * 32u;
	uint32_t sub_y = (cy % 8u) * 32u;
	const uint8_t *terrain = slot->buf;
	const uint8_t *roofs = NULL;
	const OwPzmcPropRec *props = NULL;
	uint32_t props_count = 0;

	if (slot->is_pzmc) {
		OwPzmcHeader h;
		memcpy(&h, slot->buf, sizeof(h));
		terrain = slot->buf + h.terrain_off;
		if (h.layer_mask & OW_PZMC_L_ROOF_FLAGS) {
			roofs = slot->buf + h.roof_flags_off;
		}
		if ((h.layer_mask & OW_PZMC_L_PROPS) && h.props_count > 0) {
			props = (const OwPzmcPropRec *)(slot->buf + h.props_off);
			props_count = h.props_count;
		}
	}

	uint8_t t_buf[1024];
	uint8_t r_buf[1024];
	uint8_t has_roof = 0;
	for (uint32_t row = 0; row < 32u; row++) {
		size_t off = (size_t)(sub_y + row) * 256u + sub_x;
		for (uint32_t col = 0; col < 32u; col++) {
			uint32_t idx = row * 32u + col;
			t_buf[idx] = encode_safe_code(terrain[off + col]);
			if (roofs) {
				uint8_t rv = roofs[off + col];
				if (rv) has_roof = 1;
				r_buf[idx] = encode_safe_code(rv);
			}
		}
	}

	uint32_t target_sub = (cy % 8u) * 8u + (cx % 8u);
	uint32_t lo = 0;
	int sorted = 1;
	uint32_t match_cnt = 0;
	if (props && props_count > 0) {
		uint32_t hi = props_count;
		if (props_count >= 2) {
			uint32_t s0 = (props[0].local_y / 32u) * 8u + (props[0].local_x / 32u);
			uint32_t sl = (props[props_count - 1].local_y / 32u) * 8u + (props[props_count - 1].local_x / 32u);
			if (s0 > sl) sorted = 0;
		}
		if (sorted) {
			while (lo < hi) {
				uint32_t mid = lo + (hi - lo) / 2u;
				uint32_t sm = (props[mid].local_y / 32u) * 8u + (props[mid].local_x / 32u);
				if (sm < target_sub) lo = mid + 1u;
				else hi = mid;
			}
		} else {
			lo = 0;
		}
		for (uint32_t i = lo; i < props_count; i++) {
			uint32_t sm = (props[i].local_y / 32u) * 8u + (props[i].local_x / 32u);
			if (sorted && sm > target_sub) break;
			if (sm == target_sub) match_cnt++;
		}
	}

	size_t total = 1024u + 1u + (has_roof ? 1024u : 0u) + 4u + (size_t)match_cnt * 8u;
	if (total > OW_MAX_FRAME_BYTES) return -1;
	uint8_t *buf = (uint8_t *)malloc(total);
	if (!buf) return -1;

	size_t pos = 0;
	memcpy(buf + pos, t_buf, 1024u);
	pos += 1024u;
	buf[pos++] = has_roof;
	if (has_roof) {
		memcpy(buf + pos, r_buf, 1024u);
		pos += 1024u;
	}
	write_u32_le(buf + pos, match_cnt);
	pos += 4u;

	if (props && match_cnt > 0) {
		for (uint32_t i = lo; i < props_count; i++) {
			uint32_t sm = (props[i].local_y / 32u) * 8u + (props[i].local_x / 32u);
			if (sorted && sm > target_sub) break;
			if (sm != target_sub) continue;
			uint32_t lx = props[i].local_x - sub_x;
			uint32_t ly = props[i].local_y - sub_y;
			uint16_t idx1 = (uint16_t)(ly * 32u + lx + 1u);
			write_u16_le(buf + pos + 0, idx1);
			write_u16_le(buf + pos + 2, props[i].prop_id);
			buf[pos + 4] = props[i].dir_flags;
			buf[pos + 5] = props[i].loot_table;
			buf[pos + 6] = props[i].loot_tier;
			buf[pos + 7] = props[i].storey;
			pos += 8u;
		}
	}

	*out_buf = buf;
	*out_len = (uint32_t)pos;
	return 1;
}

/* ---------- PZMC Builder Helpers & Knox County / External Grid CLI ---------- */

static int cmp_pzmc_prop(const void *a, const void *b) {
	const OwPzmcPropRec *pa = (const OwPzmcPropRec *)a;
	const OwPzmcPropRec *pb = (const OwPzmcPropRec *)b;
	uint32_t sa = (pa->local_y / 32u) * 8u + (pa->local_x / 32u);
	uint32_t sb = (pb->local_y / 32u) * 8u + (pb->local_x / 32u);
	if (sa != sb) return (sa < sb) ? -1 : 1;
	if (pa->local_y != pb->local_y) return (pa->local_y < pb->local_y) ? -1 : 1;
	if (pa->local_x != pb->local_x) return (pa->local_x < pb->local_x) ? -1 : 1;
	return (pa->prop_id < pb->prop_id) ? -1 : (pa->prop_id > pb->prop_id ? 1 : 0);
}

static size_t build_pzmc_blob(
	const uint8_t terrain[OW_PZMC_PLANE_BYTES],
	const uint8_t *roof_flags, /* NULL if open outdoors */
	OwPzmcPropRec *props,
	uint32_t props_count,
	uint8_t *out_buf,
	size_t out_cap
) {
	int has_roof = 0;
	if (roof_flags) {
		for (size_t i = 0; i < OW_PZMC_PLANE_BYTES; i++) {
			if (roof_flags[i] != 0) { has_roof = 1; break; }
		}
	}
	if (props && props_count > 1) {
		qsort(props, props_count, sizeof(OwPzmcPropRec), cmp_pzmc_prop);
	}
	uint32_t mask = OW_PZMC_L_TERRAIN;
	uint32_t off = (uint32_t)sizeof(OwPzmcHeader);
	uint32_t terrain_off = off;
	off += OW_PZMC_PLANE_BYTES;
	uint32_t roof_off = 0;
	if (has_roof) {
		mask |= OW_PZMC_L_ROOF_FLAGS;
		roof_off = off;
		off += OW_PZMC_PLANE_BYTES;
	}
	uint32_t props_off = 0;
	if (props && props_count > 0) {
		mask |= OW_PZMC_L_PROPS;
		props_off = off;
		off += props_count * (uint32_t)sizeof(OwPzmcPropRec);
	}
	if (off > out_cap) return 0;

	OwPzmcHeader hdr;
	memset(&hdr, 0, sizeof(hdr));
	hdr.magic = OW_PZMC_MAGIC;
	hdr.version = OW_PZMC_VERSION;
	hdr.cell_size = OW_PZMC_CELL_SIDE;
	hdr.layer_mask = mask;
	hdr.terrain_off = terrain_off;
	hdr.roof_flags_off = roof_off;
	hdr.props_off = props_off;
	hdr.props_count = props_count;

	memcpy(out_buf, &hdr, sizeof(hdr));
	memcpy(out_buf + terrain_off, terrain, OW_PZMC_PLANE_BYTES);
	if (has_roof) {
		memcpy(out_buf + roof_off, roof_flags, OW_PZMC_PLANE_BYTES);
	}
	if (props && props_count > 0) {
		memcpy(out_buf + props_off, props, props_count * sizeof(OwPzmcPropRec));
	}
	return off;
}

static void stamp_building(
	uint8_t *terrain, uint8_t *roofs,
	OwPzmcPropRec *props, uint32_t *props_count, uint32_t props_cap,
	uint32_t x0, uint32_t y0, uint32_t w, uint32_t h,
	uint8_t wall_code, uint8_t floor_code, uint8_t roof_code,
	uint16_t door_prop, uint8_t loot_table, uint8_t loot_tier, uint8_t storey
) {
	for (uint32_t y = y0; y < y0 + h && y < 256u; y++) {
		for (uint32_t x = x0; x < x0 + w && x < 256u; x++) {
			int is_edge = (x == x0 || x == x0 + w - 1u || y == y0 || y == y0 + h - 1u);
			terrain[y * 256u + x] = is_edge ? wall_code : floor_code;
			roofs[y * 256u + x] = roof_code;
		}
	}
	/* South door (placed on floor tile in wall line) */
	uint32_t dx = x0 + w / 2u;
	terrain[y0 * 256u + dx] = floor_code;
	if (*props_count < props_cap) {
		OwPzmcPropRec r = { (uint8_t)dx, (uint8_t)y0, door_prop, 2u, 0u, 0u, storey };
		props[(*props_count)++] = r;
	}
	/* Front windows */
	if (w >= 8u && *props_count + 2u <= props_cap) {
		uint32_t wx1 = x0 + 2u, wx2 = x0 + w - 3u;
		terrain[y0 * 256u + wx1] = floor_code;
		terrain[y0 * 256u + wx2] = floor_code;
		OwPzmcPropRec w1 = { (uint8_t)wx1, (uint8_t)y0, 4u, 2u, 0u, 0u, storey };
		OwPzmcPropRec w2 = { (uint8_t)wx2, (uint8_t)y0, 4u, 2u, 0u, 0u, storey };
		props[(*props_count)++] = w1;
		props[(*props_count)++] = w2;
	}
	/* Interior furnishings (cabinet w/ loot, fridge/crate, bed/table, stove) */
	if (w >= 8u && h >= 8u && *props_count + 4u <= props_cap) {
		OwPzmcPropRec c1 = { (uint8_t)(x0 + 2u), (uint8_t)(y0 + 2u), 6u, 4u, loot_table, loot_tier, storey };
		OwPzmcPropRec c2 = { (uint8_t)(x0 + w - 3u), (uint8_t)(y0 + 2u), 7u, 8u, loot_table, loot_tier, storey };
		OwPzmcPropRec b1 = { (uint8_t)(x0 + 2u), (uint8_t)(y0 + h - 3u), (uint16_t)(loot_table == 1u ? 9u : 10u), 2u, 0u, 0u, storey };
		OwPzmcPropRec s1 = { (uint8_t)(x0 + w - 3u), (uint8_t)(y0 + h - 3u), (uint16_t)(loot_table == 1u ? 12u : 8u), 1u, loot_table, loot_tier, storey };
		props[(*props_count)++] = c1;
		props[(*props_count)++] = c2;
		props[(*props_count)++] = b1;
		props[(*props_count)++] = s1;
	}
}

/* Pack a real Project Zomboid-sized (78 x 63 cells of 256 x 256 = 19,968 x 16,128 tiles)
 * multi-layer PZMC Knox County demo SPK archive using Sapphire SPK + LZ4 + BLAKE3 dedup. */
static int pack_knox_demo_spk(const char *out_path) {
	const uint32_t cells_x = 78u;
	const uint32_t cells_y = 63u;
	const uint32_t total_cells = cells_x * cells_y; /* 4,914 cells */
	const size_t out_cap = 32u * 1024u * 1024u;
	const size_t work_cap = 8u * 1024u * 1024u;
	const size_t pzmc_cap = sizeof(OwPzmcHeader) + OW_PZMC_PLANE_BYTES * 2u + 4096u * sizeof(OwPzmcPropRec);

	uint8_t *out_buf = (uint8_t *)malloc(out_cap);
	uint8_t *work_buf = (uint8_t *)malloc(work_cap);
	uint8_t *terrain = (uint8_t *)malloc(OW_PZMC_PLANE_BYTES);
	uint8_t *roofs = (uint8_t *)malloc(OW_PZMC_PLANE_BYTES);
	uint8_t *pzmc_buf = (uint8_t *)malloc(pzmc_cap);
	OwPzmcPropRec *props = (OwPzmcPropRec *)malloc(4096u * sizeof(OwPzmcPropRec));
	if (!out_buf || !work_buf || !terrain || !roofs || !pzmc_buf || !props) {
		free(out_buf); free(work_buf); free(terrain); free(roofs); free(pzmc_buf); free(props);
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
	cfg.max_chunks = total_cells * 4u + 64u;
	cfg.strings_cap = total_cells * 28u + 4096u;
	cfg.flags = OW_SPK_F_CONTENT_DEDUP;
	cfg.chunk_bytes = 65536u;
	cfg.page_shift = 12u;
	cfg.default_codec = OW_SPK_COMP_LZ4;

	OwSpkBuilder builder;
	memset(&builder, 0, sizeof(builder));
	int32_t rc = ow_spk_build_init(&builder, &cfg);
	if (rc != OW_SPK_OK) {
		fprintf(stderr, "spk_build_init failed: %d\n", rc);
		free(out_buf); free(work_buf); free(terrain); free(roofs); free(pzmc_buf); free(props);
		return -1;
	}

	const char *manifest =
		"{\"format\":\"pzmc-v1\",\"name\":\"Knox County\",\"cells_x\":78,\"cells_y\":63,"
		"\"cell_size\":256,\"width\":19968,\"height\":16128,"
		"\"towns\":[{\"name\":\"Muldraugh\",\"ci\":35,\"cj\":31},{\"name\":\"West Point\",\"ci\":52,\"cj\":45},"
		"{\"name\":\"Riverside\",\"ci\":22,\"cj\":52},{\"name\":\"Rosewood\",\"ci\":27,\"cj\":18},"
		"{\"name\":\"Louisville\",\"ci\":58,\"cj\":56}]}";
	{
		OwSpkBuildAddReq mreq;
		memset(&mreq, 0, sizeof(mreq));
		mreq.path = (uint64_t)(uintptr_t)"meta/manifest.json";
		mreq.path_len = 18u;
		mreq.payload = (uint64_t)(uintptr_t)manifest;
		mreq.payload_len = strlen(manifest);
		mreq.codec = OW_SPK_COMP_NONE;
		rc = ow_spk_build_add(&builder, &mreq);
		if (rc != OW_SPK_OK) {
			fprintf(stderr, "spk_build_add manifest failed: %d\n", rc);
			free(out_buf); free(work_buf); free(terrain); free(roofs); free(pzmc_buf); free(props);
			return -1;
		}
	}

	uint64_t total_props = 0;
	for (uint32_t cj = 0; cj < cells_y; cj++) {
		for (uint32_t ci = 0; ci < cells_x; ci++) {
			uint8_t base = (cj >= 59u) ? 4u : ((cj == 58u) ? 5u : 1u);
			memset(terrain, base, OW_PZMC_PLANE_BYTES);
			memset(roofs, 0, OW_PZMC_PLANE_BYTES);
			uint32_t pcnt = 0;

			/* Highway 31W (west-east) and Dixie Hwy (north-south) */
			if (cj == 31u || cj == 45u) {
				for (uint32_t y = 124u; y <= 132u; y++) {
					uint8_t code = (y == 128u) ? 3u : ((y == 124u || y == 132u) ? 6u : 2u);
					memset(terrain + y * 256u, code, 256u);
				}
			}
			if (ci == 35u || ci == 52u) {
				for (uint32_t y = 0; y < 256u; y++) {
					terrain[y * 256u + 124u] = 6u;
					terrain[y * 256u + 125u] = 2u;
					terrain[y * 256u + 126u] = 2u;
					terrain[y * 256u + 127u] = 2u;
					terrain[y * 256u + 128u] = 3u;
					terrain[y * 256u + 129u] = 2u;
					terrain[y * 256u + 130u] = 2u;
					terrain[y * 256u + 131u] = 2u;
					terrain[y * 256u + 132u] = 6u;
				}
			}

			/* Multi-layer Knox County towns: Muldraugh, West Point, Riverside, Rosewood, Louisville */
			int is_town = (ci == 35u && cj == 31u)
				|| (ci == 52u && cj == 45u)
				|| (ci == 22u && cj == 52u)
				|| (ci == 27u && cj == 18u)
				|| (ci == 58u && cj == 56u);
			if (is_town) {
				/* Keep Muldraugh (35,31) (40,40)=wood_wall(9), (41,41)=wood_floor(8) with wood roof + props */
				stamp_building(terrain, roofs, props, &pcnt, 4096u, 40u, 40u, 40u, 40u, 9u, 8u, 1u, 1u, 1u, 1u, 0u);
				/* Commercial strip with cement walls, concrete roof, store doors & commercial loot */
				stamp_building(terrain, roofs, props, &pcnt, 4096u, 148u, 40u, 32u, 24u, 12u, 13u, 2u, 2u, 2u, 2u, 0u);
				/* Two-storey clinic/police HQ in upper block */
				stamp_building(terrain, roofs, props, &pcnt, 4096u, 148u, 150u, 28u, 22u, 12u, 7u, 2u, 2u, 4u, 3u, 1u);
				/* Roadside wreck */
				if (pcnt < 4096u) {
					OwPzmcPropRec wr = { 126u, 96u, 14u, 1u, 0u, 0u, 0u };
					props[pcnt++] = wr;
				}
			}

			size_t blob_len = build_pzmc_blob(terrain, is_town ? roofs : NULL, props, pcnt, pzmc_buf, pzmc_cap);
			if (blob_len == 0) {
				fprintf(stderr, "build_pzmc_blob overflow\n");
				free(out_buf); free(work_buf); free(terrain); free(roofs); free(pzmc_buf); free(props);
				return -1;
			}
			total_props += pcnt;

			char path[64];
			int plen = snprintf(path, sizeof(path), "cell/%u_%u.pzmc", ci, cj);
			OwSpkBuildAddReq req;
			memset(&req, 0, sizeof(req));
			req.path = (uint64_t)(uintptr_t)path;
			req.path_len = (uint64_t)plen;
			req.payload = (uint64_t)(uintptr_t)pzmc_buf;
			req.payload_len = (uint64_t)blob_len;
			req.codec = OW_SPK_COMP_LZ4;
			rc = ow_spk_build_add(&builder, &req);
			if (rc != OW_SPK_OK) {
				fprintf(stderr, "spk_build_add failed at %s: %d\n", path, rc);
				free(out_buf); free(work_buf); free(terrain); free(roofs); free(pzmc_buf); free(props);
				return -1;
			}
		}
	}

	uint64_t file_bytes = 0;
	rc = ow_spk_build_finish(&builder, &file_bytes);
	if (rc != OW_SPK_OK) {
		fprintf(stderr, "spk_build_finish failed: %d\n", rc);
		free(out_buf); free(work_buf); free(terrain); free(roofs); free(pzmc_buf); free(props);
		return -1;
	}
	FILE *fp = fopen(out_path, "wb");
	if (!fp || fwrite(out_buf, 1, (size_t)file_bytes, fp) != (size_t)file_bytes) {
		if (fp) fclose(fp);
		free(out_buf); free(work_buf); free(terrain); free(roofs); free(pzmc_buf); free(props);
		return -1;
	}
	fclose(fp);
	printf("PACKED_KNOX_SPK format=PZMC path=%s cells=%ux%u tiles=%ux%u props=%llu blobs=%u bytes=%llu\n",
		out_path, cells_x, cells_y, cells_x * 256u, cells_y * 256u,
		(unsigned long long)total_props, (unsigned)builder.blob_count, (unsigned long long)file_bytes);
	free(out_buf); free(work_buf); free(terrain); free(roofs); free(pzmc_buf); free(props);
	return 0;
}

/* Parse an external Project Zomboid text tile-grid export ("cell_<ci>_<cj>.txt"):
 * Supports:
 *   BASE <code>
 *   ROW <y> <256 chars of '@'+code>
 *   TERRAIN <x> <y> <code>
 *   RECT_TERRAIN <x0> <y0> <x1> <y1> <code>
 *   ROOF <x> <y> <flags>
 *   RECT_ROOF <x0> <y0> <x1> <y1> <flags>
 *   PROP <x> <y> <prop_id> <dir_flags> <loot_table> <loot_tier> <storey>
 */
static int load_pz_text_cell(const char *path, uint8_t *terrain, uint8_t *roofs, int *has_roof, OwPzmcPropRec *props, uint32_t *pcnt, uint32_t pcap) {
	FILE *fp = fopen(path, "r");
	if (!fp) return 0;
	memset(terrain, 1, OW_PZMC_PLANE_BYTES);
	memset(roofs, 0, OW_PZMC_PLANE_BYTES);
	*has_roof = 0;
	*pcnt = 0;
	char line[1024];
	while (fgets(line, sizeof(line), fp)) {
		char *p = line;
		while (*p == ' ' || *p == '\t') p++;
		if (*p == '\0' || *p == '#' || *p == '\n' || *p == '\r') continue;
		unsigned a = 0, b = 0, c = 0, d = 0, e = 0, f = 0, g = 0;
		if (strncmp(p, "BASE ", 5) == 0 && sscanf(p + 5, "%u", &a) == 1) {
			memset(terrain, (uint8_t)(a & 0x3fu), OW_PZMC_PLANE_BYTES);
		} else if (strncmp(p, "ROW ", 4) == 0) {
			unsigned y = 0;
			int n = 0;
			if (sscanf(p + 4, "%u %n", &y, &n) == 1 && y < 256u) {
				const char *row_s = p + 4 + n;
				for (uint32_t x = 0; x < 256u && row_s[x] >= '@'; x++) {
					terrain[y * 256u + x] = (uint8_t)(row_s[x] - '@');
				}
			}
		} else if (strncmp(p, "TERRAIN ", 8) == 0 && sscanf(p + 8, "%u %u %u", &a, &b, &c) == 3) {
			if (a < 256u && b < 256u) terrain[b * 256u + a] = (uint8_t)c;
		} else if (strncmp(p, "RECT_TERRAIN ", 13) == 0 && sscanf(p + 13, "%u %u %u %u %u", &a, &b, &c, &d, &e) == 5) {
			for (unsigned y = b; y <= d && y < 256u; y++) {
				for (unsigned x = a; x <= c && x < 256u; x++) {
					terrain[y * 256u + x] = (uint8_t)e;
				}
			}
		} else if (strncmp(p, "ROOF ", 5) == 0 && sscanf(p + 5, "%u %u %u", &a, &b, &c) == 3) {
			if (a < 256u && b < 256u) {
				roofs[b * 256u + a] = (uint8_t)c;
				if (c) *has_roof = 1;
			}
		} else if (strncmp(p, "RECT_ROOF ", 10) == 0 && sscanf(p + 10, "%u %u %u %u %u", &a, &b, &c, &d, &e) == 5) {
			for (unsigned y = b; y <= d && y < 256u; y++) {
				for (unsigned x = a; x <= c && x < 256u; x++) {
					roofs[y * 256u + x] = (uint8_t)e;
					if (e) *has_roof = 1;
				}
			}
		} else if (strncmp(p, "PROP ", 5) == 0 && sscanf(p + 5, "%u %u %u %u %u %u %u", &a, &b, &c, &d, &e, &f, &g) == 7) {
			if (a < 256u && b < 256u && *pcnt < pcap) {
				OwPzmcPropRec pr = { (uint8_t)a, (uint8_t)b, (uint16_t)c, (uint8_t)d, (uint8_t)e, (uint8_t)f, (uint8_t)g };
				props[(*pcnt)++] = pr;
			}
		}
	}
	fclose(fp);
	return 1;
}

/* Pack an external directory of PZ cell exports (cell_<ci>_<cj>.pzmc/.bin/.txt) into a deduped .spk */
static int pack_pz_grid_spk(const char *src_dir, const char *out_path, uint32_t cells_x, uint32_t cells_y) {
	if (cells_x == 0 || cells_y == 0 || cells_x > 128u || cells_y > 128u) return -1;
	uint32_t total_cells = cells_x * cells_y;
	const size_t out_cap = 64u * 1024u * 1024u;
	const size_t work_cap = 8u * 1024u * 1024u;
	const size_t pzmc_cap = sizeof(OwPzmcHeader) + OW_PZMC_PLANE_BYTES * 2u + 8192u * sizeof(OwPzmcPropRec);

	uint8_t *out_buf = (uint8_t *)malloc(out_cap);
	uint8_t *work_buf = (uint8_t *)malloc(work_cap);
	uint8_t *terrain = (uint8_t *)malloc(OW_PZMC_PLANE_BYTES);
	uint8_t *roofs = (uint8_t *)malloc(OW_PZMC_PLANE_BYTES);
	uint8_t *pzmc_buf = (uint8_t *)malloc(pzmc_cap);
	OwPzmcPropRec *props = (OwPzmcPropRec *)malloc(8192u * sizeof(OwPzmcPropRec));
	if (!out_buf || !work_buf || !terrain || !roofs || !pzmc_buf || !props) {
		free(out_buf); free(work_buf); free(terrain); free(roofs); free(pzmc_buf); free(props);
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
	cfg.max_chunks = total_cells * 4u + 64u;
	cfg.strings_cap = total_cells * 28u + 4096u;
	cfg.flags = OW_SPK_F_CONTENT_DEDUP;
	cfg.chunk_bytes = 65536u;
	cfg.page_shift = 12u;
	cfg.default_codec = OW_SPK_COMP_LZ4;

	OwSpkBuilder builder;
	memset(&builder, 0, sizeof(builder));
	int32_t rc = ow_spk_build_init(&builder, &cfg);
	if (rc != OW_SPK_OK) {
		free(out_buf); free(work_buf); free(terrain); free(roofs); free(pzmc_buf); free(props);
		return -1;
	}

	char manifest[256];
	int mlen = snprintf(manifest, sizeof(manifest),
		"{\"format\":\"pzmc-v1\",\"source\":\"pz-grid\",\"cells_x\":%u,\"cells_y\":%u,\"cell_size\":256,\"width\":%u,\"height\":%u}",
		cells_x, cells_y, cells_x * 256u, cells_y * 256u);
	{
		OwSpkBuildAddReq mreq;
		memset(&mreq, 0, sizeof(mreq));
		mreq.path = (uint64_t)(uintptr_t)"meta/manifest.json";
		mreq.path_len = 18u;
		mreq.payload = (uint64_t)(uintptr_t)manifest;
		mreq.payload_len = (uint64_t)mlen;
		mreq.codec = OW_SPK_COMP_NONE;
		rc = ow_spk_build_add(&builder, &mreq);
		if (rc != OW_SPK_OK) {
			free(out_buf); free(work_buf); free(terrain); free(roofs); free(pzmc_buf); free(props);
			return -1;
		}
	}

	uint32_t imported_cells = 0;
	for (uint32_t cj = 0; cj < cells_y; cj++) {
		for (uint32_t ci = 0; ci < cells_x; ci++) {
			char cand[1200];
			size_t blob_len = 0;

			/* 1. Try prebuilt cell_<ci>_<cj>.pzmc */
			snprintf(cand, sizeof(cand), "%s/cell_%u_%u.pzmc", src_dir, ci, cj);
			FILE *cf = fopen(cand, "rb");
			if (cf) {
				file_seek_end(cf);
				uint64_t fsz = file_tell64(cf);
				file_seek64(cf, 0);
				if (fsz <= pzmc_cap && fread(pzmc_buf, 1, (size_t)fsz, cf) == (size_t)fsz
					&& spk_validate_pzmc_buf(pzmc_buf, (size_t)fsz, NULL)) {
					blob_len = (size_t)fsz;
					imported_cells++;
				}
				fclose(cf);
			}
			/* 2. Try structured text cell_<ci>_<cj>.txt */
			if (blob_len == 0) {
				int has_roof = 0;
				uint32_t pcnt = 0;
				snprintf(cand, sizeof(cand), "%s/cell_%u_%u.txt", src_dir, ci, cj);
				if (load_pz_text_cell(cand, terrain, roofs, &has_roof, props, &pcnt, 8192u)) {
					blob_len = build_pzmc_blob(terrain, has_roof ? roofs : NULL, props, pcnt, pzmc_buf, pzmc_cap);
					imported_cells++;
				}
			}
			/* 3. Try raw 65,536-byte cell_<ci>_<cj>.bin */
			if (blob_len == 0) {
				snprintf(cand, sizeof(cand), "%s/cell_%u_%u.bin", src_dir, ci, cj);
				cf = fopen(cand, "rb");
				if (cf) {
					if (fread(terrain, 1, OW_PZMC_PLANE_BYTES, cf) == OW_PZMC_PLANE_BYTES) {
						blob_len = build_pzmc_blob(terrain, NULL, NULL, 0, pzmc_buf, pzmc_cap);
						imported_cells++;
					}
					fclose(cf);
				}
			}
			/* 4. Default empty grass cell (BLAKE3 dedup collapses all open cells to 1 blob!) */
			if (blob_len == 0) {
				memset(terrain, 1, OW_PZMC_PLANE_BYTES);
				blob_len = build_pzmc_blob(terrain, NULL, NULL, 0, pzmc_buf, pzmc_cap);
			}

			char path[64];
			int plen = snprintf(path, sizeof(path), "cell/%u_%u.pzmc", ci, cj);
			OwSpkBuildAddReq req;
			memset(&req, 0, sizeof(req));
			req.path = (uint64_t)(uintptr_t)path;
			req.path_len = (uint64_t)plen;
			req.payload = (uint64_t)(uintptr_t)pzmc_buf;
			req.payload_len = (uint64_t)blob_len;
			req.codec = OW_SPK_COMP_LZ4;
			rc = ow_spk_build_add(&builder, &req);
			if (rc != OW_SPK_OK) {
				free(out_buf); free(work_buf); free(terrain); free(roofs); free(pzmc_buf); free(props);
				return -1;
			}
		}
	}

	uint64_t file_bytes = 0;
	rc = ow_spk_build_finish(&builder, &file_bytes);
	if (rc != OW_SPK_OK) {
		free(out_buf); free(work_buf); free(terrain); free(roofs); free(pzmc_buf); free(props);
		return -1;
	}
	FILE *fp = fopen(out_path, "wb");
	if (!fp || fwrite(out_buf, 1, (size_t)file_bytes, fp) != (size_t)file_bytes) {
		if (fp) fclose(fp);
		free(out_buf); free(work_buf); free(terrain); free(roofs); free(pzmc_buf); free(props);
		return -1;
	}
	fclose(fp);
	printf("PACKED_PZ_GRID path=%s cells=%ux%u imported=%u blobs=%u bytes=%llu\n",
		out_path, cells_x, cells_y, imported_cells, (unsigned)builder.blob_count, (unsigned long long)file_bytes);
	free(out_buf); free(work_buf); free(terrain); free(roofs); free(pzmc_buf); free(props);
	return 0;
}

static int inspect_spk(const char *spk_path) {
	WorldState tmp;
	memset(&tmp, 0, sizeof(tmp));
	int rc = mount_spk(&tmp, spk_path);
	if (rc != 0) {
		fprintf(stderr, "INSPECT_SPK_FAIL path=%s rc=%d\n", spk_path, rc);
		return 1;
	}
	uint64_t logical_sum = 0;
	uint64_t stored_sum = 0;
	for (uint32_t b = 0; b < tmp.spk_arch.meta.blob_count; b++) {
		OwSpkBlobEntry be;
		if (ow_spk_get_blob(&tmp.spk_arch, b, &be) == OW_SPK_OK) {
			logical_sum += be.logical_bytes;
			stored_sum += be.stored_bytes;
		}
	}
	printf("SPK_INSPECT path=%s file_bytes=%llu dirs=%u blobs=%u chunks=%u unique_logical=%llu unique_stored=%llu\n",
		spk_path,
		(unsigned long long)tmp.spk_arch.hdr.file_bytes,
		(unsigned)tmp.spk_arch.hdr.dir_count,
		(unsigned)tmp.spk_arch.meta.blob_count,
		(unsigned)tmp.spk_arch.meta.chunk_count,
		(unsigned long long)logical_sum,
		(unsigned long long)stored_sum);

	uint32_t m_idx = 0;
	if (ow_spk_find(&tmp.spk_arch, "meta/manifest.json", 18u, &m_idx) == OW_SPK_OK) {
		OwSpkDirEntry d;
		OwSpkBlobEntry b;
		if (ow_spk_get_dir(&tmp.spk_arch, m_idx, &d) == OW_SPK_OK
			&& ow_spk_get_blob(&tmp.spk_arch, d.blob_index, &b) == OW_SPK_OK
			&& b.logical_bytes < 4096u) {
			char mbuf[4096];
			OwSpkReadRange rr = { m_idx, 0, 0, (uint64_t)(uintptr_t)mbuf, b.logical_bytes, (uint64_t)(uintptr_t)tmp.spk_scratch, tmp.spk_scratch_cap };
			if (ow_spk_read_range(&tmp.spk_arch, &rr) == OW_SPK_OK) {
				mbuf[b.logical_bytes] = '\0';
				printf("SPK_MANIFEST %s\n", mbuf);
			}
		}
	}
	state_close(&tmp);
	return 0;
}

/* ---------- Sapphire Fixed-Point Heat Decay & Dead Sim Helpers ---------- */

static OwHeatDecayReq make_heat_decay_req(
	WorldState *s, uint32_t now_ds, uint32_t half_ds, uint32_t min_keep,
	uint32_t x0, uint32_t y0, uint32_t x1, uint32_t y1
) {
	OwHeatDecayReq req;
	memset(&req, 0, sizeof(req));
	req.heat = (uint64_t)(uintptr_t)s->heat_milli;
	req.ts = (uint64_t)(uintptr_t)s->heat_ts;
	if (half_ds > 0) {
		req.inv_half_q32 = ((256ULL << 32) + (uint64_t)(half_ds / 2u)) / (uint64_t)half_ds;
		req.max_dt = (half_ds > (0xffffffffu / 31u)) ? 0xffffffffu : (half_ds * 31u);
	} else {
		req.inv_half_q32 = 0;
		req.max_dt = 0xffffffffu;
	}
	req.now_ds = now_ds;
	req.min_keep = min_keep;
	req.width_sq = s->squares_x;
	req.x0 = x0;
	req.y0 = y0;
	req.x1 = x1;
	req.y1 = y1;
	return req;
}

static int parse_dead_deltas_json(WorldState *s, const char *json, size_t len) {
	memset(s->dead_moved, 0, (size_t)s->total_squares * sizeof(int32_t));
	const char *p = json;
	const char *end = json + len;
	while (p < end) {
		while (p < end && *p != '"') p++;
		if (p >= end) break;
		p++; /* skip '"' */
		char *ep = NULL;
		unsigned long cx = strtoul(p, &ep, 10);
		if (!ep || ep >= end || *ep != ',') break;
		p = ep + 1;
		unsigned long cy = strtoul(p, &ep, 10);
		if (!ep || ep >= end || *ep != '"') break;
		p = ep + 1;
		while (p < end && *p != ':') p++;
		if (p >= end) break;
		p++;
		while (p < end && (*p == ' ' || *p == '\t')) p++;
		long delta = strtol(p, &ep, 10);
		if (!ep || ep == p || ep > end) break;
		p = ep;
		if (cx < s->squares_x && cy < s->squares_y) {
			s->dead_moved[(uint64_t)cy * s->squares_x + cx] = (int32_t)delta;
		}
	}
	return 0;
}

static int dump_dead_deltas_json(const WorldState *s, char **out_json, uint32_t *out_len) {
	StrBuf sb = { NULL, 0, 0 };
	if (sb_append(&sb, "{") != 0) return -1;
	int first = 1;
	for (uint32_t cy = 0; cy < s->squares_y; cy++) {
		uint64_t row = (uint64_t)cy * s->squares_x;
		for (uint32_t cx = 0; cx < s->squares_x; cx++) {
			int32_t d = s->dead_moved[row + cx];
			if (d != 0) {
				char entry[64];
				int n = snprintf(entry, sizeof(entry), "%s\"%u,%u\":%d", first ? "" : ",", (unsigned)cx, (unsigned)cy, (int)d);
				if (sb_append_n(&sb, entry, (size_t)n) != 0) {
					free(sb.data);
					return -1;
				}
				first = 0;
			}
		}
	}
	if (sb_append(&sb, "}") != 0) {
		free(sb.data);
		return -1;
	}
	*out_json = sb.data;
	*out_len = (uint32_t)sb.len;
	return 0;
}

static void populate_home_mask(WorldState *s, const char *csv, size_t len) {
	if (!csv || len == 0) {
		if (s->home_mask) memset(s->home_mask, 0, (size_t)s->total_squares);
		return;
	}
	if (!s->home_mask) {
		s->home_mask = (uint8_t *)calloc((size_t)s->total_squares, sizeof(uint8_t));
		if (!s->home_mask) return;
	} else {
		memset(s->home_mask, 0, (size_t)s->total_squares);
	}
	const char *p = csv;
	const char *end = csv + len;
	while (p < end) {
		while (p < end && (*p == ';' || *p == ' ' || *p == '\n' || *p == '\r' || *p == '\t')) p++;
		if (p >= end) break;
		char *ep = NULL;
		unsigned long cx = strtoul(p, &ep, 10);
		if (!ep || ep >= end || *ep != ',') {
			while (p < end && *p != ';') p++;
			continue;
		}
		p = ep + 1;
		unsigned long cy = strtoul(p, &ep, 10);
		if (!ep || ep == p || ep > end) {
			while (p < end && *p != ';') p++;
			continue;
		}
		p = ep;
		if (cx < s->squares_x && cy < s->squares_y) {
			s->home_mask[(uint64_t)cy * s->squares_x + cx] = 1u;
		}
	}
}

/* ---------- Comprehensive Stress Tests & Native Microbenchmarks ---------- */

static int run_self_test(const char *tmp_dir) {
	ensure_dirs(tmp_dir);
	char spk_path[1024];
	snprintf(spk_path, sizeof(spk_path), "%s/knox_demo.spk", tmp_dir);
	if (pack_knox_demo_spk(spk_path) != 0) {
		fprintf(stderr, "FAIL: pack_knox_demo_spk\n");
		return 1;
	}
	if (inspect_spk(spk_path) != 0) {
		fprintf(stderr, "FAIL: inspect_spk\n");
		return 1;
	}

	/* 1. Test external --pack-pz-grid importer (text + bin -> PZMC SPK) */
	char pz_src[1024], pz_spk[1024], cell_txt[1100];
	snprintf(pz_src, sizeof(pz_src), "%s/pz_export", tmp_dir);
	snprintf(pz_spk, sizeof(pz_spk), "%s/pz_grid.spk", tmp_dir);
	ensure_dirs(pz_src);
	snprintf(cell_txt, sizeof(cell_txt), "%s/cell_1_2.txt", pz_src);
	{
		FILE *tf = fopen(cell_txt, "w");
		if (!tf) { fprintf(stderr, "FAIL: create pz txt\n"); return 1; }
		fprintf(tf, "BASE 1\nRECT_TERRAIN 10 10 20 20 8\nRECT_ROOF 10 10 20 20 2\nPROP 12 12 6 4 2 2 1\n");
		fclose(tf);
	}
	if (pack_pz_grid_spk(pz_src, pz_spk, 4u, 4u) != 0) {
		fprintf(stderr, "FAIL: pack_pz_grid_spk\n");
		return 1;
	}
	if (state_open(&g_state, tmp_dir, 1024u, 1024u, 99u, pz_spk) != 0) {
		fprintf(stderr, "FAIL: state_open pz_grid\n");
		return 1;
	}
	{
		char *mjson = NULL;
		uint32_t mlen = 0;
		if (spk_read_square_meta_json(&g_state, 8u, 16u, &mjson, &mlen) != 1
			|| !strstr(mjson, "\"r\":\"")
			|| !strstr(mjson, "[397,6,4,2,2,1]")) {
			fprintf(stderr, "FAIL: pz_grid meta mismatch: %s\n", mjson ? mjson : "(null)");
			free(mjson);
			return 1;
		}
		free(mjson);
		uint8_t *mbin = NULL;
		uint32_t mblen = 0;
		if (spk_read_square_meta_bin(&g_state, 8u, 16u, &mbin, &mblen) != 1
			|| mblen != 1024u + 1u + 1024u + 4u + 8u
			|| mbin[1024] != 1u
			|| read_u32_le(mbin + 2049u) != 1u
			|| read_u16_le(mbin + 2053u) != 397u
			|| read_u16_le(mbin + 2055u) != 6u
			|| mbin[2057u] != 4u || mbin[2058u] != 2u || mbin[2059u] != 2u || mbin[2060u] != 1u) {
			fprintf(stderr, "FAIL: pz_grid meta_bin mismatch len=%u\n", mblen);
			free(mbin);
			return 1;
		}
		free(mbin);
	}

	/* 2. Open full 19,968 x 16,128 Knox County PZMC SPK + WAL */
	uint64_t t_open0 = now_us();
	if (state_open(&g_state, tmp_dir, 19968u, 16128u, 424242u, spk_path) != 0) {
		fprintf(stderr, "FAIL: state_open knox\n");
		return 1;
	}
	uint64_t t_open_us = now_us() - t_open0;

	/* 2a. SPK multi-layer Muldraugh check + 1-cell cache latency benchmark */
	uint8_t *sq = NULL;
	uint32_t sq_len = 0;
	uint64_t t_spk0 = now_us();
	if (spk_read_square(&g_state, 35u * 8u + 1u, 31u * 8u + 1u, &sq, &sq_len) != 1 || sq_len != 1024u) {
		fprintf(stderr, "FAIL: spk_read_square Muldraugh\n");
		free(sq);
		return 1;
	}
	uint64_t t_spk_cold = now_us() - t_spk0;
	if (sq[8u * 32u + 8u] != 9u || sq[9u * 32u + 9u] != 8u) {
		fprintf(stderr, "FAIL: spk tile mismatch (%u, %u)\n", sq[8u * 32u + 8u], sq[9u * 32u + 9u]);
		free(sq);
		return 1;
	}
	free(sq);
	uint64_t t_spk1 = now_us();
	for (uint32_t s_i = 0; s_i < 64u; s_i++) {
		char *mj = NULL;
		uint32_t ml = 0;
		if (spk_read_square_meta_json(&g_state, 35u * 8u + (s_i % 8u), 31u * 8u + (s_i / 8u), &mj, &ml) != 1) {
			fprintf(stderr, "FAIL: spk_read_square_meta_json Muldraugh sub %u\n", s_i);
			free(mj);
			return 1;
		}
		if (s_i == 9u && (!strstr(mj, "\"r\":\"") || !strstr(mj, "\"p\":["))) {
			fprintf(stderr, "FAIL: expected roof + props in Muldraugh building\n");
			free(mj);
			return 1;
		}
		if (s_i == 9u) {
			uint8_t *mb = NULL;
			uint32_t mbl = 0;
			if (spk_read_square_meta_bin(&g_state, 35u * 8u + 1u, 31u * 8u + 1u, &mb, &mbl) != 1
				|| mbl < 2053u || mb[1024] != 1u
				|| memcmp(mb, mj + 6, 1024u) != 0
				|| read_u32_le(mb + 2049u) == 0u) {
				fprintf(stderr, "FAIL: spk_read_square_meta_bin Muldraugh mismatch len=%u\n", mbl);
				free(mb);
				free(mj);
				return 1;
			}
			free(mb);
		}
		free(mj);
	}
	uint64_t t_spk_64 = now_us() - t_spk1;

	/* 2b. Verify 32-cell LRU cache holds all 5 Knox County towns simultaneously with zero thrashing */
	{
		const uint32_t town_cells[5][2] = { {35u, 31u}, {52u, 45u}, {22u, 52u}, {27u, 18u}, {58u, 56u} };
		uint64_t misses_before = g_state.spk_cache_misses;
		uint64_t hits_before = g_state.spk_cache_hits;
		for (int round = 0; round < 3; round++) {
			for (int t = 0; t < 5; t++) {
				uint8_t *tsq = NULL;
				uint32_t tlen = 0;
				if (spk_read_square(&g_state, town_cells[t][0] * 8u, town_cells[t][1] * 8u, &tsq, &tlen) != 1 || tlen != 1024u) {
					fprintf(stderr, "FAIL: lru town read %d\n", t);
					free(tsq);
					return 1;
				}
				free(tsq);
			}
		}
		/* Muldraugh (35,31) was already cached; 4 new towns miss once, remaining 11 reads must all hit! */
		if ((g_state.spk_cache_misses - misses_before) != 4u || (g_state.spk_cache_hits - hits_before) != 11u) {
			fprintf(stderr, "FAIL: 32-cell SPK LRU misses=%llu hits=%llu (expected 4 misses, 11 hits)\n",
				(unsigned long long)(g_state.spk_cache_misses - misses_before),
				(unsigned long long)(g_state.spk_cache_hits - hits_before));
			return 1;
		}
	}

	/* 3. Large payloads (>256 KB, 1 MiB, 4 MiB dense town JSON) + LZ4 ratio */
	const uint32_t sizes[3] = { 300u * 1024u, 1024u * 1024u, 3u * 1024u * 1024u + 512u * 1024u };
	uint64_t raw_before = g_state.lz4_raw_bytes;
	uint64_t stored_before = g_state.lz4_stored_bytes;
	uint64_t t_lg0 = now_us();
	for (int si = 0; si < 3; si++) {
		uint32_t sz = sizes[si];
		char *big = (char *)malloc(sz + 1u);
		if (!big) { fprintf(stderr, "FAIL: oom big\n"); return 1; }
		const char *pat = "{\"t\":\"/turf/floor/wood\",\"m\":[{\"t\":\"/obj/structure/closet/cabinet\",\"v\":{\"name\":\"cabinet\",\"ground_stock\":\"100,200\"}}]},";
		size_t plen = strlen(pat);
		size_t pos = 0;
		big[pos++] = '{';
		while (pos + plen + 8u < sz) {
			memcpy(big + pos, pat, plen);
			/* Inject varying digit so LZ4 still compresses realistic JSON */
			big[pos + 10] = (char)('a' + ((pos / plen) % 26u));
			pos += plen;
		}
		while (pos + 1u < sz) big[pos++] = ' ';
		big[pos++] = '}';
		big[pos] = '\0';
		if (kkv_put_bytes(&g_state, make_square_key(500u + (uint32_t)si, 400u), (const uint8_t *)big, sz) != 0) {
			fprintf(stderr, "FAIL: large put sz=%u\n", sz);
			free(big);
			return 1;
		}
		uint8_t *got = NULL;
		uint32_t got_len = 0;
		if (kkv_get_bytes(&g_state, make_square_key(500u + (uint32_t)si, 400u), &got, &got_len) != 1
			|| got_len != sz || memcmp(got, big, sz) != 0) {
			fprintf(stderr, "FAIL: large get mismatch sz=%u got=%u\n", sz, got_len);
			free(got);
			free(big);
			return 1;
		}
		free(got);
		free(big);
	}
	uint64_t t_lg_us = now_us() - t_lg0;
	double lz4_ratio = (double)(g_state.lz4_raw_bytes - raw_before) / (double)(g_state.lz4_stored_bytes - stored_before);

	/* Delete the 3 large test squares before churn test */
	for (uint32_t si = 0; si < 3u; si++) {
		if (kkv_del_key(&g_state, make_square_key(500u + si, 400u)) != 0) {
			fprintf(stderr, "FAIL: del large\n");
			return 1;
		}
	}

	/* 4. 1,200-square churn (3 overwrites each + 200 deletes -> 1,000 live squares) + atomic WAL compaction */
	uint64_t t_churn0 = now_us();
	char rec_buf[512];
	for (uint32_t pass = 0; pass < 3u; pass++) {
		for (uint32_t i = 0; i < 1200u; i++) {
			int n = snprintf(rec_buf, sizeof(rec_buf),
				"{\"v\":1,\"tiles\":{\"17\":{\"t\":\"/turf/floor/wood\",\"m\":[{\"t\":\"/obj/item/weapon/paper\",\"v\":{\"name\":\"sq_%u_p_%u\"}}]}}}",
				i, pass);
			if (kkv_put_bytes(&g_state, make_square_key(i % 600u, i / 600u + 10u), (const uint8_t *)rec_buf, (uint32_t)n) != 0) {
				fprintf(stderr, "FAIL: churn put i=%u pass=%u\n", i, pass);
				return 1;
			}
		}
	}
	for (uint32_t i = 1000u; i < 1200u; i++) {
		if (kkv_del_key(&g_state, make_square_key(i % 600u, i / 600u + 10u)) != 0) {
			fprintf(stderr, "FAIL: churn del i=%u\n", i);
			return 1;
		}
	}
	uint64_t t_churn_us = now_us() - t_churn0;
	if (g_state.live_squares != 1000u || g_state.index.tombstones < 200u) {
		fprintf(stderr, "FAIL: expected 1000 live & >=200 tombstones, got live=%llu tombs=%llu\n",
			(unsigned long long)g_state.live_squares, (unsigned long long)g_state.index.tombstones);
		return 1;
	}

	uint64_t c_before = 0, c_after = 0, c_tombs = 0, c_us = 0;
	if (wal_compact(&g_state, &c_before, &c_after, &c_tombs, &c_us) != 0) {
		fprintf(stderr, "FAIL: wal_compact\n");
		return 1;
	}
	if (c_after >= c_before || g_state.index.tombstones != 0 || g_state.live_squares != 1000u) {
		fprintf(stderr, "FAIL: compact post-check before=%llu after=%llu tombs=%llu live=%llu\n",
			(unsigned long long)c_before, (unsigned long long)c_after,
			(unsigned long long)g_state.index.tombstones, (unsigned long long)g_state.live_squares);
		return 1;
	}

	/* 5. Crash torn-tail recovery test: append corrupt tail bytes, reopen, verify exact truncation & 1,000 live squares */
	{
		char saved_wal_path[1088];
		snprintf(saved_wal_path, sizeof(saved_wal_path), "%s", g_state.wal_path);
		state_close(&g_state);
		FILE *corrupt = fopen(saved_wal_path, "ab");
		if (!corrupt) { fprintf(stderr, "FAIL: open for torn tail\n"); return 1; }
		const uint8_t junk[37] = { 'W','A','L','1', 1,0,0,0, 99,0,0,0, 0xde,0xad,0xbe,0xef, 1,2,3,4,5 };
		fwrite(junk, 1, sizeof(junk), corrupt);
		fclose(corrupt);
	}
	if (state_open(&g_state, tmp_dir, 19968u, 16128u, 424242u, spk_path) != 0) {
		fprintf(stderr, "FAIL: state_open torn tail replay\n");
		return 1;
	}
	if (g_state.torn_tail_bytes != 37u || g_state.live_squares != 1000u || g_state.wal_write_off != c_after) {
		fprintf(stderr, "FAIL: torn tail recovery torn=%llu live=%llu off=%llu expected=%llu\n",
			(unsigned long long)g_state.torn_tail_bytes, (unsigned long long)g_state.live_squares,
			(unsigned long long)g_state.wal_write_off, (unsigned long long)c_after);
		return 1;
	}
	/* Verify live square #999 has pass 2 value and deleted square #1050 is NOT FOUND */
	{
		uint8_t *got = NULL;
		uint32_t gl = 0;
		if (kkv_get_bytes(&g_state, make_square_key(999u % 600u, 999u / 600u + 10u), &got, &gl) != 1
			|| !strstr((const char *)got, "sq_999_p_2")) {
			fprintf(stderr, "FAIL: post-compact live read mismatch\n");
			free(got);
			return 1;
		}
		free(got);
		if (kkv_get_bytes(&g_state, make_square_key(1050u % 600u, 1050u / 600u + 10u), &got, &gl) != 0) {
			fprintf(stderr, "FAIL: deleted square resurrected after compact\n");
			free(got);
			return 1;
		}
	}

	/* 6. 64-bit Sapphire spatial sim kernels & throughput benchmarks (full 624 x 504 = 314,496 squares) */
	g_state.dead_counts[100u + 200u * g_state.squares_x] = 35u;
	g_state.dead_counts[623u + 503u * g_state.squares_x] = 65u;
	g_state.dead_counts[102u + 201u * g_state.squares_x] = 50u;
	uint64_t t_sim0 = now_us();
	uint64_t dsum = ow_dead_sum(g_state.dead_counts, g_state.total_squares);
	uint64_t t_dsum_us = now_us() - t_sim0;
	if (dsum != 150u) {
		fprintf(stderr, "FAIL: ow_dead_sum=%llu expected 150\n", (unsigned long long)dsum);
		return 1;
	}
	OwHotScanReq rreq = { (uint64_t)(uintptr_t)g_state.dead_counts, g_state.squares_x, 95u, 195u, 110u, 210u, 0u };
	uint64_t rsum = ow_dead_sum_rect(&rreq);
	if (rsum != 85u) {
		fprintf(stderr, "FAIL: ow_dead_sum_rect=%llu expected 85\n", (unsigned long long)rsum);
		return 1;
	}

	/* Horde pull conservation test (12 Chebyshev rings around 100,200) */
	OwHordePullReq preq = { (uint64_t)(uintptr_t)g_state.dead_counts, g_state.squares_x, g_state.squares_y, 100u, 200u, 12u, 19661u /* 0.3 */ };
	uint64_t t_pull0 = now_us();
	uint64_t moved = ow_horde_pull_ring(&preq);
	uint64_t t_pull_us = now_us() - t_pull0;
	uint64_t dsum_after = ow_dead_sum(g_state.dead_counts, g_state.total_squares);
	if (moved == 0 || dsum_after != dsum) {
		fprintf(stderr, "FAIL: horde pull moved=%llu sum_before=%llu sum_after=%llu\n",
			(unsigned long long)moved, (unsigned long long)dsum, (unsigned long long)dsum_after);
		return 1;
	}

	/* Batch fixed-point heat decay benchmark + accuracy check across full 624 x 504 grid */
	for (uint32_t i = 0; i < 4000u; i++) {
		uint64_t idx = (uint64_t)((i * 73u) % g_state.total_squares);
		g_state.heat_milli[idx] = 100000u;
		g_state.heat_ts[idx] = 1000u;
	}
	g_state.heat_milli[253u + 249u * g_state.squares_x] = 400000u;
	g_state.heat_ts[253u + 249u * g_state.squares_x] = 1000u;
	/* Advance by exactly 1 half-life (6000 ds -> now = 7000 ds): expect 400,000 -> 200,000! */
	OwHeatDecayReq dreq = make_heat_decay_req(&g_state, 7000u, 6000u, 1000u, 0u, 0u, g_state.squares_x - 1u, g_state.squares_y - 1u);
	uint64_t t_dec0 = now_us();
	uint64_t active_hot = ow_heat_decay_batch(&dreq);
	uint64_t t_dec_us = now_us() - t_dec0;
	uint32_t decayed_val = g_state.heat_milli[253u + 249u * g_state.squares_x];
	if (decayed_val < 199500u || decayed_val > 200500u || active_hot < 1000u) {
		fprintf(stderr, "FAIL: ow_heat_decay_batch val=%u active=%llu\n", decayed_val, (unsigned long long)active_hot);
		return 1;
	}

	OwHotScanReq hreq = { (uint64_t)(uintptr_t)g_state.heat_milli, g_state.squares_x, 0u, 0u, g_state.squares_x - 1u, g_state.squares_y - 1u, 0u };
	uint64_t t_hot0 = now_us();
	uint64_t hres = ow_hottest_scan(&hreq);
	uint64_t t_hot_us = now_us() - t_hot0;
	uint32_t bh = (uint32_t)(hres >> 32);
	uint32_t bx = (uint32_t)((hres >> 16) & 0xffffu);
	uint32_t by = (uint32_t)(hres & 0xffffu);
	if (bh != decayed_val || bx != 253u || by != 249u) {
		fprintf(stderr, "FAIL: ow_hottest_scan bh=%u bx=%u by=%u\n", bh, bx, by);
		return 1;
	}

	/* Signed dead_moved + ow_dead_come_back test (skips heated & home squares) */
	uint64_t idx_cold = 10u + 10u * g_state.squares_x;
	uint64_t idx_hot  = 253u + 249u * g_state.squares_x;
	uint64_t idx_home = 20u + 20u * g_state.squares_x;
	g_state.heat_milli[idx_cold] = 0u;
	g_state.heat_milli[idx_home] = 0u;
	g_state.dead_moved[idx_cold] = -40;
	g_state.dead_moved[idx_hot]  = -40;
	g_state.dead_moved[idx_home] = -40;
	populate_home_mask(&g_state, "20,20", 5u);
	OwDeadReturnReq ret_req = {
		(uint64_t)(uintptr_t)g_state.dead_moved,
		(uint64_t)(uintptr_t)g_state.heat_milli,
		(uint64_t)(uintptr_t)g_state.home_mask,
		g_state.total_squares,
		(uint32_t)((250ULL * 65536ULL) / 1000ULL), /* 25% return */
		12345u
	};
	uint64_t t_ret0 = now_us();
	uint64_t returned = ow_dead_come_back(&ret_req);
	uint64_t t_ret_us = now_us() - t_ret0;
	if (returned != 10u || g_state.dead_moved[idx_cold] != -30
		|| g_state.dead_moved[idx_hot] != -40 || g_state.dead_moved[idx_home] != -40) {
		fprintf(stderr, "FAIL: ow_dead_come_back ret=%llu cold=%d hot=%d home=%d\n",
			(unsigned long long)returned, g_state.dead_moved[idx_cold],
			g_state.dead_moved[idx_hot], g_state.dead_moved[idx_home]);
		return 1;
	}
	int64_t delta_sum = ow_dead_delta_sum(g_state.dead_moved, g_state.total_squares);
	if (delta_sum != -110) {
		fprintf(stderr, "FAIL: ow_dead_delta_sum=%lld expected -110\n", (long long)delta_sum);
		return 1;
	}

	/* Protocol rev 5 Sapphire ow_ground_hash_batch exact parity check against reference DM ground_hash */
	{
		uint32_t pairs[8] = { 0u, 0u, 311u, 240u, 19967u, 16127u, 623u, 503u };
		uint32_t out_h[4] = { 0u, 0u, 0u, 0u };
		OwHashBatchReq hbreq = { (uint64_t)(uintptr_t)pairs, (uint64_t)(uintptr_t)out_h, 4ULL, 1234567u, 90u };
		uint64_t hdone = ow_ground_hash_batch(&hbreq);
		if (hdone != 4ULL) {
			fprintf(stderr, "FAIL: ow_ground_hash_batch count=%llu\n", (unsigned long long)hdone);
			return 1;
		}
		for (uint32_t hi = 0; hi < 4u; hi++) {
			uint64_t ref = 1234567ULL % 65521ULL;
			ref = (ref * 251ULL + (uint64_t)pairs[hi * 2u]) % 65521ULL;
			ref = (ref * 251ULL + (uint64_t)pairs[hi * 2u + 1u]) % 65521ULL;
			ref = (ref * 251ULL + 90ULL) % 65521ULL;
			uint64_t m1 = ref % 4093ULL;
			ref = ((m1 * m1) % 65521ULL + ref * 7ULL) % 65521ULL;
			uint64_t m2 = ref % 4091ULL;
			ref = ((m2 * m2) % 65521ULL + ref * 11ULL + 17ULL) % 65521ULL;
			if (out_h[hi] != (uint32_t)ref) {
				fprintf(stderr, "FAIL: ow_ground_hash_batch[%u]=%u expected %u\n", hi, out_h[hi], (unsigned)ref);
				return 1;
			}
		}
	}

	state_close(&g_state);
	printf("BENCH_NATIVE open_19968_us=%llu large_4.8MB_rw_us=%llu lz4_ratio=%.2fx churn_3800ops_us=%llu compact=%llu->%lluB(%lluus,tombs=%llu) torn_tail=%uB spk_cold=%lluus spk_64sq=%lluus sim_dead_sum=%lluus sim_decay_314k=%lluus sim_hottest_314k=%lluus sim_pull=%lluus sim_come_back_314k=%lluus\n",
		(unsigned long long)t_open_us,
		(unsigned long long)t_lg_us, lz4_ratio,
		(unsigned long long)t_churn_us,
		(unsigned long long)c_before, (unsigned long long)c_after, (unsigned long long)c_us, (unsigned long long)c_tombs,
		37u,
		(unsigned long long)t_spk_cold, (unsigned long long)t_spk_64,
		(unsigned long long)t_dsum_us, (unsigned long long)t_dec_us,
		(unsigned long long)t_hot_us, (unsigned long long)t_pull_us, (unsigned long long)t_ret_us);
	printf("PASS outbreak_world self-test: 4MiB+LZ4(%.2fx), WAL compact(%llu->%lluB), torn-tail(37B), PZMC Knox+Grid SPK, Sapphire sim kernels verified!\n",
		lz4_ratio, (unsigned long long)c_before, (unsigned long long)c_after);
	return 0;
}

/* ---------- Raw Unbuffered Binary Framed IPC on stdin / stdout ---------- */

static int ipc_read_exact(void *buf, size_t n) {
	uint8_t *p = (uint8_t *)buf;
	while (n > 0) {
#ifdef _WIN32
		HANDLE h = GetStdHandle(STD_INPUT_HANDLE);
		DWORD chunk = n > (1024u * 1024u) ? (1024u * 1024u) : (DWORD)n;
		DWORD got = 0;
		if (!ReadFile(h, p, chunk, &got, NULL) || got == 0) return 0;
#else
		ssize_t got = read(STDIN_FILENO, p, n);
		if (got < 0 && errno == EINTR) continue;
		if (got <= 0) return 0;
#endif
		p += got;
		n -= (size_t)got;
	}
	return 1;
}

static int ipc_write_all(const void *buf, size_t n) {
	const uint8_t *p = (const uint8_t *)buf;
	while (n > 0) {
#ifdef _WIN32
		HANDLE h = GetStdHandle(STD_OUTPUT_HANDLE);
		DWORD chunk = n > (1024u * 1024u) ? (1024u * 1024u) : (DWORD)n;
		DWORD put = 0;
		if (!WriteFile(h, p, chunk, &put, NULL) || put == 0) return 0;
#else
		ssize_t put = write(STDOUT_FILENO, p, n);
		if (put < 0 && errno == EINTR) continue;
		if (put <= 0) return 0;
#endif
		p += put;
		n -= (size_t)put;
	}
	return 1;
}

static int write_reply(uint8_t status, const void *data, uint32_t len) {
	uint8_t hdr[5];
	hdr[0] = status;
	write_u32_le(hdr + 1, len);
	if (!ipc_write_all(hdr, 5)) return 0;
	if (len > 0 && !ipc_write_all(data, len)) return 0;
	return 1;
}

static int write_reply_str(uint8_t status, const char *s) {
	return write_reply(status, s, (uint32_t)strlen(s));
}

int main(int argc, char **argv) {
	if (argc >= 3 && strcmp(argv[1], "--pack-knox-demo") == 0) {
		return pack_knox_demo_spk(argv[2]) == 0 ? 0 : 1;
	}
	if (argc >= 4 && strcmp(argv[1], "--pack-pz-grid") == 0) {
		uint32_t cx = (argc >= 5) ? (uint32_t)strtoul(argv[4], NULL, 10) : 78u;
		uint32_t cy = (argc >= 6) ? (uint32_t)strtoul(argv[5], NULL, 10) : 63u;
		return pack_pz_grid_spk(argv[2], argv[3], cx, cy) == 0 ? 0 : 1;
	}
	if (argc >= 3 && strcmp(argv[1], "--inspect-spk") == 0) {
		return inspect_spk(argv[2]);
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
		if (!ipc_read_exact(hdr, 5)) break;
		uint8_t op = hdr[0];
		uint32_t len = read_u32_le(hdr + 1);
		if (len > OW_MAX_FRAME_BYTES) {
			write_reply_str(OW_STATUS_ERR, "ERR:payload too large");
			break;
		}
		if ((size_t)len + 1u > req_cap) {
			size_t new_cap = (size_t)len + 1u;
			uint8_t *p = (uint8_t *)realloc(req_buf, new_cap);
			if (!p) {
				write_reply_str(OW_STATUS_ERR, "ERR:oom");
				break;
			}
			req_buf = p;
			req_cap = new_cap;
		}
		if (len > 0 && !ipc_read_exact(req_buf, len)) break;
		req_buf[len] = '\0';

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
			if (16u + (uint32_t)flen + (uint32_t)slen > len) {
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
			uint64_t open_t0 = now_us();
			int rc = state_open(&g_state, folder, w, h, seed, spk_path[0] ? spk_path : NULL);
			uint64_t open_us = now_us() - open_t0;
			if (rc != 0) {
				char msg[128];
				snprintf(msg, sizeof(msg), "ERR:open failed rc=%d", rc);
				write_reply_str(OW_STATUS_ERR, msg);
			} else {
				char resp[384];
				snprintf(resp, sizeof(resp),
					"{\"ok\":1,\"width\":%u,\"height\":%u,\"squares_x\":%u,\"squares_y\":%u,\"live\":%llu,\"spk\":%d,\"spk_entries\":%u,\"torn_tail_bytes\":%llu,\"open_us\":%llu}",
					g_state.width, g_state.height, g_state.squares_x, g_state.squares_y,
					(unsigned long long)g_state.live_squares,
					g_state.spk_loaded, g_state.spk_loaded ? g_state.spk_arch.hdr.dir_count : 0u,
					(unsigned long long)g_state.torn_tail_bytes,
					(unsigned long long)open_us);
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
		} else if (op == OW_OP_COMPACT) {
			if (!g_state.opened) {
				write_reply_str(OW_STATUS_ERR, "{\"ok\":0,\"err\":\"not open\"}");
				continue;
			}
			uint64_t b0 = 0, b1 = 0, tombs = 0, us = 0;
			if (wal_compact(&g_state, &b0, &b1, &tombs, &us) != 0) {
				write_reply_str(OW_STATUS_ERR, "{\"ok\":0,\"err\":\"compact failed\"}");
			} else {
				uint64_t reclaimed = (b0 > b1) ? (b0 - b1) : 0ULL;
				char resp[320];
				snprintf(resp, sizeof(resp),
					"{\"ok\":1,\"live_squares\":%llu,\"before_bytes\":%llu,\"after_bytes\":%llu,\"reclaimed_bytes\":%llu,\"tombstones_cleared\":%llu,\"compactions\":%llu,\"elapsed_us\":%llu}",
					(unsigned long long)g_state.live_squares,
					(unsigned long long)b0, (unsigned long long)b1,
					(unsigned long long)reclaimed, (unsigned long long)tombs,
					(unsigned long long)g_state.compactions, (unsigned long long)us);
				write_reply_str(OW_STATUS_OK, resp);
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
		} else if (op == OW_OP_SIM_ADD_DEAD_DELTA) {
			if (len < 12u || !g_state.opened) { write_reply_str(OW_STATUS_ERR, "ERR:bad delta add"); continue; }
			uint32_t cx = read_u32_le(req_buf), cy = read_u32_le(req_buf + 4);
			int32_t delta = read_i32_le(req_buf + 8);
			if (cx >= g_state.squares_x || cy >= g_state.squares_y) { write_reply_str(OW_STATUS_ERR, "ERR:oob"); continue; }
			uint64_t idx = (uint64_t)cy * g_state.squares_x + cx;
			int64_t sum = (int64_t)g_state.dead_moved[idx] + (int64_t)delta;
			if (sum > 2147483647LL) sum = 2147483647LL;
			if (sum < -2147483648LL) sum = -2147483648LL;
			g_state.dead_moved[idx] = (int32_t)sum;
			uint8_t out[4];
			write_u32_le(out, (uint32_t)g_state.dead_moved[idx]);
			write_reply(OW_STATUS_OK, out, 4u);
		} else if (op == OW_OP_SIM_GET_DEAD_DELTA) {
			if (len < 8u || !g_state.opened) { write_reply_str(OW_STATUS_ERR, "ERR:bad delta get"); continue; }
			uint32_t cx = read_u32_le(req_buf), cy = read_u32_le(req_buf + 4);
			int32_t v = (cx < g_state.squares_x && cy < g_state.squares_y) ? g_state.dead_moved[(uint64_t)cy * g_state.squares_x + cx] : 0;
			uint8_t out[4];
			write_u32_le(out, (uint32_t)v);
			write_reply(OW_STATUS_OK, out, 4u);
		} else if (op == OW_OP_SIM_DEAD_DELTAS_DUMP) {
			if (!g_state.opened) { write_reply_str(OW_STATUS_ERR, "ERR:not open"); continue; }
			char *json = NULL;
			uint32_t jlen = 0;
			if (dump_dead_deltas_json(&g_state, &json, &jlen) != 0) {
				write_reply_str(OW_STATUS_ERR, "ERR:oom");
			} else {
				write_reply(OW_STATUS_OK, json, jlen);
				free(json);
			}
		} else if (op == OW_OP_SIM_DEAD_DELTAS_LOAD) {
			if (!g_state.opened) { write_reply_str(OW_STATUS_ERR, "ERR:not open"); continue; }
			parse_dead_deltas_json(&g_state, (const char *)req_buf, len);
			write_reply_str(OW_STATUS_OK, "OK");
		} else if (op == OW_OP_SIM_WARM) {
			if (len < 20u || !g_state.opened) { write_reply_str(OW_STATUS_ERR, "ERR:bad warm"); continue; }
			uint32_t cx = read_u32_le(req_buf), cy = read_u32_le(req_buf + 4);
			uint32_t amt = read_u32_le(req_buf + 8), now_ds = read_u32_le(req_buf + 12), half_ds = read_u32_le(req_buf + 16);
			if (cx >= g_state.squares_x || cy >= g_state.squares_y) { write_reply_str(OW_STATUS_ERR, "ERR:oob"); continue; }
			OwHeatDecayReq dreq = make_heat_decay_req(&g_state, now_ds, half_ds, 0u, cx, cy, cx, cy);
			(void)ow_heat_decay_batch(&dreq);
			uint64_t idx = (uint64_t)cy * g_state.squares_x + cx;
			uint64_t sum = (uint64_t)g_state.heat_milli[idx] + (uint64_t)amt;
			g_state.heat_milli[idx] = sum > 0xffffffffULL ? 0xffffffffu : (uint32_t)sum;
			g_state.heat_ts[idx] = now_ds;
			uint8_t out[4];
			write_u32_le(out, g_state.heat_milli[idx]);
			write_reply(OW_STATUS_OK, out, 4u);
		} else if (op == OW_OP_SIM_HEAT_GET) {
			if (len < 16u || !g_state.opened) { write_reply_str(OW_STATUS_ERR, "ERR:bad heat get"); continue; }
			uint32_t cx = read_u32_le(req_buf), cy = read_u32_le(req_buf + 4);
			uint32_t now_ds = read_u32_le(req_buf + 8), half_ds = read_u32_le(req_buf + 12);
			uint32_t val = 0;
			if (cx < g_state.squares_x && cy < g_state.squares_y) {
				OwHeatDecayReq dreq = make_heat_decay_req(&g_state, now_ds, half_ds, 0u, cx, cy, cx, cy);
				(void)ow_heat_decay_batch(&dreq);
				val = g_state.heat_milli[(uint64_t)cy * g_state.squares_x + cx];
			}
			uint8_t out[4];
			write_u32_le(out, val);
			write_reply(OW_STATUS_OK, out, 4u);
		} else if (op == OW_OP_SIM_HEAT_SET) {
			if (len < 16u || !g_state.opened) { write_reply_str(OW_STATUS_ERR, "ERR:bad heat set"); continue; }
			uint32_t cx = read_u32_le(req_buf), cy = read_u32_le(req_buf + 4);
			uint32_t hm = read_u32_le(req_buf + 8), ts = read_u32_le(req_buf + 12);
			if (cx >= g_state.squares_x || cy >= g_state.squares_y) { write_reply_str(OW_STATUS_ERR, "ERR:oob"); continue; }
			uint64_t idx = (uint64_t)cy * g_state.squares_x + cx;
			g_state.heat_milli[idx] = hm;
			g_state.heat_ts[idx] = ts;
			write_reply_str(OW_STATUS_OK, "OK");
		} else if (op == OW_OP_SIM_HEAT_DECAY_ALL) {
			if (len < 12u || !g_state.opened) { write_reply_str(OW_STATUS_ERR, "ERR:bad heat decay"); continue; }
			uint32_t now_ds = read_u32_le(req_buf), half_ds = read_u32_le(req_buf + 4), min_milli = read_u32_le(req_buf + 8);
			OwHeatDecayReq dreq = make_heat_decay_req(&g_state, now_ds, half_ds, min_milli, 0u, 0u, g_state.squares_x - 1u, g_state.squares_y - 1u);
			uint64_t active = ow_heat_decay_batch(&dreq);
			uint8_t out[4];
			write_u32_le(out, (uint32_t)(active > 0xffffffffULL ? 0xffffffffu : active));
			write_reply(OW_STATUS_OK, out, 4u);
		} else if (op == OW_OP_SIM_HOTTEST) {
			if (len < 20u || !g_state.opened) { write_reply_str(OW_STATUS_ERR, "ERR:bad hottest"); continue; }
			uint32_t cx = read_u32_le(req_buf), cy = read_u32_le(req_buf + 4);
			uint32_t rad = read_u32_le(req_buf + 8), now_ds = read_u32_le(req_buf + 12), half_ds = read_u32_le(req_buf + 16);
			uint32_t x0 = (cx > rad) ? (cx - rad) : 0u;
			uint32_t y0 = (cy > rad) ? (cy - rad) : 0u;
			uint64_t x1_64 = (uint64_t)cx + (uint64_t)rad;
			uint64_t y1_64 = (uint64_t)cy + (uint64_t)rad;
			uint32_t x1 = (x1_64 < g_state.squares_x) ? (uint32_t)x1_64 : (g_state.squares_x - 1u);
			uint32_t y1 = (y1_64 < g_state.squares_y) ? (uint32_t)y1_64 : (g_state.squares_y - 1u);
			if (x0 >= g_state.squares_x) x0 = g_state.squares_x - 1u;
			if (y0 >= g_state.squares_y) y0 = g_state.squares_y - 1u;

			OwHeatDecayReq dreq = make_heat_decay_req(&g_state, now_ds, half_ds, 0u, x0, y0, x1, y1);
			(void)ow_heat_decay_batch(&dreq);

			OwHotScanReq hreq = { (uint64_t)(uintptr_t)g_state.heat_milli, g_state.squares_x, x0, y0, x1, y1, 0u };
			uint64_t res = ow_hottest_scan(&hreq);
			uint8_t out[12];
			write_u32_le(out + 0, (uint32_t)((res >> 16) & 0xffffu));
			write_u32_le(out + 4, (uint32_t)(res & 0xffffu));
			write_u32_le(out + 8, (uint32_t)(res >> 32));
			write_reply(OW_STATUS_OK, out, 12u);
		} else if (op == OW_OP_SIM_DEAD_COME_BACK) {
			if (len < 16u || !g_state.opened) { write_reply_str(OW_STATUS_ERR, "ERR:bad come_back"); continue; }
			uint32_t now_ds = read_u32_le(req_buf + 0);
			uint32_t half_ds = read_u32_le(req_buf + 4);
			uint32_t ret_milli = read_u32_le(req_buf + 8);
			uint32_t seed_v = read_u32_le(req_buf + 12);
			OwHeatDecayReq dreq = make_heat_decay_req(&g_state, now_ds, half_ds, 0u, 0u, 0u, g_state.squares_x - 1u, g_state.squares_y - 1u);
			(void)ow_heat_decay_batch(&dreq);
			populate_home_mask(&g_state, (const char *)(req_buf + 16u), len - 16u);
			uint32_t ret_q16 = (ret_milli >= 1000u) ? 65536u : (uint32_t)(((uint64_t)ret_milli * 65536ULL + 500ULL) / 1000ULL);
			OwDeadReturnReq rreq = {
				(uint64_t)(uintptr_t)g_state.dead_moved,
				(uint64_t)(uintptr_t)g_state.heat_milli,
				(uint64_t)(uintptr_t)g_state.home_mask,
				g_state.total_squares,
				ret_q16,
				seed_v
			};
			uint64_t restored = ow_dead_come_back(&rreq);
			uint8_t out[4];
			write_u32_le(out, (uint32_t)(restored > 0xffffffffULL ? 0xffffffffu : restored));
			write_reply(OW_STATUS_OK, out, 4u);
		} else if (op == OW_OP_SIM_DEAD_SUM_RECT) {
			if (len < 16u || !g_state.opened) { write_reply_str(OW_STATUS_ERR, "ERR:bad dead rect"); continue; }
			uint32_t x0 = read_u32_le(req_buf), y0 = read_u32_le(req_buf + 4);
			uint32_t x1 = read_u32_le(req_buf + 8), y1 = read_u32_le(req_buf + 12);
			if (x1 >= g_state.squares_x) x1 = g_state.squares_x - 1u;
			if (y1 >= g_state.squares_y) y1 = g_state.squares_y - 1u;
			uint64_t sum = 0;
			if (x0 <= x1 && y0 <= y1) {
				OwHotScanReq rreq = { (uint64_t)(uintptr_t)g_state.dead_counts, g_state.squares_x, x0, y0, x1, y1, 0u };
				sum = ow_dead_sum_rect(&rreq);
			}
			uint8_t out[4];
			write_u32_le(out, (uint32_t)(sum > 0xffffffffULL ? 0xffffffffu : sum));
			write_reply(OW_STATUS_OK, out, 4u);
		} else if (op == OW_OP_SIM_HORDE_PULL) {
			if (len < 16u || !g_state.opened) { write_reply_str(OW_STATUS_ERR, "ERR:bad horde pull"); continue; }
			uint32_t cx = read_u32_le(req_buf), cy = read_u32_le(req_buf + 4);
			uint32_t rings = read_u32_le(req_buf + 8), share_milli = read_u32_le(req_buf + 12);
			if (rings > 32u) rings = 32u;
			uint32_t sq16 = (share_milli >= 1000u) ? 65536u : (uint32_t)(((uint64_t)share_milli * 65536ULL + 500ULL) / 1000ULL);
			OwHordePullReq preq = { (uint64_t)(uintptr_t)g_state.dead_counts, g_state.squares_x, g_state.squares_y, cx, cy, rings, sq16 };
			uint64_t mv = ow_horde_pull_ring(&preq);
			uint8_t out[4];
			write_u32_le(out, (uint32_t)(mv > 0xffffffffULL ? 0xffffffffu : mv));
			write_reply(OW_STATUS_OK, out, 4u);
		} else if (op == OW_OP_SIM_HEAT_BATCH) {
			if (len < 12u || !g_state.opened) { write_reply_str(OW_STATUS_ERR, "ERR:bad heat batch"); continue; }
			uint32_t now_ds = read_u32_le(req_buf + 0);
			uint32_t half_ds = read_u32_le(req_buf + 4);
			uint32_t count = read_u32_le(req_buf + 8);
			if (count > 65536u || 12u + (uint64_t)count * 8ULL > len) {
				write_reply_str(OW_STATUS_ERR, "ERR:heat batch bounds");
				continue;
			}
			uint32_t out_bytes = count * 4u;
			if (ensure_io_scratch(&g_state, out_bytes ? out_bytes : 4u) != 0) {
				write_reply_str(OW_STATUS_ERR, "ERR:oom");
				continue;
			}
			for (uint32_t i = 0; i < count; i++) {
				uint32_t cx = read_u32_le(req_buf + 12u + i * 8u);
				uint32_t cy = read_u32_le(req_buf + 12u + i * 8u + 4u);
				uint32_t val = 0u;
				if (cx < g_state.squares_x && cy < g_state.squares_y) {
					uint64_t idx = (uint64_t)cy * g_state.squares_x + cx;
					if (g_state.heat_milli[idx] > 0u) {
						OwHeatDecayReq dreq = make_heat_decay_req(&g_state, now_ds, half_ds, 0u, cx, cy, cx, cy);
						(void)ow_heat_decay_batch(&dreq);
						val = g_state.heat_milli[idx];
					}
				}
				write_u32_le(g_state.io_scratch + i * 4u, val);
			}
			write_reply(OW_STATUS_OK, g_state.io_scratch, out_bytes);
		} else if (op == OW_OP_SIM_WARM_BATCH) {
			if (len < 12u || !g_state.opened) { write_reply_str(OW_STATUS_ERR, "ERR:bad warm batch"); continue; }
			uint32_t now_ds = read_u32_le(req_buf + 0);
			uint32_t half_ds = read_u32_le(req_buf + 4);
			uint32_t count = read_u32_le(req_buf + 8);
			if (count > 65536u || 12u + (uint64_t)count * 12ULL > len) {
				write_reply_str(OW_STATUS_ERR, "ERR:warm batch bounds");
				continue;
			}
			for (uint32_t i = 0; i < count; i++) {
				uint32_t cx = read_u32_le(req_buf + 12u + i * 12u);
				uint32_t cy = read_u32_le(req_buf + 12u + i * 12u + 4u);
				uint32_t amt = read_u32_le(req_buf + 12u + i * 12u + 8u);
				if (cx < g_state.squares_x && cy < g_state.squares_y) {
					uint64_t idx = (uint64_t)cy * g_state.squares_x + cx;
					if (g_state.heat_milli[idx] > 0u) {
						OwHeatDecayReq dreq = make_heat_decay_req(&g_state, now_ds, half_ds, 0u, cx, cy, cx, cy);
						(void)ow_heat_decay_batch(&dreq);
					}
					uint64_t sum = (uint64_t)g_state.heat_milli[idx] + (uint64_t)amt;
					g_state.heat_milli[idx] = sum > 0xffffffffULL ? 0xffffffffu : (uint32_t)sum;
					g_state.heat_ts[idx] = now_ds;
				}
			}
			write_reply_str(OW_STATUS_OK, "OK");
		} else if (op == OW_OP_SIM_HORDE_PULL_DELTAS) {
			if (len < 24u || !g_state.opened) { write_reply_str(OW_STATUS_ERR, "ERR:bad horde pull deltas"); continue; }
			uint32_t center_x = read_u32_le(req_buf + 0);
			uint32_t center_y = read_u32_le(req_buf + 4);
			uint32_t rings = read_u32_le(req_buf + 8);
			uint32_t share_milli = read_u32_le(req_buf + 12);
			uint32_t rng = read_u32_le(req_buf + 16);
			uint32_t count = read_u32_le(req_buf + 20);
			if (rings > 32u) rings = 32u;
			if (rng == 0u) rng = 0x9e3779b9u;
			if (count > 8192u || 24u + (uint64_t)count * 12ULL > len) {
				write_reply_str(OW_STATUS_ERR, "ERR:horde pull deltas bounds");
				continue;
			}
			/* Caller supplies entries in ring-ascending order (1..rings), nearest first so nobody moves twice. */
			uint64_t total_moved = 0ULL;
			for (uint32_t i = 0; i < count; i++) {
				uint32_t cx = read_u32_le(req_buf + 24u + i * 12u);
				uint32_t cy = read_u32_le(req_buf + 24u + i * 12u + 4u);
				uint32_t base_cnt = read_u32_le(req_buf + 24u + i * 12u + 8u);
				if (cx >= g_state.squares_x || cy >= g_state.squares_y) continue;
				int32_t dx = (center_x > cx) ? 1 : ((center_x < cx) ? -1 : 0);
				int32_t dy = (center_y > cy) ? 1 : ((center_y < cy) ? -1 : 0);
				if (dx == 0 && dy == 0) continue;
				int64_t nx64 = (int64_t)cx + (int64_t)dx;
				int64_t ny64 = (int64_t)cy + (int64_t)dy;
				if (nx64 < 0 || ny64 < 0 || (uint64_t)nx64 >= g_state.squares_x || (uint64_t)ny64 >= g_state.squares_y) continue;
				uint64_t sidx = (uint64_t)cy * g_state.squares_x + cx;
				int64_t cur = (int64_t)base_cnt + (int64_t)g_state.dead_moved[sidx];
				if (cur <= 0) continue;
				uint64_t scaled = (uint64_t)cur * (uint64_t)share_milli;
				uint64_t many = scaled / 1000ULL;
				uint32_t rem = (uint32_t)(scaled % 1000ULL);
				if (rem > 0u) {
					rng ^= rng << 13;
					rng ^= rng >> 17;
					rng ^= rng << 5;
					if ((rng % 1000u) < rem) many++;
				}
				if (many > (uint64_t)cur) many = (uint64_t)cur;
				if (many > 0ULL) {
					uint64_t didx = (uint64_t)ny64 * g_state.squares_x + (uint64_t)nx64;
					int64_t s_new = (int64_t)g_state.dead_moved[sidx] - (int64_t)many;
					int64_t d_new = (int64_t)g_state.dead_moved[didx] + (int64_t)many;
					if (s_new < -2147483648LL) s_new = -2147483648LL;
					if (d_new > 2147483647LL) d_new = 2147483647LL;
					g_state.dead_moved[sidx] = (int32_t)s_new;
					g_state.dead_moved[didx] = (int32_t)d_new;
					total_moved += many;
				}
			}
			uint8_t out[4];
			write_u32_le(out, (uint32_t)(total_moved > 0xffffffffULL ? 0xffffffffu : total_moved));
			write_reply(OW_STATUS_OK, out, 4u);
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
		} else if (op == OW_OP_SPK_SQUARE_META) {
			if (len < 8u || !g_state.opened) { write_reply_str(OW_STATUS_ERR, "ERR:not open"); continue; }
			uint32_t cx = read_u32_le(req_buf), cy = read_u32_le(req_buf + 4);
			char *mjson = NULL;
			uint32_t mlen = 0;
			int rc = spk_read_square_meta_json(&g_state, cx, cy, &mjson, &mlen);
			if (rc == 1) {
				write_reply(OW_STATUS_OK, mjson, mlen);
				free(mjson);
			} else if (rc == 0) {
				write_reply(OW_STATUS_NOT_FOUND, NULL, 0);
			} else {
				write_reply_str(OW_STATUS_ERR, "ERR:spk meta failed");
			}
		} else if (op == OW_OP_SPK_SQUARE_META_BIN) {
			if (len < 8u || !g_state.opened) { write_reply_str(OW_STATUS_ERR, "ERR:not open"); continue; }
			uint32_t cx = read_u32_le(req_buf), cy = read_u32_le(req_buf + 4);
			uint8_t *mbin = NULL;
			uint32_t mlen = 0;
			int rc = spk_read_square_meta_bin(&g_state, cx, cy, &mbin, &mlen);
			if (rc == 1) {
				write_reply(OW_STATUS_OK, mbin, mlen);
				free(mbin);
			} else if (rc == 0) {
				write_reply(OW_STATUS_NOT_FOUND, NULL, 0);
			} else {
				write_reply_str(OW_STATUS_ERR, "ERR:spk meta bin failed");
			}
		} else if (op == OW_OP_SIM_HASH_BATCH) {
			if (len < 12u) { write_reply_str(OW_STATUS_ERR, "ERR:bad hash batch"); continue; }
			uint32_t seed_v = read_u32_le(req_buf + 0);
			uint32_t salt_v = read_u32_le(req_buf + 4);
			uint32_t count = read_u32_le(req_buf + 8);
			if (count > 16384u || 12ULL + (uint64_t)count * 8ULL != (uint64_t)len) {
				write_reply_str(OW_STATUS_ERR, "ERR:hash batch bounds");
				continue;
			}
			if (count == 0u) {
				write_reply(OW_STATUS_OK, NULL, 0u);
				continue;
			}
			uint32_t *pairs = (uint32_t *)malloc((size_t)count * 2u * sizeof(uint32_t));
			uint32_t *out_h = (uint32_t *)malloc((size_t)count * sizeof(uint32_t));
			if (!pairs || !out_h) {
				free(pairs); free(out_h);
				write_reply_str(OW_STATUS_ERR, "ERR:oom");
				continue;
			}
			for (uint32_t i = 0; i < count; i++) {
				pairs[i * 2u]      = read_u32_le(req_buf + 12u + i * 8u);
				pairs[i * 2u + 1u] = read_u32_le(req_buf + 12u + i * 8u + 4u);
			}
			OwHashBatchReq hbreq = { (uint64_t)(uintptr_t)pairs, (uint64_t)(uintptr_t)out_h, (uint64_t)count, seed_v, salt_v };
			(void)ow_ground_hash_batch(&hbreq);
			uint8_t *out_bytes = (uint8_t *)malloc((size_t)count * 4u);
			if (!out_bytes) {
				free(pairs); free(out_h);
				write_reply_str(OW_STATUS_ERR, "ERR:oom");
				continue;
			}
			for (uint32_t i = 0; i < count; i++) {
				write_u32_le(out_bytes + i * 4u, out_h[i]);
			}
			write_reply(OW_STATUS_OK, out_bytes, count * 4u);
			free(out_bytes); free(pairs); free(out_h);
		} else if (op == OW_OP_STATS) {
			uint64_t dsum = g_state.opened ? ow_dead_sum(g_state.dead_counts, g_state.total_squares) : 0ULL;
			int64_t dmoved = g_state.opened ? ow_dead_delta_sum(g_state.dead_moved, g_state.total_squares) : 0LL;
			uint64_t dead_bytes = (g_state.wal_write_off > g_state.live_wal_bytes) ? (g_state.wal_write_off - g_state.live_wal_bytes) : 0ULL;
			char resp[768];
			snprintf(resp, sizeof(resp),
				"{\"opened\":%d,\"width\":%u,\"height\":%u,\"live_squares\":%llu,\"puts\":%llu,\"gets\":%llu,\"wal_bytes\":%llu,\"live_wal_bytes\":%llu,\"dead_bytes\":%llu,\"tombstones\":%llu,\"compactions\":%llu,\"torn_tail_bytes\":%llu,\"lz4_raw_bytes\":%llu,\"lz4_stored_bytes\":%llu,\"spk_loaded\":%d,\"spk_entries\":%u,\"spk_cache_hits\":%llu,\"spk_cache_misses\":%llu,\"dead_total\":%llu,\"dead_moved_sum\":%lld}",
				g_state.opened, g_state.width, g_state.height,
				(unsigned long long)g_state.live_squares,
				(unsigned long long)g_state.puts_count,
				(unsigned long long)g_state.gets_count,
				(unsigned long long)g_state.wal_write_off,
				(unsigned long long)g_state.live_wal_bytes,
				(unsigned long long)dead_bytes,
				(unsigned long long)g_state.index.tombstones,
				(unsigned long long)g_state.compactions,
				(unsigned long long)g_state.torn_tail_bytes,
				(unsigned long long)g_state.lz4_raw_bytes,
				(unsigned long long)g_state.lz4_stored_bytes,
				g_state.spk_loaded,
				g_state.spk_loaded ? g_state.spk_arch.hdr.dir_count : 0u,
				(unsigned long long)g_state.spk_cache_hits,
				(unsigned long long)g_state.spk_cache_misses,
				(unsigned long long)dsum,
				(long long)dmoved);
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
