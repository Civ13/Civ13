/* tools/outbreak_world/src/outbreak_shim.c
 * 32-bit thin BYOND 516 (byondapi.h) shim for Civ13 Outbreak world sidecar.
 *
 * Holds zero world records or tile packs in 32-bit BYOND address space.
 * Spawns the 64-bit Sapphire-backed outbreak_world sidecar and forwards framed
 * binary requests over stdin/stdout pipes (supporting up to 4 MiB zero-copy
 * square payloads without pipe deadlock), plus exposes live read-only 32-bit
 * virtual address space pressure telemetry via byond:va_pressure().
 */
#if defined(_WIN32) && !defined(WIN32)
#define WIN32
#endif

#ifndef _WIN32
#define _GNU_SOURCE
#define _POSIX_C_SOURCE 200809L
#endif
#include "outbreak_world.h"

#include <math.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <psapi.h>
#ifdef __cplusplus
#define OW_EXPORT extern "C" __declspec(dllexport)
#else
#define OW_EXPORT __declspec(dllexport)
#endif
#else
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>
#ifdef __cplusplus
#define OW_EXPORT extern "C" __attribute__((visibility("default")))
#else
#define OW_EXPORT __attribute__((visibility("default")))
#endif
#endif

#ifndef OW_SHIM_OFFLINE_TEST
#ifdef __cplusplus
#include "byondapi.h"
#else
/* Pure C11 declarations matching BYOND 516.1694 byondapi.h (for gcc -m32 without g++-multilib) */
typedef unsigned char  u1c;
typedef unsigned short u2c;
typedef unsigned long  u4c;
typedef u1c ByondValueType;
typedef union { u4c ref; float num; } ByondValueData;
typedef struct { ByondValueType type; u1c junk1, junk2, junk3; ByondValueData data; } CByondValue;
extern void  Byond_GetVersion(u4c *version, u4c *build);
extern bool  Byond_ToString(const CByondValue *src, char *buf, u4c *buflen);
extern u4c   Byond_GetStrId(const char *str);
extern bool  Byond_ReadVarByStrId(const CByondValue *loc, u4c varname, CByondValue *result);
extern bool  Byond_CreateList(CByondValue *result);
extern bool  Byond_CreateListLen(CByondValue *result, u4c len);
extern bool  Byond_ReadList(const CByondValue *loc, CByondValue *list, u4c *len);
extern bool  Byond_ReadListAssoc(const CByondValue *loc, CByondValue *list, u4c *len);
extern bool  Byond_WriteList(const CByondValue *loc, const CByondValue *list, u4c len);
extern void  ByondValue_Clear(CByondValue *v);
extern ByondValueType ByondValue_Type(const CByondValue *v);
extern bool  ByondValue_IsNull(const CByondValue *v);
extern bool  ByondValue_IsNum(const CByondValue *v);
extern bool  ByondValue_IsStr(const CByondValue *v);
extern bool  ByondValue_IsList(const CByondValue *v);
extern float ByondValue_GetNum(const CByondValue *v);
extern void  ByondValue_SetNum(CByondValue *v, float f);
extern void  ByondValue_SetStr(CByondValue *v, const char *str);
extern void  ByondValue_DecRef(const CByondValue *src);
#endif
#endif

typedef struct {
	int      alive;
	int      used_sapphire_proc;
	char     identity[128];
#ifdef _WIN32
	HANDLE   to_child;
	HANDLE   from_child;
	HANDLE   process;
	DWORD    pid;
#else
	int      to_child;
	int      from_child;
	pid_t    pid;
#endif
} SidecarConn;

static SidecarConn g_conn;
static int g_in_rpc = 0;
static int g_atexit_registered = 0;
/* Inline small-reply buffer eliminates per-RPC 32-bit WOW64 malloc/free churn on 99.9% of calls. */
static uint8_t g_reply_inline[4096];

static void sidecar_reply_free(uint8_t *p) {
	if (p && p != g_reply_inline) {
		free(p);
	}
}

static uint32_t rd_u32(const uint8_t *p) {
	return (uint32_t)p[0] | ((uint32_t)p[1] << 8) | ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24);
}
static int32_t rd_i32(const uint8_t *p) {
	return (int32_t)rd_u32(p);
}
static void wr_u32(uint8_t *p, uint32_t v) {
	p[0] = (uint8_t)(v & 0xffu);
	p[1] = (uint8_t)((v >> 8) & 0xffu);
	p[2] = (uint8_t)((v >> 16) & 0xffu);
	p[3] = (uint8_t)((v >> 24) & 0xffu);
}
static void wr_u16(uint8_t *p, uint16_t v) {
	p[0] = (uint8_t)(v & 0xffu);
	p[1] = (uint8_t)((v >> 8) & 0xffu);
}

/* ---------- Live 32-bit Virtual Address Space Pressure Telemetry ---------- */

typedef struct {
	double   used_mb;
	double   committed_mb;
	double   reserved_mb;
	double   free_mb;
	double   largest_free_below_2g_mb;
	double   largest_free_above_2g_mb;
	uint32_t free_fragments;
	uint64_t private_kb;
} VaPressure;

static void measure_va_pressure(VaPressure *out) {
	memset(out, 0, sizeof(*out));
#ifdef _WIN32
	uint64_t committed = 0, reserved = 0, free_total = 0;
	uint64_t max_below = 0, max_above = 0;
	uint32_t frags = 0;
	const uint64_t split_2g = 0x80000000ULL;
	const uint64_t limit_4g = 0xFFFF0000ULL;
	uint64_t addr = 0;
	MEMORY_BASIC_INFORMATION mbi;
	while (addr < limit_4g && VirtualQuery((LPCVOID)(uintptr_t)addr, &mbi, sizeof(mbi)) == sizeof(mbi)) {
		uint64_t sz = (uint64_t)mbi.RegionSize;
		if (sz == 0) break;
		if (mbi.State == MEM_COMMIT) {
			committed += sz;
		} else if (mbi.State == MEM_RESERVE) {
			reserved += sz;
		} else if (mbi.State == MEM_FREE) {
			free_total += sz;
			frags++;
			if (addr < split_2g) {
				uint64_t end = addr + sz;
				uint64_t below = (end <= split_2g) ? sz : (split_2g - addr);
				if (below > max_below) max_below = below;
				if (end > split_2g) {
					uint64_t above = end - split_2g;
					if (above > max_above) max_above = above;
				}
			} else {
				if (sz > max_above) max_above = sz;
			}
		}
		if (addr + sz <= addr) break;
		addr += sz;
	}
	PROCESS_MEMORY_COUNTERS_EX pmc;
	memset(&pmc, 0, sizeof(pmc));
	pmc.cb = sizeof(pmc);
	if (GetProcessMemoryInfo(GetCurrentProcess(), (PROCESS_MEMORY_COUNTERS *)&pmc, sizeof(pmc))) {
		out->private_kb = (uint64_t)pmc.PrivateUsage / 1024ULL;
	}
	out->committed_mb = (double)committed / (1024.0 * 1024.0);
	out->reserved_mb = (double)reserved / (1024.0 * 1024.0);
	out->used_mb = (double)(committed + reserved) / (1024.0 * 1024.0);
	out->free_mb = (double)free_total / (1024.0 * 1024.0);
	out->largest_free_below_2g_mb = (double)max_below / (1024.0 * 1024.0);
	out->largest_free_above_2g_mb = (double)max_above / (1024.0 * 1024.0);
	out->free_fragments = frags;
#else
	uint64_t used = 0, max_below = 0, max_above = 0, free_total = 0;
	uint32_t frags = 0;
	const uint64_t split_2g = 0x80000000ULL;
	const uint64_t limit_4g = 0xFFFF0000ULL;
	uint64_t prev_end = 0x10000ULL; /* Skip unmappable null guard page range */
	FILE *fp = fopen("/proc/self/maps", "r");
	if (fp) {
		char line[512];
		while (fgets(line, sizeof(line), fp)) {
			unsigned long start = 0, end = 0;
			if (sscanf(line, "%lx-%lx", &start, &end) == 2 && end > start) {
				uint64_t s64 = (uint64_t)start;
				uint64_t e64 = (uint64_t)end;
				if (s64 > prev_end) {
					uint64_t gap = s64 - prev_end;
					free_total += gap;
					frags++;
					if (prev_end < split_2g) {
						uint64_t below = (s64 <= split_2g) ? gap : (split_2g - prev_end);
						if (below > max_below) max_below = below;
						if (s64 > split_2g && (s64 - split_2g) > max_above) max_above = s64 - split_2g;
					} else if (gap > max_above) {
						max_above = gap;
					}
				}
				used += (e64 - s64);
				if (e64 > prev_end) prev_end = e64;
			}
		}
		fclose(fp);
		if (prev_end < limit_4g) {
			uint64_t gap = limit_4g - prev_end;
			free_total += gap;
			frags++;
			if (prev_end < split_2g) {
				uint64_t below = split_2g - prev_end;
				if (below > max_below) max_below = below;
				if (limit_4g - split_2g > max_above) max_above = limit_4g - split_2g;
			} else if (gap > max_above) {
				max_above = gap;
			}
		}
	}
	uint64_t rss_kb = 0, vmdata_kb = 0;
	FILE *sf = fopen("/proc/self/status", "r");
	if (sf) {
		char line[256];
		while (fgets(line, sizeof(line), sf)) {
			unsigned long kb = 0;
			if (sscanf(line, "VmRSS: %lu kB", &kb) == 1) rss_kb = kb;
			else if (sscanf(line, "VmData: %lu kB", &kb) == 1) vmdata_kb = kb;
		}
		fclose(sf);
	}
	out->used_mb = (double)used / (1024.0 * 1024.0);
	out->committed_mb = (double)(vmdata_kb ? vmdata_kb : rss_kb) / 1024.0;
	out->reserved_mb = out->used_mb > out->committed_mb ? (out->used_mb - out->committed_mb) : 0.0;
	out->free_mb = (double)free_total / (1024.0 * 1024.0);
	out->largest_free_below_2g_mb = (double)max_below / (1024.0 * 1024.0);
	out->largest_free_above_2g_mb = (double)max_above / (1024.0 * 1024.0);
	out->free_fragments = frags;
	out->private_kb = vmdata_kb ? vmdata_kb : rss_kb;
#endif
}

/* ---------- Pipe & Sidecar Process Management ---------- */

static void sidecar_teardown_handles(void) {
#ifdef _WIN32
	if (g_conn.to_child) { CloseHandle(g_conn.to_child); g_conn.to_child = NULL; }
	if (g_conn.from_child) { CloseHandle(g_conn.from_child); g_conn.from_child = NULL; }
	if (g_conn.process) {
		if (WaitForSingleObject(g_conn.process, 2000) != WAIT_OBJECT_0) {
			TerminateProcess(g_conn.process, 1);
		}
		CloseHandle(g_conn.process);
		g_conn.process = NULL;
	}
#else
	if (g_conn.to_child > 0) { close(g_conn.to_child); g_conn.to_child = -1; }
	if (g_conn.from_child > 0) { close(g_conn.from_child); g_conn.from_child = -1; }
	if (g_conn.pid > 0) {
		int status = 0;
		int waited = 0;
		for (int i = 0; i < 100; i++) {
			if (waitpid(g_conn.pid, &status, WNOHANG) == g_conn.pid) { waited = 1; break; }
			struct timespec ts = { 0, 10000000L };
			nanosleep(&ts, NULL);
		}
		if (!waited) {
			kill(g_conn.pid, SIGKILL);
			waitpid(g_conn.pid, &status, 0);
		}
		g_conn.pid = 0;
	}
#endif
	memset(&g_conn, 0, sizeof(g_conn));
}

static int pipe_write_all(SidecarConn *c, const void *buf, size_t n) {
	const uint8_t *p = (const uint8_t *)buf;
	while (n > 0) {
#ifdef _WIN32
		DWORD w = 0;
		DWORD chunk = n > (1024u * 1024u) ? (1024u * 1024u) : (DWORD)n;
		if (!WriteFile(c->to_child, p, chunk, &w, NULL) || w == 0) return 0;
#else
		ssize_t w = write(c->to_child, p, n);
		if (w < 0 && errno == EINTR) continue;
		if (w <= 0) return 0;
#endif
		p += w;
		n -= (size_t)w;
	}
	return 1;
}

static int pipe_read_all(SidecarConn *c, void *buf, size_t n) {
	uint8_t *p = (uint8_t *)buf;
	while (n > 0) {
#ifdef _WIN32
		DWORD r = 0;
		DWORD chunk = n > (1024u * 1024u) ? (1024u * 1024u) : (DWORD)n;
		if (!ReadFile(c->from_child, p, chunk, &r, NULL) || r == 0) return 0;
#else
		ssize_t r = read(c->from_child, p, n);
		if (r < 0 && errno == EINTR) continue;
		if (r <= 0) return 0;
#endif
		p += r;
		n -= (size_t)r;
	}
	return 1;
}

/* Two-part scatter RPC: writes [op][len][pfx][body] with zero large-payload copy in 32-bit VA.
 * On transport failure, immediately tears down the broken pipe so future calls fail closed cleanly. */
static int sidecar_rpc2(
	uint8_t op,
	const void *pfx, uint32_t pfx_len,
	const void *req_body, uint32_t req_body_len,
	uint8_t *out_status, uint8_t **out_body, uint32_t *out_len
) {
	*out_status = OW_STATUS_ERR;
	*out_body = NULL;
	*out_len = 0;
	if (!g_conn.alive || g_in_rpc) return 0;

	uint64_t total_len64 = (uint64_t)pfx_len + (uint64_t)req_body_len;
	if (total_len64 > OW_MAX_FRAME_BYTES) return 0;
	uint32_t total_len = (uint32_t)total_len64;

	g_in_rpc = 1;
	uint8_t hdr[5];
	hdr[0] = op;
	wr_u32(hdr + 1, total_len);
	if (!pipe_write_all(&g_conn, hdr, 5)
		|| (pfx_len > 0 && !pipe_write_all(&g_conn, pfx, pfx_len))
		|| (req_body_len > 0 && !pipe_write_all(&g_conn, req_body, req_body_len))) {
		sidecar_teardown_handles();
		g_in_rpc = 0;
		return 0;
	}

	uint8_t rhdr[5];
	if (!pipe_read_all(&g_conn, rhdr, 5)) {
		sidecar_teardown_handles();
		g_in_rpc = 0;
		return 0;
	}
	uint8_t st = rhdr[0];
	uint32_t rlen = rd_u32(rhdr + 1);
	if (rlen > OW_MAX_FRAME_BYTES) {
		sidecar_teardown_handles();
		g_in_rpc = 0;
		return 0;
	}
	uint8_t *body = NULL;
	if ((size_t)rlen + 1u <= sizeof(g_reply_inline)) {
		body = g_reply_inline;
	} else {
		body = (uint8_t *)malloc((size_t)rlen + 1u);
		if (!body) {
			sidecar_teardown_handles();
			g_in_rpc = 0;
			return 0;
		}
	}
	if (rlen > 0 && !pipe_read_all(&g_conn, body, rlen)) {
		sidecar_reply_free(body);
		sidecar_teardown_handles();
		g_in_rpc = 0;
		return 0;
	}
	body[rlen] = '\0';
	*out_status = st;
	*out_body = body;
	*out_len = rlen;
	g_in_rpc = 0;
	return 1;
}

static int sidecar_rpc(uint8_t op, const void *req, uint32_t req_len, uint8_t *out_status, uint8_t **out_body, uint32_t *out_len) {
	return sidecar_rpc2(op, req, req_len, NULL, 0u, out_status, out_body, out_len);
}

static void sidecar_stop(void) {
	if (g_conn.alive && !g_in_rpc) {
		uint8_t st = 0;
		uint8_t *body = NULL;
		uint32_t blen = 0;
		sidecar_rpc(OW_OP_QUIT, NULL, 0, &st, &body, &blen);
		sidecar_reply_free(body);
	}
	sidecar_teardown_handles();
}

static int sidecar_start(const char *helper_path, char *err, size_t err_cap) {
	sidecar_stop();
	if (!helper_path || !helper_path[0]) {
		snprintf(err, err_cap, "ERR:missing helper path");
		return 0;
	}
	if (!g_atexit_registered) {
		atexit(sidecar_stop);
		g_atexit_registered = 1;
	}

	/* Exercise Sapphire std/i386/proc.asm detached_query first */
	OwDetachedProc policy;
	memset(&policy, 0, sizeof(policy));
	int32_t qrc = sapphire_detached_query(&policy);

#ifdef _WIN32
	SECURITY_ATTRIBUTES sa;
	memset(&sa, 0, sizeof(sa));
	sa.nLength = sizeof(sa);
	sa.bInheritHandle = TRUE;
	HANDLE in_r = NULL, in_w = NULL, out_r = NULL, out_w = NULL;
	const DWORD pipe_sz = 262144u; /* 256 KiB OS pipe buffer for large 4 MiB JSON transfers */
	if (!CreatePipe(&in_r, &in_w, &sa, pipe_sz) || !CreatePipe(&out_r, &out_w, &sa, pipe_sz)) {
		if (in_r) CloseHandle(in_r); if (in_w) CloseHandle(in_w);
		if (out_r) CloseHandle(out_r); if (out_w) CloseHandle(out_w);
		snprintf(err, err_cap, "ERR:CreatePipe failed");
		return 0;
	}
	SetHandleInformation(in_w, HANDLE_FLAG_INHERIT, 0);
	SetHandleInformation(out_r, HANDLE_FLAG_INHERIT, 0);

	char cmdline[1200];
	snprintf(cmdline, sizeof(cmdline), "\"%s\"", helper_path);

	int spawned = 0;
	if (qrc == 0 && policy.status != 2u /* DETACHED_IN_RESTRICTIVE_JOB */) {
		OwDetachedSpawn opts;
		OwDetachedProc proc;
		memset(&opts, 0, sizeof(opts));
		memset(&proc, 0, sizeof(proc));
		opts.path = helper_path;
		opts.argv = cmdline;
		opts.stdin_h = (uint32_t)(uintptr_t)in_r;
		opts.stdout_h = (uint32_t)(uintptr_t)out_w;
		opts.stderr_h = (uint32_t)(uintptr_t)GetStdHandle(STD_ERROR_HANDLE);
		opts.flags = OW_DETACHED_STDIO_INHERIT;
		if (sapphire_spawn_detached(&opts, &proc) == 0 && proc.handle != 0) {
			g_conn.process = (HANDLE)(uintptr_t)proc.handle;
			g_conn.pid = (DWORD)proc.pid;
			g_conn.used_sapphire_proc = 1;
			spawned = 1;
		}
	}
	if (!spawned) {
		STARTUPINFOA si;
		PROCESS_INFORMATION pi;
		memset(&si, 0, sizeof(si));
		memset(&pi, 0, sizeof(pi));
		si.cb = sizeof(si);
		si.dwFlags = STARTF_USESTDHANDLES;
		si.hStdInput = in_r;
		si.hStdOutput = out_w;
		si.hStdError = GetStdHandle(STD_ERROR_HANDLE);
		if (!CreateProcessA(helper_path, cmdline, NULL, NULL, TRUE, CREATE_NO_WINDOW, NULL, NULL, &si, &pi)) {
			DWORD gle = GetLastError();
			CloseHandle(in_r); CloseHandle(in_w);
			CloseHandle(out_r); CloseHandle(out_w);
			snprintf(err, err_cap, "ERR:spawn failed gle=%lu path=%s", (unsigned long)gle, helper_path);
			return 0;
		}
		CloseHandle(pi.hThread);
		g_conn.process = pi.hProcess;
		g_conn.pid = pi.dwProcessId;
		g_conn.used_sapphire_proc = 0;
	}
	CloseHandle(in_r);
	CloseHandle(out_w);
	g_conn.to_child = in_w;
	g_conn.from_child = out_r;
	g_conn.alive = 1;
#else
	/* Ensure SIGPIPE never terminates DreamDaemon if the sidecar exits unexpectedly */
	struct sigaction sa_cur;
	if (sigaction(SIGPIPE, NULL, &sa_cur) == 0 && sa_cur.sa_handler == SIG_DFL) {
		signal(SIGPIPE, SIG_IGN);
	}
	int in_p[2] = { -1, -1 };
	int out_p[2] = { -1, -1 };
	if (pipe(in_p) != 0 || pipe(out_p) != 0) {
		if (in_p[0] >= 0) close(in_p[0]);
		if (in_p[1] >= 0) close(in_p[1]);
		if (out_p[0] >= 0) close(out_p[0]);
		if (out_p[1] >= 0) close(out_p[1]);
		snprintf(err, err_cap, "ERR:pipe failed");
		return 0;
	}
	/* Parent pipe ends must be FD_CLOEXEC so DM shell() children never inherit them */
	(void)fcntl(in_p[1], F_SETFD, FD_CLOEXEC);
	(void)fcntl(out_p[0], F_SETFD, FD_CLOEXEC);
#ifdef F_SETPIPE_SZ
	(void)fcntl(in_p[1], F_SETPIPE_SZ, 262144);
	(void)fcntl(out_p[0], F_SETPIPE_SZ, 262144);
#endif
	pid_t pid = fork();
	if (pid < 0) {
		close(in_p[0]); close(in_p[1]); close(out_p[0]); close(out_p[1]);
		snprintf(err, err_cap, "ERR:fork failed");
		return 0;
	}
	if (pid == 0) {
		dup2(in_p[0], STDIN_FILENO);
		dup2(out_p[1], STDOUT_FILENO);
		close(in_p[0]); close(in_p[1]); close(out_p[0]); close(out_p[1]);
		char *argv_exec[2] = { (char *)helper_path, NULL };
		execv(helper_path, argv_exec);
		_exit(127);
	}
	close(in_p[0]);
	close(out_p[1]);
	g_conn.to_child = in_p[1];
	g_conn.from_child = out_p[0];
	g_conn.pid = pid;
	g_conn.used_sapphire_proc = (qrc == 0) ? 1 : 0;
	g_conn.alive = 1;
#endif

	/* Handshake with OP_PING */
	uint8_t st = 0;
	uint8_t *body = NULL;
	uint32_t blen = 0;
	if (!sidecar_rpc(OW_OP_PING, NULL, 0, &st, &body, &blen) || st != OW_STATUS_OK) {
		sidecar_reply_free(body);
		sidecar_stop();
		snprintf(err, err_cap, "ERR:sidecar ping failed");
		return 0;
	}
	snprintf(g_conn.identity, sizeof(g_conn.identity), "%.*s", (int)(blen < 120 ? blen : 120), (const char *)body);
	sidecar_reply_free(body);
	return 1;
}

static int sidecar_open_world(const char *folder, uint32_t w, uint32_t h, uint32_t seed, const char *spk_path, const char *helper_path, char *resp, size_t resp_cap) {
	size_t flen = folder ? strlen(folder) : 0;
	size_t slen = spk_path ? strlen(spk_path) : 0;
	if (flen > 1000 || slen > 1000) {
		snprintf(resp, resp_cap, "ERR:path too long");
		return 0;
	}
	if (!sidecar_start(helper_path, resp, resp_cap)) return 0;
	uint32_t plen = (uint32_t)(16u + flen + slen);
	uint8_t *payload = (uint8_t *)malloc(plen);
	if (!payload) { snprintf(resp, resp_cap, "ERR:oom"); return 0; }
	wr_u32(payload + 0, w);
	wr_u32(payload + 4, h);
	wr_u32(payload + 8, seed);
	wr_u16(payload + 12, (uint16_t)flen);
	wr_u16(payload + 14, (uint16_t)slen);
	if (flen) memcpy(payload + 16, folder, flen);
	if (slen) memcpy(payload + 16 + flen, spk_path, slen);
	uint8_t st = 0;
	uint8_t *body = NULL;
	uint32_t blen = 0;
	int ok = sidecar_rpc(OW_OP_OPEN, payload, plen, &st, &body, &blen);
	free(payload);
	if (!ok || st != OW_STATUS_OK) {
		snprintf(resp, resp_cap, "%s", body ? (const char *)body : "ERR:open rpc failed");
		sidecar_reply_free(body);
		sidecar_stop();
		return 0;
	}
	snprintf(resp, resp_cap, "%.*s", (int)(blen < resp_cap - 1 ? blen : resp_cap - 1), (const char *)body);
	sidecar_reply_free(body);
	return 1;
}

#ifndef OW_SHIM_OFFLINE_TEST

/* ---------- BYOND 516 byondapi.h Argument / Return Helpers ---------- */

static CByondValue ret_str_val(const char *s) {
	CByondValue v;
	ByondValue_Clear(&v);
	ByondValue_SetStr(&v, s ? s : "");
	return v;
}

static CByondValue ret_null_val(void) {
	CByondValue v;
	ByondValue_Clear(&v);
	return v;
}

static CByondValue ret_num_val(float f) {
	CByondValue v;
	ByondValue_Clear(&v);
	ByondValue_SetNum(&v, f);
	return v;
}

static char *arg_to_cstr(u4c n, CByondValue v[], u4c idx, size_t *out_len) {
	if (out_len) *out_len = 0;
	if (idx >= n || ByondValue_IsNull(&v[idx])) return NULL;
	u4c need = 0;
	bool qok = Byond_ToString(&v[idx], NULL, &need);
	if (!qok && need == 0) return NULL;
	if (need == 0) need = 1;
	char *buf = (char *)malloc((size_t)need + 1u);
	if (!buf) return NULL;
	u4c cap = need + 1u;
	if (!Byond_ToString(&v[idx], buf, &cap)) {
		free(buf);
		return NULL;
	}
	size_t len = (cap > 0 && buf[cap - 1u] == '\0') ? (size_t)(cap - 1u) : (size_t)cap;
	buf[len] = '\0';
	if (out_len) *out_len = len;
	return buf;
}

static uint32_t arg_to_u32(u4c n, CByondValue v[], u4c idx) {
	if (idx >= n || !ByondValue_IsNum(&v[idx])) return 0u;
	double f = (double)ByondValue_GetNum(&v[idx]);
	if (!(f >= 0.0)) return 0u; /* catches NaN and negatives */
	if (f >= 4294967295.0) return 0xffffffffu;
	return (uint32_t)f;
}

static int32_t arg_to_i32(u4c n, CByondValue v[], u4c idx) {
	if (idx >= n || !ByondValue_IsNum(&v[idx])) return 0;
	double f = (double)ByondValue_GetNum(&v[idx]);
	if (!(f == f)) return 0; /* catches NaN */
	if (f >= 2147483647.0) return 2147483647;
	if (f <= -2147483648.0) return (-2147483647 - 1);
	return (int32_t)f;
}

/* ---------- Public byond:* Exports ---------- */

OW_EXPORT CByondValue world_info(u4c n, CByondValue v[]) {
	(void)n; (void)v;
	u4c major = 0, build = 0;
	Byond_GetVersion(&major, &build);
	OwDetachedProc dp;
	memset(&dp, 0, sizeof(dp));
	int32_t qrc = sapphire_detached_query(&dp);
	char buf[640];
	snprintf(buf, sizeof(buf),
		"{\"abi\":\"%s\",\"protocol_rev\":%u,\"features\":[\"compact\",\"sim_v2\",\"pzmc\",\"batch_sim\",\"byond_bridge\"],\"max_payload_bytes\":%u,\"byond_major\":%lu,\"byond_build\":%lu,\"arch\":\"%s\",\"sapphire_proc_ok\":%d,\"job_status\":%u,\"sidecar_alive\":%d,\"sidecar_identity\":\"%s\"}",
		OW_ABI_TAG, (unsigned)OW_PROTOCOL_REV, (unsigned)OW_MAX_SQUARE_BYTES,
		(unsigned long)major, (unsigned long)build,
#ifdef _WIN32
		"win32_x86",
#else
		"sysv_x86",
#endif
		qrc == 0 ? 1 : 0, (unsigned)dp.status, g_conn.alive, g_conn.identity);
	return ret_str_val(buf);
}

OW_EXPORT CByondValue va_pressure(u4c n, CByondValue v[]) {
	(void)n; (void)v;
	VaPressure vp;
	measure_va_pressure(&vp);
	char buf[384];
	snprintf(buf, sizeof(buf),
		"{\"used_mb\":%.1f,\"committed_mb\":%.1f,\"reserved_mb\":%.1f,\"free_mb\":%.1f,\"largest_free_below_2g_mb\":%.1f,\"largest_free_above_2g_mb\":%.1f,\"free_fragments\":%u,\"private_kb\":%llu}",
		vp.used_mb, vp.committed_mb, vp.reserved_mb, vp.free_mb,
		vp.largest_free_below_2g_mb, vp.largest_free_above_2g_mb,
		(unsigned)vp.free_fragments, (unsigned long long)vp.private_kb);
	return ret_str_val(buf);
}

OW_EXPORT CByondValue open_world(u4c n, CByondValue v[]) {
	char *folder = arg_to_cstr(n, v, 0, NULL);
	uint32_t w = arg_to_u32(n, v, 1);
	uint32_t h = arg_to_u32(n, v, 2);
	uint32_t seed = arg_to_u32(n, v, 3);
	char *spk = arg_to_cstr(n, v, 4, NULL);
	char *helper = arg_to_cstr(n, v, 5, NULL);
	char resp[512];
	sidecar_open_world(folder, w, h, seed, spk, helper, resp, sizeof(resp));
	free(folder); free(spk); free(helper);
	return ret_str_val(resp);
}

OW_EXPORT CByondValue put_square(u4c n, CByondValue v[]) {
	if (!g_conn.alive || n < 3) return ret_str_val("ERR:not open");
	uint32_t cx = arg_to_u32(n, v, 0);
	uint32_t cy = arg_to_u32(n, v, 1);
	size_t dlen = 0;
	char *data = arg_to_cstr(n, v, 2, &dlen);
	if (!data) return ret_str_val("ERR:bad data");
	if (dlen > OW_MAX_SQUARE_BYTES) {
		free(data);
		return ret_str_val("ERR:payload too large");
	}
	/* Zero-copy scatter write: avoids second 4 MiB allocation inside 32-bit BYOND VA */
	uint8_t pfx[8];
	wr_u32(pfx + 0, cx);
	wr_u32(pfx + 4, cy);
	uint8_t st = 0;
	uint8_t *body = NULL;
	uint32_t blen = 0;
	int ok = sidecar_rpc2(OW_OP_PUT_SQUARE, pfx, 8u, data, (uint32_t)dlen, &st, &body, &blen);
	free(data);
	CByondValue res = ret_str_val((ok && body) ? (const char *)body : "ERR:rpc");
	sidecar_reply_free(body);
	return res;
}

OW_EXPORT CByondValue get_square(u4c n, CByondValue v[]) {
	if (!g_conn.alive || n < 2) return ret_null_val();
	uint8_t req[8];
	wr_u32(req + 0, arg_to_u32(n, v, 0));
	wr_u32(req + 4, arg_to_u32(n, v, 1));
	uint8_t st = 0;
	uint8_t *body = NULL;
	uint32_t blen = 0;
	int ok = sidecar_rpc(OW_OP_GET_SQUARE, req, 8u, &st, &body, &blen);
	if (!ok || st != OW_STATUS_OK || !body) {
		sidecar_reply_free(body);
		return ret_null_val();
	}
	CByondValue res = ret_str_val((const char *)body);
	sidecar_reply_free(body);
	return res;
}

OW_EXPORT CByondValue del_square(u4c n, CByondValue v[]) {
	if (!g_conn.alive || n < 2) return ret_str_val("ERR:not open");
	uint8_t req[8];
	wr_u32(req + 0, arg_to_u32(n, v, 0));
	wr_u32(req + 4, arg_to_u32(n, v, 1));
	uint8_t st = 0;
	uint8_t *body = NULL;
	uint32_t blen = 0;
	int ok = sidecar_rpc(OW_OP_DEL_SQUARE, req, 8u, &st, &body, &blen);
	CByondValue res = ret_str_val((ok && body) ? (const char *)body : "ERR:rpc");
	sidecar_reply_free(body);
	return res;
}

OW_EXPORT CByondValue flush_world(u4c n, CByondValue v[]) {
	(void)n; (void)v;
	if (!g_conn.alive) return ret_str_val("ERR:not open");
	uint8_t st = 0;
	uint8_t *body = NULL;
	uint32_t blen = 0;
	int ok = sidecar_rpc(OW_OP_FLUSH, NULL, 0u, &st, &body, &blen);
	CByondValue res = ret_str_val((ok && body) ? (const char *)body : "ERR:rpc");
	sidecar_reply_free(body);
	return res;
}

OW_EXPORT CByondValue compact_world(u4c n, CByondValue v[]) {
	(void)n; (void)v;
	if (!g_conn.alive) return ret_str_val("{\"ok\":0,\"err\":\"not open\"}");
	uint8_t st = 0;
	uint8_t *body = NULL;
	uint32_t blen = 0;
	int ok = sidecar_rpc(OW_OP_COMPACT, NULL, 0u, &st, &body, &blen);
	CByondValue res = ret_str_val((ok && body) ? (const char *)body : "{\"ok\":0,\"err\":\"rpc\"}");
	sidecar_reply_free(body);
	return res;
}

OW_EXPORT CByondValue sim_set_dead(u4c n, CByondValue v[]) {
	if (!g_conn.alive || n < 3) return ret_num_val(0.0f);
	uint8_t req[12];
	wr_u32(req + 0, arg_to_u32(n, v, 0));
	wr_u32(req + 4, arg_to_u32(n, v, 1));
	wr_u32(req + 8, arg_to_u32(n, v, 2));
	uint8_t st = 0;
	uint8_t *body = NULL;
	uint32_t blen = 0;
	int ok = sidecar_rpc(OW_OP_SIM_SET_DEAD, req, 12u, &st, &body, &blen);
	sidecar_reply_free(body);
	return ret_num_val((ok && st == OW_STATUS_OK) ? 1.0f : 0.0f);
}

OW_EXPORT CByondValue sim_get_dead(u4c n, CByondValue v[]) {
	if (!g_conn.alive || n < 2) return ret_num_val(0.0f);
	uint8_t req[8];
	wr_u32(req + 0, arg_to_u32(n, v, 0));
	wr_u32(req + 4, arg_to_u32(n, v, 1));
	uint8_t st = 0;
	uint8_t *body = NULL;
	uint32_t blen = 0;
	int ok = sidecar_rpc(OW_OP_SIM_GET_DEAD, req, 8u, &st, &body, &blen);
	float val = (ok && st == OW_STATUS_OK && body && blen >= 4u) ? (float)rd_u32(body) : 0.0f;
	sidecar_reply_free(body);
	return ret_num_val(val);
}

OW_EXPORT CByondValue sim_add_dead_delta(u4c n, CByondValue v[]) {
	if (!g_conn.alive || n < 3) return ret_num_val(0.0f);
	uint8_t req[12];
	wr_u32(req + 0, arg_to_u32(n, v, 0));
	wr_u32(req + 4, arg_to_u32(n, v, 1));
	wr_u32(req + 8, (uint32_t)arg_to_i32(n, v, 2));
	uint8_t st = 0;
	uint8_t *body = NULL;
	uint32_t blen = 0;
	int ok = sidecar_rpc(OW_OP_SIM_ADD_DEAD_DELTA, req, 12u, &st, &body, &blen);
	float val = (ok && st == OW_STATUS_OK && body && blen >= 4u) ? (float)rd_i32(body) : 0.0f;
	sidecar_reply_free(body);
	return ret_num_val(val);
}

OW_EXPORT CByondValue sim_get_dead_delta(u4c n, CByondValue v[]) {
	if (!g_conn.alive || n < 2) return ret_num_val(0.0f);
	uint8_t req[8];
	wr_u32(req + 0, arg_to_u32(n, v, 0));
	wr_u32(req + 4, arg_to_u32(n, v, 1));
	uint8_t st = 0;
	uint8_t *body = NULL;
	uint32_t blen = 0;
	int ok = sidecar_rpc(OW_OP_SIM_GET_DEAD_DELTA, req, 8u, &st, &body, &blen);
	float val = (ok && st == OW_STATUS_OK && body && blen >= 4u) ? (float)rd_i32(body) : 0.0f;
	sidecar_reply_free(body);
	return ret_num_val(val);
}

OW_EXPORT CByondValue sim_dead_deltas_dump(u4c n, CByondValue v[]) {
	(void)n; (void)v;
	if (!g_conn.alive) return ret_str_val("{}");
	uint8_t st = 0;
	uint8_t *body = NULL;
	uint32_t blen = 0;
	int ok = sidecar_rpc(OW_OP_SIM_DEAD_DELTAS_DUMP, NULL, 0u, &st, &body, &blen);
	CByondValue res = ret_str_val((ok && st == OW_STATUS_OK && body) ? (const char *)body : "{}");
	sidecar_reply_free(body);
	return res;
}

OW_EXPORT CByondValue sim_dead_deltas_load(u4c n, CByondValue v[]) {
	if (!g_conn.alive || n < 1) return ret_str_val("ERR:not open");
	size_t dlen = 0;
	char *data = arg_to_cstr(n, v, 0, &dlen);
	if (!data) return ret_str_val("ERR:bad json");
	if (dlen > OW_MAX_SQUARE_BYTES) {
		free(data);
		return ret_str_val("ERR:payload too large");
	}
	uint8_t st = 0;
	uint8_t *body = NULL;
	uint32_t blen = 0;
	int ok = sidecar_rpc(OW_OP_SIM_DEAD_DELTAS_LOAD, data, (uint32_t)dlen, &st, &body, &blen);
	free(data);
	CByondValue res = ret_str_val((ok && body) ? (const char *)body : "ERR:rpc");
	sidecar_reply_free(body);
	return res;
}

OW_EXPORT CByondValue sim_warm(u4c n, CByondValue v[]) {
	if (!g_conn.alive || n < 5) return ret_num_val(0.0f);
	uint8_t req[20];
	wr_u32(req + 0, arg_to_u32(n, v, 0));
	wr_u32(req + 4, arg_to_u32(n, v, 1));
	wr_u32(req + 8, arg_to_u32(n, v, 2));
	wr_u32(req + 12, arg_to_u32(n, v, 3));
	wr_u32(req + 16, arg_to_u32(n, v, 4));
	uint8_t st = 0;
	uint8_t *body = NULL;
	uint32_t blen = 0;
	int ok = sidecar_rpc(OW_OP_SIM_WARM, req, 20u, &st, &body, &blen);
	float val = (ok && st == OW_STATUS_OK && body && blen >= 4u) ? (float)rd_u32(body) : 0.0f;
	sidecar_reply_free(body);
	return ret_num_val(val);
}

OW_EXPORT CByondValue sim_heat_get(u4c n, CByondValue v[]) {
	if (!g_conn.alive || n < 4) return ret_num_val(0.0f);
	uint8_t req[16];
	wr_u32(req + 0, arg_to_u32(n, v, 0));
	wr_u32(req + 4, arg_to_u32(n, v, 1));
	wr_u32(req + 8, arg_to_u32(n, v, 2));
	wr_u32(req + 12, arg_to_u32(n, v, 3));
	uint8_t st = 0;
	uint8_t *body = NULL;
	uint32_t blen = 0;
	int ok = sidecar_rpc(OW_OP_SIM_HEAT_GET, req, 16u, &st, &body, &blen);
	float val = (ok && st == OW_STATUS_OK && body && blen >= 4u) ? (float)rd_u32(body) : 0.0f;
	sidecar_reply_free(body);
	return ret_num_val(val);
}

OW_EXPORT CByondValue sim_heat_set(u4c n, CByondValue v[]) {
	if (!g_conn.alive || n < 4) return ret_num_val(0.0f);
	uint8_t req[16];
	wr_u32(req + 0, arg_to_u32(n, v, 0));
	wr_u32(req + 4, arg_to_u32(n, v, 1));
	wr_u32(req + 8, arg_to_u32(n, v, 2));
	wr_u32(req + 12, arg_to_u32(n, v, 3));
	uint8_t st = 0;
	uint8_t *body = NULL;
	uint32_t blen = 0;
	int ok = sidecar_rpc(OW_OP_SIM_HEAT_SET, req, 16u, &st, &body, &blen);
	sidecar_reply_free(body);
	return ret_num_val((ok && st == OW_STATUS_OK) ? 1.0f : 0.0f);
}

OW_EXPORT CByondValue sim_heat_decay(u4c n, CByondValue v[]) {
	if (!g_conn.alive || n < 3) return ret_num_val(0.0f);
	uint8_t req[12];
	wr_u32(req + 0, arg_to_u32(n, v, 0));
	wr_u32(req + 4, arg_to_u32(n, v, 1));
	wr_u32(req + 8, arg_to_u32(n, v, 2));
	uint8_t st = 0;
	uint8_t *body = NULL;
	uint32_t blen = 0;
	int ok = sidecar_rpc(OW_OP_SIM_HEAT_DECAY_ALL, req, 12u, &st, &body, &blen);
	float val = (ok && st == OW_STATUS_OK && body && blen >= 4u) ? (float)rd_u32(body) : 0.0f;
	sidecar_reply_free(body);
	return ret_num_val(val);
}

OW_EXPORT CByondValue sim_hottest(u4c n, CByondValue v[]) {
	if (!g_conn.alive || n < 5) return ret_null_val();
	uint8_t req[20];
	wr_u32(req + 0, arg_to_u32(n, v, 0));
	wr_u32(req + 4, arg_to_u32(n, v, 1));
	wr_u32(req + 8, arg_to_u32(n, v, 2));
	wr_u32(req + 12, arg_to_u32(n, v, 3));
	wr_u32(req + 16, arg_to_u32(n, v, 4));
	uint8_t st = 0;
	uint8_t *body = NULL;
	uint32_t blen = 0;
	int ok = sidecar_rpc(OW_OP_SIM_HOTTEST, req, 20u, &st, &body, &blen);
	if (!ok || st != OW_STATUS_OK || !body || blen < 12u) {
		sidecar_reply_free(body);
		return ret_null_val();
	}
	char buf[96];
	snprintf(buf, sizeof(buf), "[%u,%u,%u]", (unsigned)rd_u32(body + 0), (unsigned)rd_u32(body + 4), (unsigned)rd_u32(body + 8));
	sidecar_reply_free(body);
	return ret_str_val(buf);
}

OW_EXPORT CByondValue sim_dead_come_back(u4c n, CByondValue v[]) {
	if (!g_conn.alive || n < 4) return ret_num_val(0.0f);
	uint8_t pfx[16];
	wr_u32(pfx + 0, arg_to_u32(n, v, 0));
	wr_u32(pfx + 4, arg_to_u32(n, v, 1));
	wr_u32(pfx + 8, arg_to_u32(n, v, 2));
	wr_u32(pfx + 12, arg_to_u32(n, v, 3));
	size_t clen = 0;
	char *csv = (n >= 5) ? arg_to_cstr(n, v, 4, &clen) : NULL;
	if (clen > OW_MAX_SQUARE_BYTES) {
		free(csv);
		return ret_num_val(0.0f);
	}
	uint8_t st = 0;
	uint8_t *body = NULL;
	uint32_t blen = 0;
	int ok = sidecar_rpc2(OW_OP_SIM_DEAD_COME_BACK, pfx, 16u, csv, (uint32_t)clen, &st, &body, &blen);
	free(csv);
	float val = (ok && st == OW_STATUS_OK && body && blen >= 4u) ? (float)rd_u32(body) : 0.0f;
	sidecar_reply_free(body);
	return ret_num_val(val);
}

OW_EXPORT CByondValue sim_dead_sum_rect(u4c n, CByondValue v[]) {
	if (!g_conn.alive || n < 4) return ret_num_val(0.0f);
	uint8_t req[16];
	wr_u32(req + 0, arg_to_u32(n, v, 0));
	wr_u32(req + 4, arg_to_u32(n, v, 1));
	wr_u32(req + 8, arg_to_u32(n, v, 2));
	wr_u32(req + 12, arg_to_u32(n, v, 3));
	uint8_t st = 0;
	uint8_t *body = NULL;
	uint32_t blen = 0;
	int ok = sidecar_rpc(OW_OP_SIM_DEAD_SUM_RECT, req, 16u, &st, &body, &blen);
	float val = (ok && st == OW_STATUS_OK && body && blen >= 4u) ? (float)rd_u32(body) : 0.0f;
	sidecar_reply_free(body);
	return ret_num_val(val);
}

OW_EXPORT CByondValue sim_horde_pull(u4c n, CByondValue v[]) {
	if (!g_conn.alive || n < 4) return ret_num_val(0.0f);
	uint8_t req[16];
	wr_u32(req + 0, arg_to_u32(n, v, 0));
	wr_u32(req + 4, arg_to_u32(n, v, 1));
	wr_u32(req + 8, arg_to_u32(n, v, 2));
	wr_u32(req + 12, arg_to_u32(n, v, 3));
	uint8_t st = 0;
	uint8_t *body = NULL;
	uint32_t blen = 0;
	int ok = sidecar_rpc(OW_OP_SIM_HORDE_PULL, req, 16u, &st, &body, &blen);
	float val = (ok && st == OW_STATUS_OK && body && blen >= 4u) ? (float)rd_u32(body) : 0.0f;
	sidecar_reply_free(body);
	return ret_num_val(val);
}

/* Returns a 1024-char ASCII tile-code string ('@' + code) for a 32x32 SPK square, or null if absent. */
OW_EXPORT CByondValue spk_square(u4c n, CByondValue v[]) {
	if (!g_conn.alive || n < 2) return ret_null_val();
	uint8_t req[8];
	wr_u32(req + 0, arg_to_u32(n, v, 0));
	wr_u32(req + 4, arg_to_u32(n, v, 1));
	uint8_t st = 0;
	uint8_t *body = NULL;
	uint32_t blen = 0;
	int ok = sidecar_rpc(OW_OP_SPK_SQUARE, req, 8u, &st, &body, &blen);
	if (!ok || st != OW_STATUS_OK || !body || blen == 0) {
		sidecar_reply_free(body);
		return ret_null_val();
	}
	char stack_ascii[1025];
	char *ascii = (blen <= 1024u) ? stack_ascii : (char *)malloc((size_t)blen + 1u);
	if (!ascii) { sidecar_reply_free(body); return ret_null_val(); }
	for (uint32_t i = 0; i < blen; i++) {
		ascii[i] = (char)('@' + (body[i] & 0x3fu));
	}
	ascii[blen] = '\0';
	sidecar_reply_free(body);
	CByondValue res = ret_str_val(ascii);
	if (ascii != stack_ascii) free(ascii);
	return res;
}

/* Returns JSON {"t":"...","r":"..."(opt),"p":[[idx1,prop_id,dir,loot_tbl,loot_tier,storey],...]} or null. */
OW_EXPORT CByondValue spk_square_meta(u4c n, CByondValue v[]) {
	if (!g_conn.alive || n < 2) return ret_null_val();
	uint8_t req[8];
	wr_u32(req + 0, arg_to_u32(n, v, 0));
	wr_u32(req + 4, arg_to_u32(n, v, 1));
	uint8_t st = 0;
	uint8_t *body = NULL;
	uint32_t blen = 0;
	int ok = sidecar_rpc(OW_OP_SPK_SQUARE_META, req, 8u, &st, &body, &blen);
	if (!ok || st != OW_STATUS_OK || !body || blen == 0) {
		sidecar_reply_free(body);
		return ret_null_val();
	}
	CByondValue res = ret_str_val((const char *)body);
	sidecar_reply_free(body);
	return res;
}

OW_EXPORT CByondValue world_stats(u4c n, CByondValue v[]) {
	(void)n; (void)v;
	if (!g_conn.alive) return ret_str_val("{\"opened\":0}");
	uint8_t st = 0;
	uint8_t *body = NULL;
	uint32_t blen = 0;
	int ok = sidecar_rpc(OW_OP_STATS, NULL, 0u, &st, &body, &blen);
	CByondValue res = ret_str_val((ok && body) ? (const char *)body : "{\"opened\":0}");
	sidecar_reply_free(body);
	return res;
}

OW_EXPORT CByondValue close_world(u4c n, CByondValue v[]) {
	(void)n; (void)v;
	sidecar_stop();
	return ret_str_val("OK");
}

/* ---------- BYOND 516 byondapi.h Direct Bridge (Zero-String-Table Hashing, Diff, JSON, Batch Sim) ---------- */

static void dec_ref_val(const CByondValue *val) {
	if (val && !ByondValue_IsNull(val) && !ByondValue_IsNum(val)) {
		ByondValue_DecRef(val);
	}
}

static void dec_ref_array(const CByondValue *arr, u4c count) {
	for (u4c i = 0; i < count; i++) {
		dec_ref_val(&arr[i]);
	}
}

/* Reads a string CByondValue into stack buffer when small, else heap; caller frees if != stack_buf. */
static char *val_to_cstr_fast(const CByondValue *val, char *stack_buf, size_t stack_cap, size_t *out_len) {
	if (out_len) *out_len = 0;
	u4c cap = (u4c)stack_cap;
	if (Byond_ToString(val, stack_buf, &cap)) {
		size_t len = (cap > 0 && stack_buf[cap - 1u] == '\0') ? (size_t)(cap - 1u) : (size_t)cap;
		stack_buf[len] = '\0';
		if (out_len) *out_len = len;
		return stack_buf;
	}
	if (cap == 0) return NULL;
	char *heap = (char *)malloc((size_t)cap + 1u);
	if (!heap) return NULL;
	u4c hcap = cap + 1u;
	if (!Byond_ToString(val, heap, &hcap)) {
		free(heap);
		return NULL;
	}
	size_t len = (hcap > 0 && heap[hcap - 1u] == '\0') ? (size_t)(hcap - 1u) : (size_t)hcap;
	heap[len] = '\0';
	if (out_len) *out_len = len;
	return heap;
}

/* Dual 64-bit SplitMix/FNV-1a hasher (128-bit digest -> 32 lowercase hex chars). */
typedef struct {
	uint64_t h1;
	uint64_t h2;
} Hash128;

static void h128_init(Hash128 *h) {
	h->h1 = 0xcbf29ce484222325ULL;
	h->h2 = 0x9e3779b97f4a7c15ULL;
}

static void h128_mix_u64(Hash128 *h, uint64_t x) {
	h->h1 ^= x;
	h->h1 *= 0x100000001b3ULL;
	h->h2 ^= (x + 0x9e3779b97f4a7c15ULL);
	h->h2 = (h->h2 ^ (h->h2 >> 30)) * 0xbf58476d1ce4e5b9ULL;
}

static void h128_mix_bytes(Hash128 *h, const uint8_t *p, size_t n) {
	h128_mix_u64(h, (uint64_t)n);
	for (size_t i = 0; i < n; i++) {
		h->h1 = (h->h1 ^ (uint64_t)p[i]) * 0x100000001b3ULL;
		h->h2 = (h->h2 * 1315423911ULL) ^ ((uint64_t)p[i] + (h->h2 >> 2));
	}
}

static int hash_byond_value(Hash128 *h, const CByondValue *val, int depth) {
	if (depth > 16) return 0;
	if (ByondValue_IsNull(val)) {
		h128_mix_u64(h, 0x01u);
		return 1;
	}
	if (ByondValue_IsNum(val)) {
		float f = ByondValue_GetNum(val);
		if (f == 0.0f) f = 0.0f;
		uint32_t bits = 0;
		memcpy(&bits, &f, 4);
		h128_mix_u64(h, 0x02ULL | ((uint64_t)bits << 8));
		return 1;
	}
	if (ByondValue_IsList(val)) {
		u4c len = 0;
		(void)Byond_ReadListAssoc(val, NULL, &len);
		h128_mix_u64(h, 0x03ULL | ((uint64_t)len << 8));
		if (len == 0) return 1;
		CByondValue stack_items[64];
		CByondValue *items = (len <= 64u) ? stack_items : (CByondValue *)malloc((size_t)len * sizeof(CByondValue));
		if (!items) return 0;
		u4c rlen = len;
		int ok = 1;
		if (!Byond_ReadListAssoc(val, items, &rlen)) {
			ok = 0;
		} else {
			for (u4c i = 0; i < rlen; i++) {
				if (!hash_byond_value(h, &items[i], depth + 1)) {
					ok = 0;
					break;
				}
			}
			dec_ref_array(items, rlen);
		}
		if (items != stack_items) free(items);
		return ok;
	}
	char sbuf[512];
	size_t slen = 0;
	char *s = val_to_cstr_fast(val, sbuf, sizeof(sbuf), &slen);
	if (!s) return 0;
	h128_mix_u64(h, 0x04ULL | ((uint64_t)ByondValue_Type(val) << 8));
	h128_mix_bytes(h, (const uint8_t *)s, slen);
	if (s != sbuf) free(s);
	return 1;
}

/* Recursively hashes one or more CByondValue arguments into a 32-char lowercase hex digest without json_encode(). */
OW_EXPORT CByondValue hash_value(u4c n, CByondValue v[]) {
	if (n == 0) return ret_null_val();
	Hash128 h;
	h128_init(&h);
	h128_mix_u64(&h, (uint64_t)n);
	for (u4c i = 0; i < n; i++) {
		if (!hash_byond_value(&h, &v[i], 0)) {
			return ret_null_val();
		}
	}
	char hex[33];
	snprintf(hex, sizeof(hex), "%016llx%016llx", (unsigned long long)h.h1, (unsigned long long)h.h2);
	return ret_str_val(hex);
}

static int compare_byond_values(const CByondValue *a, const CByondValue *b, int depth) {
	if (depth > 16) return 0;
	if (ByondValue_IsNull(a) && ByondValue_IsNull(b)) return 1;
	if (ByondValue_IsNull(a) || ByondValue_IsNull(b)) return 0;
	if (ByondValue_IsNum(a) && ByondValue_IsNum(b)) {
		return ByondValue_GetNum(a) == ByondValue_GetNum(b);
	}
	if (ByondValue_IsNum(a) || ByondValue_IsNum(b)) return 0;
	if (ByondValue_IsList(a) && ByondValue_IsList(b)) {
		if (a->data.ref == b->data.ref && a->type == b->type) return 1;
		u4c la = 0, lb = 0;
		(void)Byond_ReadListAssoc(a, NULL, &la);
		(void)Byond_ReadListAssoc(b, NULL, &lb);
		if (la != lb) return 0;
		if (la == 0) return 1;
		CByondValue sa[64], sb[64];
		CByondValue *ia = (la <= 64u) ? sa : (CByondValue *)malloc((size_t)la * sizeof(CByondValue));
		CByondValue *ib = (lb <= 64u) ? sb : (CByondValue *)malloc((size_t)lb * sizeof(CByondValue));
		if (!ia || !ib) {
			if (ia != sa) free(ia);
			if (ib != sb) free(ib);
			return 0;
		}
		u4c rla = la, rlb = lb;
		int eq = 1;
		int oka = Byond_ReadListAssoc(a, ia, &rla) ? 1 : 0;
		int okb = Byond_ReadListAssoc(b, ib, &rlb) ? 1 : 0;
		if (!oka || !okb || rla != rlb) {
			eq = 0;
		} else {
			for (u4c i = 0; i < rla; i++) {
				if (!compare_byond_values(&ia[i], &ib[i], depth + 1)) {
					eq = 0;
					break;
				}
			}
		}
		if (oka) dec_ref_array(ia, rla);
		if (okb) dec_ref_array(ib, rlb);
		if (ia != sa) free(ia);
		if (ib != sb) free(ib);
		return eq;
	}
	if (ByondValue_IsList(a) || ByondValue_IsList(b)) return 0;
	if (a->type == b->type && a->data.ref == b->data.ref) return 1;
	char sba[512], sbb[512];
	size_t la = 0, lb = 0;
	char *sa = val_to_cstr_fast(a, sba, sizeof(sba), &la);
	char *sb = val_to_cstr_fast(b, sbb, sizeof(sbb), &lb);
	int eq = (sa && sb && la == lb && memcmp(sa, sb, la) == 0) ? 1 : 0;
	if (sa && sa != sba) free(sa);
	if (sb && sb != sbb) free(sb);
	return eq;
}

/* Recursively compares two CByondValue trees without json_encode(). Returns 1 if equal, 0 otherwise. */
OW_EXPORT CByondValue values_equal(u4c n, CByondValue v[]) {
	if (n < 2) return ret_num_val(0.0f);
	return ret_num_val(compare_byond_values(&v[0], &v[1], 0) ? 1.0f : 0.0f);
}

/* Direct C JSON serializer from CByondValue into a reusable C byte buffer (zero BYOND string-table allocation). */
typedef struct {
	char  *data;
	size_t len;
	size_t cap;
} JsonBuf;

static int jb_reserve(JsonBuf *jb, size_t extra) {
	if (jb->len + extra + 1u <= jb->cap) return 1;
	size_t ncap = jb->cap ? jb->cap : 8192u;
	while (ncap < jb->len + extra + 1u) {
		if (ncap > OW_MAX_SQUARE_BYTES) { ncap = jb->len + extra + 1u; break; }
		ncap *= 2u;
	}
	if (ncap > (size_t)OW_MAX_SQUARE_BYTES + 4096u) return 0;
	char *p = (char *)realloc(jb->data, ncap);
	if (!p) return 0;
	jb->data = p;
	jb->cap = ncap;
	return 1;
}

static int jb_put_n(JsonBuf *jb, const char *s, size_t n) {
	if (!jb_reserve(jb, n)) return 0;
	memcpy(jb->data + jb->len, s, n);
	jb->len += n;
	jb->data[jb->len] = '\0';
	return 1;
}

static int jb_put_c(JsonBuf *jb, char c) {
	if (!jb_reserve(jb, 1u)) return 0;
	jb->data[jb->len++] = c;
	jb->data[jb->len] = '\0';
	return 1;
}

static int jb_put_json_str(JsonBuf *jb, const char *s, size_t len) {
	if (!jb_put_c(jb, '"')) return 0;
	for (size_t i = 0; i < len; i++) {
		unsigned char c = (unsigned char)s[i];
		if (c == '"') { if (!jb_put_n(jb, "\\\"", 2u)) return 0; }
		else if (c == '\\') { if (!jb_put_n(jb, "\\\\", 2u)) return 0; }
		else if (c == '\b') { if (!jb_put_n(jb, "\\b", 2u)) return 0; }
		else if (c == '\f') { if (!jb_put_n(jb, "\\f", 2u)) return 0; }
		else if (c == '\n') { if (!jb_put_n(jb, "\\n", 2u)) return 0; }
		else if (c == '\r') { if (!jb_put_n(jb, "\\r", 2u)) return 0; }
		else if (c == '\t') { if (!jb_put_n(jb, "\\t", 2u)) return 0; }
		else if (c < 0x20u) {
			char esc[8];
			snprintf(esc, sizeof(esc), "\\u%04x", (unsigned)c);
			if (!jb_put_n(jb, esc, 6u)) return 0;
		} else {
			if (!jb_put_c(jb, (char)c)) return 0;
		}
	}
	return jb_put_c(jb, '"');
}

static int jb_encode_val(JsonBuf *jb, const CByondValue *val, int depth) {
	if (depth > 16 || jb->len > OW_MAX_SQUARE_BYTES) return 0;
	if (ByondValue_IsNull(val)) {
		return jb_put_n(jb, "null", 4u);
	}
	if (ByondValue_IsNum(val)) {
		float f = ByondValue_GetNum(val);
		if (!(f == f) || !isfinite(f)) return jb_put_n(jb, "null", 4u);
		char nbuf[32];
		int nlen = 0;
		if (floorf(f) == f && fabsf(f) < 16777216.0f) {
			nlen = snprintf(nbuf, sizeof(nbuf), "%d", (int)f);
		} else {
			nlen = snprintf(nbuf, sizeof(nbuf), "%.6g", (double)f);
		}
		return (nlen > 0) ? jb_put_n(jb, nbuf, (size_t)nlen) : 0;
	}
	if (ByondValue_IsList(val)) {
		u4c len = 0;
		(void)Byond_ReadListAssoc(val, NULL, &len);
		if (len == 0) return jb_put_n(jb, "[]", 2u);
		CByondValue stack_items[64];
		CByondValue *items = (len <= 64u) ? stack_items : (CByondValue *)malloc((size_t)len * sizeof(CByondValue));
		if (!items) return 0;
		u4c rlen = len;
		int ok = 1;
		if (!Byond_ReadListAssoc(val, items, &rlen)) {
			ok = 0;
		} else {
			int is_assoc = 0;
			for (u4c i = 1; i < rlen; i += 2u) {
				if (!ByondValue_IsNull(&items[i])) {
					is_assoc = 1;
					break;
				}
			}
			if (is_assoc) {
				if (!jb_put_c(jb, '{')) ok = 0;
				for (u4c i = 0; ok && i + 1u < rlen; i += 2u) {
					if (i > 0 && !jb_put_c(jb, ',')) { ok = 0; break; }
					char kbuf[256];
					size_t klen = 0;
					char *ks = val_to_cstr_fast(&items[i], kbuf, sizeof(kbuf), &klen);
					if (!ks) { ok = 0; break; }
					if (!jb_put_json_str(jb, ks, klen)) ok = 0;
					if (ks != kbuf) free(ks);
					if (ok && !jb_put_c(jb, ':')) ok = 0;
					if (ok && !jb_encode_val(jb, &items[i + 1u], depth + 1)) ok = 0;
				}
				if (ok && !jb_put_c(jb, '}')) ok = 0;
			} else {
				if (!jb_put_c(jb, '[')) ok = 0;
				for (u4c i = 0; ok && i < rlen; i += 2u) {
					if (i > 0 && !jb_put_c(jb, ',')) { ok = 0; break; }
					if (!jb_encode_val(jb, &items[i], depth + 1)) ok = 0;
				}
				if (ok && !jb_put_c(jb, ']')) ok = 0;
			}
			dec_ref_array(items, rlen);
		}
		if (items != stack_items) free(items);
		return ok;
	}
	char sbuf[512];
	size_t slen = 0;
	char *s = val_to_cstr_fast(val, sbuf, sizeof(sbuf), &slen);
	if (!s) return 0;
	int ok = jb_put_json_str(jb, s, slen);
	if (s != sbuf) free(s);
	return ok;
}

/* Serializes a DM square record list directly in C and writes it to the 64-bit KKV WAL with zero BYOND string allocation. */
OW_EXPORT CByondValue put_square_list(u4c n, CByondValue v[]) {
	if (!g_conn.alive || n < 3) return ret_str_val("ERR:not open");
	uint32_t cx = arg_to_u32(n, v, 0);
	uint32_t cy = arg_to_u32(n, v, 1);
	JsonBuf jb = { NULL, 0, 0 };
	if (!jb_encode_val(&jb, &v[2], 0) || !jb.data || jb.len > OW_MAX_SQUARE_BYTES) {
		free(jb.data);
		return ret_str_val("ERR:encode");
	}
	uint8_t pfx[8];
	wr_u32(pfx + 0, cx);
	wr_u32(pfx + 4, cy);
	uint8_t st = 0;
	uint8_t *body = NULL;
	uint32_t blen = 0;
	int ok = sidecar_rpc2(OW_OP_PUT_SQUARE, pfx, 8u, jb.data, (uint32_t)jb.len, &st, &body, &blen);
	free(jb.data);
	CByondValue res = ret_str_val((ok && body) ? (const char *)body : "ERR:rpc");
	sidecar_reply_free(body);
	return res;
}

/* Compiled per-turf-type default var schema for C-speed turf_dirty() checks (replaces 40k/unload DM loops). */
#define OW_MAX_TURF_SCHEMAS 256u
enum { TFD_NULL = 0, TFD_NUM = 1, TFD_STR = 2, TFD_OTHER = 3 };

typedef struct {
	u4c      strid;
	uint8_t  kind;
	uint8_t  skip_fresh;
	float    num_val;
	char    *str_val;
	size_t   str_len;
} TurfFieldDef;

typedef struct {
	int           used;
	TurfFieldDef *fields;
	uint32_t      count;
} TurfSchema;

static TurfSchema g_turf_schemas[OW_MAX_TURF_SCHEMAS];

static void free_turf_schema(TurfSchema *ts) {
	if (ts->fields) {
		for (uint32_t i = 0; i < ts->count; i++) {
			free(ts->fields[i].str_val);
		}
		free(ts->fields);
		ts->fields = NULL;
	}
	ts->count = 0;
	ts->used = 0;
}

/* Registers a turf type's defaults assoc list under schema_id (1..255). Returns 1 on success. */
OW_EXPORT CByondValue register_turf_schema(u4c n, CByondValue v[]) {
	if (n < 2 || !ByondValue_IsList(&v[1])) return ret_num_val(0.0f);
	uint32_t sid = arg_to_u32(n, v, 0);
	if (sid == 0u || sid >= OW_MAX_TURF_SCHEMAS) return ret_num_val(0.0f);
	u4c len = 0;
	(void)Byond_ReadListAssoc(&v[1], NULL, &len);
	CByondValue *items = (len > 0) ? (CByondValue *)malloc((size_t)len * sizeof(CByondValue)) : NULL;
	if (len > 0 && !items) return ret_num_val(0.0f);
	u4c rlen = len;
	if (len > 0 && !Byond_ReadListAssoc(&v[1], items, &rlen)) {
		free(items);
		return ret_num_val(0.0f);
	}
	uint32_t pairs = rlen / 2u;
	TurfFieldDef *defs = (pairs > 0) ? (TurfFieldDef *)calloc(pairs, sizeof(TurfFieldDef)) : NULL;
	if (pairs > 0 && !defs) {
		if (items) { dec_ref_array(items, rlen); free(items); }
		return ret_num_val(0.0f);
	}
	uint32_t out_cnt = 0;
	for (uint32_t i = 0; i < pairs; i++) {
		char kbuf[128];
		size_t klen = 0;
		char *ks = val_to_cstr_fast(&items[i * 2u], kbuf, sizeof(kbuf), &klen);
		if (!ks || klen == 0) {
			if (ks && ks != kbuf) free(ks);
			continue;
		}
		u4c strid = Byond_GetStrId(ks);
		uint8_t skip_fresh = (strcmp(ks, "flooring_override") == 0 || strcmp(ks, "deadicon_state") == 0) ? 1u : 0u;
		if (ks != kbuf) free(ks);
		if (strid == 0xffffu) continue; /* NONE */
		TurfFieldDef *d = &defs[out_cnt];
		d->strid = strid;
		d->skip_fresh = skip_fresh;
		const CByondValue *dv = &items[i * 2u + 1u];
		if (ByondValue_IsNull(dv)) {
			d->kind = TFD_NULL;
		} else if (ByondValue_IsNum(dv)) {
			d->kind = TFD_NUM;
			d->num_val = ByondValue_GetNum(dv);
		} else if (ByondValue_IsStr(dv)) {
			char vbuf[512];
			size_t vlen = 0;
			char *vs = val_to_cstr_fast(dv, vbuf, sizeof(vbuf), &vlen);
			if (vs) {
				d->kind = TFD_STR;
				d->str_len = vlen;
				d->str_val = (char *)malloc(vlen + 1u);
				if (d->str_val) memcpy(d->str_val, vs, vlen + 1u);
				if (vs != vbuf) free(vs);
			} else {
				d->kind = TFD_OTHER;
			}
		} else {
			d->kind = TFD_OTHER;
		}
		out_cnt++;
	}
	if (items) {
		dec_ref_array(items, rlen);
		free(items);
	}
	free_turf_schema(&g_turf_schemas[sid]);
	g_turf_schemas[sid].fields = defs;
	g_turf_schemas[sid].count = out_cnt;
	g_turf_schemas[sid].used = 1;
	return ret_num_val(1.0f);
}

/* Returns 0 when turf T has zero non-fresh changed saved fields under schema_id, 1 if any changed or schema missing. */
OW_EXPORT CByondValue turf_dirty(u4c n, CByondValue v[]) {
	if (n < 2) return ret_num_val(1.0f);
	uint32_t sid = arg_to_u32(n, v, 1);
	if (sid == 0u || sid >= OW_MAX_TURF_SCHEMAS || !g_turf_schemas[sid].used) return ret_num_val(1.0f);
	const TurfSchema *ts = &g_turf_schemas[sid];
	const CByondValue *turf = &v[0];
	for (uint32_t i = 0; i < ts->count; i++) {
		const TurfFieldDef *f = &ts->fields[i];
		if (f->skip_fresh) continue;
		CByondValue cur;
		ByondValue_Clear(&cur);
		if (!Byond_ReadVarByStrId(turf, f->strid, &cur)) {
			return ret_num_val(1.0f);
		}
		if (ByondValue_IsNull(&cur)) {
			if (f->kind != TFD_NULL) return ret_num_val(1.0f);
			continue;
		}
		if (ByondValue_IsNum(&cur)) {
			float fv = ByondValue_GetNum(&cur);
			if (f->kind != TFD_NUM || fv != f->num_val) return ret_num_val(1.0f);
			continue;
		}
		if (ByondValue_IsStr(&cur)) {
			int dirty = 1;
			if (f->kind == TFD_STR && f->str_val) {
				char sbuf[512];
				size_t slen = 0;
				char *s = val_to_cstr_fast(&cur, sbuf, sizeof(sbuf), &slen);
				if (s) {
					if (slen == f->str_len && memcmp(s, f->str_val, slen) == 0) dirty = 0;
					if (s != sbuf) free(s);
				}
			}
			ByondValue_DecRef(&cur);
			if (dirty) return ret_num_val(1.0f);
			continue;
		}
		if (ByondValue_IsList(&cur)) {
			u4c llen = 0;
			(void)Byond_ReadList(&cur, NULL, &llen);
			ByondValue_DecRef(&cur);
			/* Matches ground_turf_changes: empty lists are ignored; non-empty lists fall through to full check. */
			if (llen > 0) return ret_num_val(1.0f);
			continue;
		}
		/* Datums / paths / icons / refs are always ignored by ground_turf_changes(). */
		ByondValue_DecRef(&cur);
	}
	return ret_num_val(0.0f);
}

/* Batched heat lookup: coords_list = list(cx0, cy0, cx1, cy1, ...), returns list(h0, h1, ...) in milli-units in 1 RPC. */
OW_EXPORT CByondValue sim_heat_batch(u4c n, CByondValue v[]) {
	if (!g_conn.alive || n < 3 || !ByondValue_IsList(&v[0])) return ret_null_val();
	uint32_t now_ds = arg_to_u32(n, v, 1);
	uint32_t half_ds = arg_to_u32(n, v, 2);
	u4c llen = 0;
	(void)Byond_ReadList(&v[0], NULL, &llen);
	uint32_t count = (uint32_t)(llen / 2u);
	if (count == 0u || count > 65536u) {
		CByondValue empty;
		ByondValue_Clear(&empty);
		Byond_CreateList(&empty);
		return empty;
	}
	CByondValue stack_in[128];
	CByondValue *in_vals = (llen <= 128u) ? stack_in : (CByondValue *)malloc((size_t)llen * sizeof(CByondValue));
	if (!in_vals) return ret_null_val();
	u4c rlen = llen;
	if (!Byond_ReadList(&v[0], in_vals, &rlen)) {
		if (in_vals != stack_in) free(in_vals);
		return ret_null_val();
	}
	count = (uint32_t)(rlen / 2u);
	uint32_t req_bytes = 12u + count * 8u;
	uint8_t stack_req[524];
	uint8_t *req = (req_bytes <= sizeof(stack_req)) ? stack_req : (uint8_t *)malloc(req_bytes);
	if (!req) {
		dec_ref_array(in_vals, rlen);
		if (in_vals != stack_in) free(in_vals);
		return ret_null_val();
	}
	wr_u32(req + 0, now_ds);
	wr_u32(req + 4, half_ds);
	wr_u32(req + 8, count);
	for (uint32_t i = 0; i < count; i++) {
		uint32_t cx = ByondValue_IsNum(&in_vals[i * 2u]) ? (uint32_t)ByondValue_GetNum(&in_vals[i * 2u]) : 0u;
		uint32_t cy = ByondValue_IsNum(&in_vals[i * 2u + 1u]) ? (uint32_t)ByondValue_GetNum(&in_vals[i * 2u + 1u]) : 0u;
		wr_u32(req + 12u + i * 8u, cx);
		wr_u32(req + 12u + i * 8u + 4u, cy);
	}
	dec_ref_array(in_vals, rlen);
	if (in_vals != stack_in) free(in_vals);

	uint8_t st = 0;
	uint8_t *body = NULL;
	uint32_t blen = 0;
	int ok = sidecar_rpc(OW_OP_SIM_HEAT_BATCH, req, req_bytes, &st, &body, &blen);
	if (req != stack_req) free(req);
	if (!ok || st != OW_STATUS_OK || !body || blen < count * 4u) {
		sidecar_reply_free(body);
		return ret_null_val();
	}
	CByondValue stack_out[64];
	CByondValue *out_vals = (count <= 64u) ? stack_out : (CByondValue *)malloc((size_t)count * sizeof(CByondValue));
	if (!out_vals) {
		sidecar_reply_free(body);
		return ret_null_val();
	}
	for (uint32_t i = 0; i < count; i++) {
		ByondValue_Clear(&out_vals[i]);
		ByondValue_SetNum(&out_vals[i], (float)rd_u32(body + i * 4u));
	}
	sidecar_reply_free(body);
	CByondValue res;
	ByondValue_Clear(&res);
	if (!Byond_CreateListLen(&res, count) || !Byond_WriteList(&res, out_vals, count)) {
		if (out_vals != stack_out) free(out_vals);
		return ret_null_val();
	}
	if (out_vals != stack_out) free(out_vals);
	return res;
}

/* Batched warm: triples_list = list(cx0, cy0, amt_milli0, ...), warms all squares in 1 RPC. */
OW_EXPORT CByondValue sim_warm_batch(u4c n, CByondValue v[]) {
	if (!g_conn.alive || n < 3 || !ByondValue_IsList(&v[0])) return ret_num_val(0.0f);
	uint32_t now_ds = arg_to_u32(n, v, 1);
	uint32_t half_ds = arg_to_u32(n, v, 2);
	u4c llen = 0;
	(void)Byond_ReadList(&v[0], NULL, &llen);
	uint32_t count = (uint32_t)(llen / 3u);
	if (count == 0u || count > 65536u) return ret_num_val(1.0f);
	CByondValue stack_in[192];
	CByondValue *in_vals = (llen <= 192u) ? stack_in : (CByondValue *)malloc((size_t)llen * sizeof(CByondValue));
	if (!in_vals) return ret_num_val(0.0f);
	u4c rlen = llen;
	if (!Byond_ReadList(&v[0], in_vals, &rlen)) {
		if (in_vals != stack_in) free(in_vals);
		return ret_num_val(0.0f);
	}
	count = (uint32_t)(rlen / 3u);
	uint32_t req_bytes = 12u + count * 12u;
	uint8_t stack_req[780];
	uint8_t *req = (req_bytes <= sizeof(stack_req)) ? stack_req : (uint8_t *)malloc(req_bytes);
	if (!req) {
		dec_ref_array(in_vals, rlen);
		if (in_vals != stack_in) free(in_vals);
		return ret_num_val(0.0f);
	}
	wr_u32(req + 0, now_ds);
	wr_u32(req + 4, half_ds);
	wr_u32(req + 8, count);
	for (uint32_t i = 0; i < count; i++) {
		uint32_t cx = ByondValue_IsNum(&in_vals[i * 3u]) ? (uint32_t)ByondValue_GetNum(&in_vals[i * 3u]) : 0u;
		uint32_t cy = ByondValue_IsNum(&in_vals[i * 3u + 1u]) ? (uint32_t)ByondValue_GetNum(&in_vals[i * 3u + 1u]) : 0u;
		uint32_t amt = ByondValue_IsNum(&in_vals[i * 3u + 2u]) ? (uint32_t)ByondValue_GetNum(&in_vals[i * 3u + 2u]) : 0u;
		wr_u32(req + 12u + i * 12u, cx);
		wr_u32(req + 12u + i * 12u + 4u, cy);
		wr_u32(req + 12u + i * 12u + 8u, amt);
	}
	dec_ref_array(in_vals, rlen);
	if (in_vals != stack_in) free(in_vals);

	uint8_t st = 0;
	uint8_t *body = NULL;
	uint32_t blen = 0;
	int ok = sidecar_rpc(OW_OP_SIM_WARM_BATCH, req, req_bytes, &st, &body, &blen);
	if (req != stack_req) free(req);
	sidecar_reply_free(body);
	return ret_num_val((ok && st == OW_STATUS_OK) ? 1.0f : 0.0f);
}

/* Batched call_from_afar horde pull on 64-bit dead_moved deltas: 1 RPC instead of up to 1,872 RPCs per gunshot. */
OW_EXPORT CByondValue sim_horde_pull_deltas(u4c n, CByondValue v[]) {
	if (!g_conn.alive || n < 6 || !ByondValue_IsList(&v[5])) return ret_num_val(0.0f);
	uint32_t center_x = arg_to_u32(n, v, 0);
	uint32_t center_y = arg_to_u32(n, v, 1);
	uint32_t rings = arg_to_u32(n, v, 2);
	uint32_t share_milli = arg_to_u32(n, v, 3);
	uint32_t rng_seed = arg_to_u32(n, v, 4);
	u4c llen = 0;
	(void)Byond_ReadList(&v[5], NULL, &llen);
	uint32_t count = (uint32_t)(llen / 3u);
	if (count == 0u || count > 8192u) return ret_num_val(0.0f);
	CByondValue stack_in[192];
	CByondValue *in_vals = (llen <= 192u) ? stack_in : (CByondValue *)malloc((size_t)llen * sizeof(CByondValue));
	if (!in_vals) return ret_num_val(0.0f);
	u4c rlen = llen;
	if (!Byond_ReadList(&v[5], in_vals, &rlen)) {
		if (in_vals != stack_in) free(in_vals);
		return ret_num_val(0.0f);
	}
	count = (uint32_t)(rlen / 3u);
	uint32_t req_bytes = 24u + count * 12u;
	uint8_t stack_req[792];
	uint8_t *req = (req_bytes <= sizeof(stack_req)) ? stack_req : (uint8_t *)malloc(req_bytes);
	if (!req) {
		dec_ref_array(in_vals, rlen);
		if (in_vals != stack_in) free(in_vals);
		return ret_num_val(0.0f);
	}
	wr_u32(req + 0, center_x);
	wr_u32(req + 4, center_y);
	wr_u32(req + 8, rings);
	wr_u32(req + 12, share_milli);
	wr_u32(req + 16, rng_seed);
	wr_u32(req + 20, count);
	for (uint32_t i = 0; i < count; i++) {
		uint32_t cx = ByondValue_IsNum(&in_vals[i * 3u]) ? (uint32_t)ByondValue_GetNum(&in_vals[i * 3u]) : 0u;
		uint32_t cy = ByondValue_IsNum(&in_vals[i * 3u + 1u]) ? (uint32_t)ByondValue_GetNum(&in_vals[i * 3u + 1u]) : 0u;
		uint32_t base_c = ByondValue_IsNum(&in_vals[i * 3u + 2u]) ? (uint32_t)ByondValue_GetNum(&in_vals[i * 3u + 2u]) : 0u;
		wr_u32(req + 24u + i * 12u, cx);
		wr_u32(req + 24u + i * 12u + 4u, cy);
		wr_u32(req + 24u + i * 12u + 8u, base_c);
	}
	dec_ref_array(in_vals, rlen);
	if (in_vals != stack_in) free(in_vals);

	uint8_t st = 0;
	uint8_t *body = NULL;
	uint32_t blen = 0;
	int ok = sidecar_rpc(OW_OP_SIM_HORDE_PULL_DELTAS, req, req_bytes, &st, &body, &blen);
	if (req != stack_req) free(req);
	float val = (ok && st == OW_STATUS_OK && body && blen >= 4u) ? (float)rd_u32(body) : 0.0f;
	sidecar_reply_free(body);
	return ret_num_val(val);
}

#else /* Standalone 32-bit offline test driver verifying shim <-> 64-bit sidecar IPC */

static uint64_t shim_now_us(void) {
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

int main(int argc, char **argv) {
	if (argc < 4) {
		fprintf(stderr, "usage: %s <helper_exe> <tmp_dir> <knox_spk>\n", argv[0]);
		return 2;
	}
	VaPressure vp;
	measure_va_pressure(&vp);
	printf("VA_32BIT used=%.1fMB free=%.1fMB below2g=%.1fMB above2g=%.1fMB frags=%u\n",
		vp.used_mb, vp.free_mb, vp.largest_free_below_2g_mb, vp.largest_free_above_2g_mb, (unsigned)vp.free_fragments);
	if (vp.free_mb < 100.0) {
		fprintf(stderr, "FAIL: unexpected VA telemetry\n");
		return 1;
	}
	char resp[512];
	if (!sidecar_open_world(argv[2], 19968u, 16128u, 777u, argv[3], argv[1], resp, sizeof(resp))) {
		fprintf(stderr, "FAIL: sidecar_open_world: %s\n", resp);
		return 1;
	}
	printf("OPEN_RESP %s (sapphire_proc=%d identity=%s)\n", resp, g_conn.used_sapphire_proc, g_conn.identity);

	/* 1. Large >256 KB, 1.5 MiB & 4.0 MiB exact square round-trip over 32-bit zero-copy scatter IPC */
	const uint32_t test_sizes[3] = { 320u * 1024u, 1536u * 1024u, OW_MAX_SQUARE_BYTES };
	uint64_t t_ipc0 = shim_now_us();
	for (int si = 0; si < 3; si++) {
		uint32_t jlen = test_sizes[si];
		char *big = (char *)malloc(jlen + 1u);
		if (!big) { fprintf(stderr, "FAIL: oom\n"); return 1; }
		const char *chunk = "{\"t\":\"/turf/floor/wood\",\"m\":[{\"t\":\"/obj/structure/closet/cabinet\",\"v\":{\"name\":\"dense_loot\"}}]},";
		size_t clen = strlen(chunk);
		size_t pos = 0;
		big[pos++] = '{';
		while (pos + clen + 8u < jlen) {
			memcpy(big + pos, chunk, clen);
			big[pos + 12] = (char)('a' + ((pos / clen) % 26u));
			pos += clen;
		}
		while (pos + 1u < jlen) big[pos++] = ' ';
		big[pos++] = '}';
		big[pos] = '\0';

		uint8_t pfx[8]; wr_u32(pfx, 620u + (uint32_t)si); wr_u32(pfx + 4, 500u);
		uint8_t st = 0; uint8_t *body = NULL; uint32_t blen = 0;
		if (!sidecar_rpc2(OW_OP_PUT_SQUARE, pfx, 8u, big, jlen, &st, &body, &blen) || st != OW_STATUS_OK) {
			fprintf(stderr, "FAIL: large put_square len=%u\n", jlen);
			sidecar_reply_free(body); free(big);
			return 1;
		}
		sidecar_reply_free(body);
		if (!sidecar_rpc(OW_OP_GET_SQUARE, pfx, 8u, &st, &body, &blen) || st != OW_STATUS_OK || blen != jlen || memcmp(body, big, jlen) != 0) {
			fprintf(stderr, "FAIL: large get_square mismatch len=%u got=%u\n", jlen, blen);
			sidecar_reply_free(body); free(big);
			return 1;
		}
		sidecar_reply_free(body);
		free(big);
	}
	uint64_t t_ipc_us = shim_now_us() - t_ipc0;

	/* 1b. Pre-send oversized frame rejection must fail cleanly without killing or desyncing the sidecar */
	{
		uint8_t pfx[8]; wr_u32(pfx, 1u); wr_u32(pfx + 4, 1u);
		uint8_t st_o = 0; uint8_t *body_o = NULL; uint32_t blen_o = 0;
		if (sidecar_rpc2(OW_OP_PUT_SQUARE, pfx, 8u, pfx, OW_MAX_FRAME_BYTES, &st_o, &body_o, &blen_o) != 0 || !g_conn.alive) {
			fprintf(stderr, "FAIL: oversized frame pre-send rejection did not preserve live connection\n");
			sidecar_reply_free(body_o);
			return 1;
		}
		/* Sidecar must still answer PING immediately after rejected oversized call */
		if (!sidecar_rpc(OW_OP_PING, NULL, 0u, &st_o, &body_o, &blen_o) || st_o != OW_STATUS_OK) {
			fprintf(stderr, "FAIL: sidecar unhealthy after oversized rejection\n");
			sidecar_reply_free(body_o);
			return 1;
		}
		sidecar_reply_free(body_o);
	}

	/* 2. Churn + atomic WAL compaction over IPC */
	uint8_t st = 0; uint8_t *body = NULL; uint32_t blen = 0;
	for (uint32_t pass = 0; pass < 3u; pass++) {
		for (uint32_t i = 0; i < 120u; i++) {
			char jbuf[160];
			int n = snprintf(jbuf, sizeof(jbuf), "{\"v\":1,\"tiles\":{\"%u\":{\"t\":\"/turf/floor/wood\",\"pass\":%u}}}", i + 1u, pass);
			uint8_t pfx[8]; wr_u32(pfx, 10u + i); wr_u32(pfx + 4, 10u);
			if (!sidecar_rpc2(OW_OP_PUT_SQUARE, pfx, 8u, jbuf, (uint32_t)n, &st, &body, &blen) || st != OW_STATUS_OK) {
				fprintf(stderr, "FAIL: ipc churn put\n");
				sidecar_reply_free(body);
				return 1;
			}
			sidecar_reply_free(body);
		}
	}
	for (uint32_t i = 100u; i < 120u; i++) {
		uint8_t pfx[8]; wr_u32(pfx, 10u + i); wr_u32(pfx + 4, 10u);
		if (!sidecar_rpc(OW_OP_DEL_SQUARE, pfx, 8u, &st, &body, &blen) || st != OW_STATUS_OK) {
			fprintf(stderr, "FAIL: ipc del\n");
			sidecar_reply_free(body);
			return 1;
		}
		sidecar_reply_free(body);
	}
	if (!sidecar_rpc(OW_OP_COMPACT, NULL, 0u, &st, &body, &blen) || st != OW_STATUS_OK || !strstr((const char *)body, "\"ok\":1")) {
		fprintf(stderr, "FAIL: ipc compact resp=%s\n", body ? (const char *)body : "(null)");
		sidecar_reply_free(body);
		return 1;
	}
	printf("IPC_COMPACT %s\n", (const char *)body);
	sidecar_reply_free(body);

	/* Verify post-compaction read integrity of 1.5 MiB square! */
	{
		uint8_t greq[8]; wr_u32(greq, 621u); wr_u32(greq + 4, 500u);
		if (!sidecar_rpc(OW_OP_GET_SQUARE, greq, 8u, &st, &body, &blen) || st != OW_STATUS_OK || blen != 1536u * 1024u) {
			fprintf(stderr, "FAIL: post-compact 1.5MiB get mismatch st=%u len=%u\n", (unsigned)st, (unsigned)blen);
			sidecar_reply_free(body);
			return 1;
		}
		sidecar_reply_free(body);
	}

	/* 3. Signed dead_moved delta + dump/load + heat decay + batch sim + come_back over IPC */
	{
		uint8_t req[12]; wr_u32(req, 50u); wr_u32(req + 4, 60u); wr_u32(req + 8, (uint32_t)(-20));
		if (!sidecar_rpc(OW_OP_SIM_ADD_DEAD_DELTA, req, 12u, &st, &body, &blen) || st != OW_STATUS_OK || rd_i32(body) != -20) {
			fprintf(stderr, "FAIL: ipc add_dead_delta\n");
			sidecar_reply_free(body);
			return 1;
		}
		sidecar_reply_free(body);
		if (!sidecar_rpc(OW_OP_SIM_DEAD_DELTAS_DUMP, NULL, 0u, &st, &body, &blen) || st != OW_STATUS_OK || !strstr((const char *)body, "\"50,60\":-20")) {
			fprintf(stderr, "FAIL: ipc dead_deltas_dump=%s\n", body ? (const char *)body : "(null)");
			sidecar_reply_free(body);
			return 1;
		}
		/* Copy out of inline reply buffer before next RPC overwrites g_reply_inline. */
		uint32_t dlen = blen;
		char *dumped = (char *)malloc((size_t)dlen + 1u);
		if (!dumped) return 1;
		memcpy(dumped, body, (size_t)dlen + 1u);
		sidecar_reply_free(body);
		if (!sidecar_rpc(OW_OP_SIM_DEAD_DELTAS_LOAD, dumped, dlen, &st, &body, &blen) || st != OW_STATUS_OK) {
			fprintf(stderr, "FAIL: ipc dead_deltas_load\n");
			free(dumped); sidecar_reply_free(body);
			return 1;
		}
		free(dumped); sidecar_reply_free(body);

		uint8_t cb[16]; wr_u32(cb, 1000u); wr_u32(cb + 4, 6000u); wr_u32(cb + 8, 250u); wr_u32(cb + 12, 42u);
		if (!sidecar_rpc2(OW_OP_SIM_DEAD_COME_BACK, cb, 16u, "", 0u, &st, &body, &blen) || st != OW_STATUS_OK || rd_u32(body) != 5u) {
			fprintf(stderr, "FAIL: ipc come_back=%u\n", body ? (unsigned)rd_u32(body) : 0u);
			sidecar_reply_free(body);
			return 1;
		}
		sidecar_reply_free(body);

		uint8_t wreq[20]; wr_u32(wreq, 31u); wr_u32(wreq + 4, 31u); wr_u32(wreq + 8, 400000u); wr_u32(wreq + 12, 1000u); wr_u32(wreq + 16, 6000u);
		if (!sidecar_rpc(OW_OP_SIM_WARM, wreq, 20u, &st, &body, &blen) || st != OW_STATUS_OK || rd_u32(body) != 400000u) {
			fprintf(stderr, "FAIL: ipc warm\n");
			sidecar_reply_free(body);
			return 1;
		}
		sidecar_reply_free(body);
		uint8_t hg[16]; wr_u32(hg, 31u); wr_u32(hg + 4, 31u); wr_u32(hg + 8, 7000u); wr_u32(hg + 12, 6000u);
		if (!sidecar_rpc(OW_OP_SIM_HEAT_GET, hg, 16u, &st, &body, &blen) || st != OW_STATUS_OK || rd_u32(body) < 199500u || rd_u32(body) > 200500u) {
			fprintf(stderr, "FAIL: ipc heat_get=%u\n", body ? (unsigned)rd_u32(body) : 0u);
			sidecar_reply_free(body);
			return 1;
		}
		sidecar_reply_free(body);
		uint8_t hd[12]; wr_u32(hd, 7000u); wr_u32(hd + 4, 6000u); wr_u32(hd + 8, 1000u);
		if (!sidecar_rpc(OW_OP_SIM_HEAT_DECAY_ALL, hd, 12u, &st, &body, &blen) || st != OW_STATUS_OK || rd_u32(body) != 1u) {
			fprintf(stderr, "FAIL: ipc heat_decay_all=%u\n", body ? (unsigned)rd_u32(body) : 0u);
			sidecar_reply_free(body);
			return 1;
		}
		sidecar_reply_free(body);
		uint8_t hq[20]; wr_u32(hq, 31u); wr_u32(hq + 4, 31u); wr_u32(hq + 8, 6u); wr_u32(hq + 12, 7000u); wr_u32(hq + 16, 6000u);
		if (!sidecar_rpc(OW_OP_SIM_HOTTEST, hq, 20u, &st, &body, &blen) || st != OW_STATUS_OK || blen < 12u || rd_u32(body) != 31u || rd_u32(body + 4) != 31u) {
			fprintf(stderr, "FAIL: ipc hottest\n");
			sidecar_reply_free(body);
			return 1;
		}
		sidecar_reply_free(body);
		/* 3b. Protocol rev 3 batched warm + heat + delta horde pull */
		uint8_t wb[12u + 2u * 12u];
		wr_u32(wb + 0, 7000u); wr_u32(wb + 4, 6000u); wr_u32(wb + 8, 2u);
		wr_u32(wb + 12, 32u); wr_u32(wb + 16, 32u); wr_u32(wb + 20, 80000u);
		wr_u32(wb + 24, 33u); wr_u32(wb + 28, 33u); wr_u32(wb + 32, 40000u);
		if (!sidecar_rpc(OW_OP_SIM_WARM_BATCH, wb, sizeof(wb), &st, &body, &blen) || st != OW_STATUS_OK) {
			fprintf(stderr, "FAIL: ipc warm_batch\n"); sidecar_reply_free(body); return 1;
		}
		sidecar_reply_free(body);
		uint8_t hb[12u + 3u * 8u];
		wr_u32(hb + 0, 7000u); wr_u32(hb + 4, 6000u); wr_u32(hb + 8, 3u);
		wr_u32(hb + 12, 32u); wr_u32(hb + 16, 32u);
		wr_u32(hb + 20, 33u); wr_u32(hb + 24, 33u);
		wr_u32(hb + 28, 99u); wr_u32(hb + 32, 99u);
		if (!sidecar_rpc(OW_OP_SIM_HEAT_BATCH, hb, sizeof(hb), &st, &body, &blen) || st != OW_STATUS_OK || blen != 12u
			|| rd_u32(body + 0) != 80000u || rd_u32(body + 4) != 40000u || rd_u32(body + 8) != 0u) {
			fprintf(stderr, "FAIL: ipc heat_batch\n"); sidecar_reply_free(body); return 1;
		}
		sidecar_reply_free(body);
		uint8_t hpd[24u + 12u];
		wr_u32(hpd + 0, 120u); wr_u32(hpd + 4, 120u); wr_u32(hpd + 8, 2u); wr_u32(hpd + 12, 300u); wr_u32(hpd + 16, 12345u); wr_u32(hpd + 20, 1u);
		wr_u32(hpd + 24, 121u); wr_u32(hpd + 28, 120u); wr_u32(hpd + 32, 20u);
		if (!sidecar_rpc(OW_OP_SIM_HORDE_PULL_DELTAS, hpd, sizeof(hpd), &st, &body, &blen) || st != OW_STATUS_OK || rd_u32(body) != 6u) {
			fprintf(stderr, "FAIL: ipc horde_pull_deltas=%u\n", body ? (unsigned)rd_u32(body) : 0u); sidecar_reply_free(body); return 1;
		}
		sidecar_reply_free(body);

		uint8_t ds[12]; wr_u32(ds, 100u); wr_u32(ds + 4, 100u); wr_u32(ds + 8, 40u);
		if (!sidecar_rpc(OW_OP_SIM_SET_DEAD, ds, 12u, &st, &body, &blen) || st != OW_STATUS_OK) { fprintf(stderr, "FAIL: ipc set_dead\n"); sidecar_reply_free(body); return 1; }
		sidecar_reply_free(body);
		uint8_t dr[16]; wr_u32(dr, 95u); wr_u32(dr + 4, 95u); wr_u32(dr + 8, 105u); wr_u32(dr + 12, 105u);
		if (!sidecar_rpc(OW_OP_SIM_DEAD_SUM_RECT, dr, 16u, &st, &body, &blen) || st != OW_STATUS_OK || rd_u32(body) != 40u) {
			fprintf(stderr, "FAIL: ipc dead_sum_rect\n"); sidecar_reply_free(body); return 1;
		}
		sidecar_reply_free(body);
		uint8_t hp[16]; wr_u32(hp, 98u); wr_u32(hp + 4, 100u); wr_u32(hp + 8, 4u); wr_u32(hp + 12, 300u);
		if (!sidecar_rpc(OW_OP_SIM_HORDE_PULL, hp, 16u, &st, &body, &blen) || st != OW_STATUS_OK || rd_u32(body) == 0u) {
			fprintf(stderr, "FAIL: ipc horde_pull\n"); sidecar_reply_free(body); return 1;
		}
		sidecar_reply_free(body);
	}

	/* 4. Query Knox County PZMC SPK square & multi-layer metadata over 32-bit <-> 64-bit IPC */
	uint8_t sreq[8]; wr_u32(sreq, 35u * 8u + 1u); wr_u32(sreq + 4, 31u * 8u + 1u);
	if (!sidecar_rpc(OW_OP_SPK_SQUARE, sreq, 8u, &st, &body, &blen) || st != OW_STATUS_OK || blen != 1024u) {
		fprintf(stderr, "FAIL: spk_square st=%u len=%u\n", (unsigned)st, (unsigned)blen);
		sidecar_reply_free(body);
		return 1;
	}
	sidecar_reply_free(body);
	if (!sidecar_rpc(OW_OP_SPK_SQUARE_META, sreq, 8u, &st, &body, &blen) || st != OW_STATUS_OK
		|| !strstr((const char *)body, "\"t\":\"") || !strstr((const char *)body, "\"r\":\"") || !strstr((const char *)body, "\"p\":[")) {
		fprintf(stderr, "FAIL: spk_square_meta st=%u body=%.120s\n", (unsigned)st, body ? (const char *)body : "(null)");
		sidecar_reply_free(body);
		return 1;
	}
	sidecar_reply_free(body);

	if (!sidecar_rpc(OW_OP_STATS, NULL, 0u, &st, &body, &blen) || st != OW_STATUS_OK || !strstr((const char *)body, "\"compactions\":1")) {
		fprintf(stderr, "FAIL: world_stats=%s\n", body ? (const char *)body : "(null)");
		sidecar_reply_free(body);
		return 1;
	}
	printf("IPC_STATS %s\n", (const char *)body);
	sidecar_reply_free(body);

	sidecar_stop();
	printf("PASS 32-bit shim <-> 64-bit Sapphire sidecar IPC verified! (320KB+1.5MB+4MB round-trip=%lluus)\n", (unsigned long long)t_ipc_us);
	return 0;
}

#endif
