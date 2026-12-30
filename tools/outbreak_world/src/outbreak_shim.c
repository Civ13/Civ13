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
extern bool  Byond_ReadListIndex(const CByondValue *loc, const CByondValue *idx, CByondValue *result);
extern bool  Byond_WriteListIndex(const CByondValue *loc, const CByondValue *idx, const CByondValue *val);
extern bool  Byond_Length(const CByondValue *src, CByondValue *result);
extern void  ByondValue_Clear(CByondValue *v);
extern ByondValueType ByondValue_Type(const CByondValue *v);
extern bool  ByondValue_IsNull(const CByondValue *v);
extern bool  ByondValue_IsNum(const CByondValue *v);
extern bool  ByondValue_IsStr(const CByondValue *v);
extern bool  ByondValue_IsList(const CByondValue *v);
extern bool  ByondValue_IsTrue(const CByondValue *v);
extern bool  ByondValue_IsType(const CByondValue *src, const char *typestr);
extern float ByondValue_GetNum(const CByondValue *v);
extern u4c   ByondValue_GetRef(const CByondValue *v);
extern void  ByondValue_SetNum(CByondValue *v, float f);
extern void  ByondValue_SetStr(CByondValue *v, const char *str);
extern void  ByondValue_SetStrId(CByondValue *v, u4c strid);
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

static uint16_t rd_u16(const uint8_t *p) {
	return (uint16_t)p[0] | ((uint16_t)p[1] << 8);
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

static uint32_t val_to_u32(const CByondValue *val) {
	if (!val || !ByondValue_IsNum(val)) return 0u;
	double f = (double)ByondValue_GetNum(val);
	if (!(f >= 0.0)) return 0u; /* catches NaN and negatives */
	if (f >= 4294967295.0) return 0xffffffffu;
	return (uint32_t)f;
}

static int32_t val_to_i32(const CByondValue *val) {
	if (!val || !ByondValue_IsNum(val)) return 0;
	double f = (double)ByondValue_GetNum(val);
	if (!(f == f)) return 0; /* catches NaN */
	if (f >= 2147483647.0) return 2147483647;
	if (f <= -2147483648.0) return (-2147483647 - 1);
	return (int32_t)f;
}

static uint32_t arg_to_u32(u4c n, CByondValue v[], u4c idx) {
	return (idx < n) ? val_to_u32(&v[idx]) : 0u;
}

static int32_t arg_to_i32(u4c n, CByondValue v[], u4c idx) {
	return (idx < n) ? val_to_i32(&v[idx]) : 0;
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
		"{\"abi\":\"%s\",\"protocol_rev\":%u,\"features\":[\"compact\",\"sim_v2\",\"pzmc\",\"batch_sim\",\"byond_bridge\",\"bulk_v4\",\"sim_v5\"],\"max_payload_bytes\":%u,\"byond_major\":%lu,\"byond_build\":%lu,\"arch\":\"%s\",\"sapphire_proc_ok\":%d,\"job_status\":%u,\"sidecar_alive\":%d,\"sidecar_identity\":\"%s\"}",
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
			nlen = snprintf(nbuf, sizeof(nbuf), "%.8g", (double)f);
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
	int failed = 0;
	for (uint32_t i = 0; i < pairs; i++) {
		char kbuf[128];
		size_t klen = 0;
		char *ks = val_to_cstr_fast(&items[i * 2u], kbuf, sizeof(kbuf), &klen);
		if (!ks || klen == 0) {
			if (ks && ks != kbuf) free(ks);
			failed = 1;
			break;
		}
		u4c strid = Byond_GetStrId(ks);
		uint8_t skip_fresh = (strcmp(ks, "flooring_override") == 0 || strcmp(ks, "deadicon_state") == 0) ? 1u : 0u;
		if (ks != kbuf) free(ks);
		if (strid == 0xffffu) {
			if (skip_fresh) continue;
			failed = 1;
			break;
		}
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
				if (!d->str_val) {
					if (vs != vbuf) free(vs);
					failed = 1;
					break;
				}
				memcpy(d->str_val, vs, vlen + 1u);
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
	if (failed) {
		if (defs) {
			for (uint32_t j = 0; j < out_cnt; j++) free(defs[j].str_val);
			free(defs);
		}
		return ret_num_val(0.0f);
	}
	free_turf_schema(&g_turf_schemas[sid]);
	g_turf_schemas[sid].fields = defs;
	g_turf_schemas[sid].count = out_cnt;
	g_turf_schemas[sid].used = 1;
	return ret_num_val(1.0f);
}

static int turf_dirty_check(const CByondValue *turf, uint32_t sid) {
	if (sid == 0u || sid >= OW_MAX_TURF_SCHEMAS || !g_turf_schemas[sid].used) return 1;
	const TurfSchema *ts = &g_turf_schemas[sid];
	for (uint32_t i = 0; i < ts->count; i++) {
		const TurfFieldDef *f = &ts->fields[i];
		if (f->skip_fresh) continue;
		CByondValue cur;
		ByondValue_Clear(&cur);
		if (!Byond_ReadVarByStrId(turf, f->strid, &cur)) {
			return 1;
		}
		if (ByondValue_IsNull(&cur)) {
			if (f->kind != TFD_NULL) return 1;
			continue;
		}
		if (ByondValue_IsNum(&cur)) {
			float fv = ByondValue_GetNum(&cur);
			if (f->kind != TFD_NUM || fv != f->num_val) return 1;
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
			if (dirty) return 1;
			continue;
		}
		if (ByondValue_IsList(&cur)) {
			u4c llen = 0;
			(void)Byond_ReadList(&cur, NULL, &llen);
			ByondValue_DecRef(&cur);
			/* Matches ground_turf_changes: empty lists are ignored; non-empty lists fall through to full check. */
			if (llen > 0) return 1;
			continue;
		}
		/* Datums / paths / icons / refs are always ignored by ground_turf_changes(). */
		ByondValue_DecRef(&cur);
	}
	return 0;
}

/* Returns 0 when turf T has zero non-fresh changed saved fields under schema_id, 1 if any changed or schema missing. */
OW_EXPORT CByondValue turf_dirty(u4c n, CByondValue v[]) {
	if (n < 2) return ret_num_val(1.0f);
	return ret_num_val(turf_dirty_check(&v[0], arg_to_u32(n, v, 1)) ? 1.0f : 0.0f);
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
		uint32_t cx = val_to_u32(&in_vals[i * 2u]);
		uint32_t cy = val_to_u32(&in_vals[i * 2u + 1u]);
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
	if (!Byond_CreateListLen(&res, count)) {
		if (out_vals != stack_out) free(out_vals);
		return ret_null_val();
	}
	if (!Byond_WriteList(&res, out_vals, count)) {
		ByondValue_DecRef(&res);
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
		uint32_t cx = val_to_u32(&in_vals[i * 3u]);
		uint32_t cy = val_to_u32(&in_vals[i * 3u + 1u]);
		uint32_t amt = val_to_u32(&in_vals[i * 3u + 2u]);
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
		uint32_t cx = val_to_u32(&in_vals[i * 3u]);
		uint32_t cy = val_to_u32(&in_vals[i * 3u + 1u]);
		uint32_t base_c = val_to_u32(&in_vals[i * 3u + 2u]);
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

/* ---------- Protocol Rev 4 Bulk Bridge (Zero-String-Table C Fingerprinting, Scans, & Decoders) ---------- */

typedef struct {
	int ready;
	u4c type;
	u4c loc;
	u4c contents;
	u4c ground_mark;
	u4c lighting_overlay;
	u4c gc_destroyed;
	u4c flooring;
	u4c initial_flooring;
	u4c flooring_stripped;
	u4c flooring_override;
	u4c set_update_icon;
	u4c decals;
	u4c weather_snow;
	u4c broken;
	u4c burnt;
	u4c radiation;
	u4c ground_stock;
	u4c ground_opened;
	u4c ground_unstocked;
	u4c reagents;
	u4c fitted_lock;
	u4c door_lock;
	u4c seasonal_construction_index;
	u4c corpse_decay_record;
	u4c magic_repo_id;
	u4c name;
} BridgeStrIds;

static BridgeStrIds g_strids;

static int init_bridge_strids(void) {
	if (g_strids.ready) return 1;
	g_strids.type = Byond_GetStrId("type");
	g_strids.loc = Byond_GetStrId("loc");
	g_strids.contents = Byond_GetStrId("contents");
	g_strids.ground_mark = Byond_GetStrId("ground_mark");
	g_strids.lighting_overlay = Byond_GetStrId("lighting_overlay");
	g_strids.gc_destroyed = Byond_GetStrId("gc_destroyed");
	g_strids.flooring = Byond_GetStrId("flooring");
	g_strids.initial_flooring = Byond_GetStrId("initial_flooring");
	g_strids.flooring_stripped = Byond_GetStrId("flooring_stripped");
	g_strids.flooring_override = Byond_GetStrId("flooring_override");
	g_strids.set_update_icon = Byond_GetStrId("set_update_icon");
	g_strids.decals = Byond_GetStrId("decals");
	g_strids.weather_snow = Byond_GetStrId("weather_snow");
	g_strids.broken = Byond_GetStrId("broken");
	g_strids.burnt = Byond_GetStrId("burnt");
	g_strids.radiation = Byond_GetStrId("radiation");
	g_strids.ground_stock = Byond_GetStrId("ground_stock");
	g_strids.ground_opened = Byond_GetStrId("ground_opened");
	g_strids.ground_unstocked = Byond_GetStrId("ground_unstocked");
	g_strids.reagents = Byond_GetStrId("reagents");
	g_strids.fitted_lock = Byond_GetStrId("fitted_lock");
	g_strids.door_lock = Byond_GetStrId("door_lock");
	g_strids.seasonal_construction_index = Byond_GetStrId("seasonal_construction_index");
	g_strids.corpse_decay_record = Byond_GetStrId("corpse_decay_record");
	g_strids.magic_repo_id = Byond_GetStrId("magic_repo_id");
	g_strids.name = Byond_GetStrId("name");
	if (g_strids.type == 0xffffu
		|| g_strids.loc == 0xffffu
		|| g_strids.contents == 0xffffu
		|| g_strids.ground_mark == 0xffffu
		|| g_strids.lighting_overlay == 0xffffu
		|| g_strids.flooring == 0xffffu
		|| g_strids.initial_flooring == 0xffffu
		|| g_strids.flooring_stripped == 0xffffu
		|| g_strids.ground_stock == 0xffffu
		|| g_strids.ground_opened == 0xffffu
		|| g_strids.ground_unstocked == 0xffffu) {
		return 0;
	}
	g_strids.ready = 1;
	return 1;
}

static uint64_t byond_ref_key(const CByondValue *val) {
	if (!val || ByondValue_IsNull(val) || ByondValue_IsNum(val)) return 0ULL;
	return (((uint64_t)ByondValue_Type(val) + 1ULL) << 32) | (uint64_t)ByondValue_GetRef(val);
}

/* Reuses an existing BYOND string-table ID (zero allocation, zero refcount increment) when present;
 * otherwise allocates via ByondValue_SetStr (*out_needs_decref = 1). */
static void set_str_reuse(CByondValue *out, const char *s, int *out_needs_decref) {
	ByondValue_Clear(out);
	const char *str = s ? s : "";
	u4c sid = Byond_GetStrId(str);
	if (sid != 0xffffu) {
		ByondValue_SetStrId(out, sid);
		if (out_needs_decref) *out_needs_decref = 0;
	} else {
		ByondValue_SetStr(out, str);
		if (out_needs_decref) *out_needs_decref = 1;
	}
}

typedef struct {
	uint64_t key;
	uint32_t val;
} RefMapEntry;

typedef struct {
	RefMapEntry *slots;
	uint32_t     mask;
	uint32_t     count;
	int          heap;
} RefMap;

static void refmap_init_empty(RefMap *m) {
	m->slots = NULL;
	m->mask = 0u;
	m->count = 0u;
	m->heap = 0;
}

static void refmap_free(RefMap *m) {
	if (m->heap && m->slots) free(m->slots);
	m->slots = NULL;
	m->mask = 0u;
	m->count = 0u;
	m->heap = 0;
}

static int refmap_alloc(RefMap *m, uint32_t need_entries, RefMapEntry *stack_buf, uint32_t stack_cap) {
	refmap_init_empty(m);
	uint32_t cap = 16u;
	uint32_t target = need_entries * 2u + 8u;
	while (cap < target && cap < (1u << 20)) cap <<= 1u;
	if (cap < target) return 0;
	if (stack_buf && cap <= stack_cap) {
		memset(stack_buf, 0, (size_t)cap * sizeof(RefMapEntry));
		m->slots = stack_buf;
		m->mask = cap - 1u;
		m->heap = 0;
		return 1;
	}
	RefMapEntry *p = (RefMapEntry *)calloc((size_t)cap, sizeof(RefMapEntry));
	if (!p) return 0;
	m->slots = p;
	m->mask = cap - 1u;
	m->heap = 1;
	return 1;
}

static void refmap_put(RefMap *m, uint64_t key, uint32_t val) {
	if (!m->slots || key == 0ULL) return;
	uint32_t idx = (uint32_t)((key ^ (key >> 32)) * 0x9e3779b1u) & m->mask;
	for (;;) {
		if (m->slots[idx].key == 0ULL) {
			m->slots[idx].key = key;
			m->slots[idx].val = val;
			m->count++;
			return;
		}
		if (m->slots[idx].key == key) {
			m->slots[idx].val = val;
			return;
		}
		idx = (idx + 1u) & m->mask;
	}
}

static int refmap_get(const RefMap *m, uint64_t key, uint32_t *out_val) {
	if (!m->slots || key == 0ULL) return 0;
	uint32_t idx = (uint32_t)((key ^ (key >> 32)) * 0x9e3779b1u) & m->mask;
	for (;;) {
		uint64_t k = m->slots[idx].key;
		if (k == 0ULL) return 0;
		if (k == key) {
			if (out_val) *out_val = m->slots[idx].val;
			return 1;
		}
		idx = (idx + 1u) & m->mask;
	}
}

static int refmap_has(const RefMap *m, uint64_t key) {
	return refmap_get(m, key, NULL);
}

/* Unpacks a DM assoc list (ref/type -> numeric u32) into a RefMap once per bulk call. */
static int refmap_load_num_map(RefMap *m, const CByondValue *list_val, RefMapEntry *stack_buf, uint32_t stack_cap) {
	refmap_init_empty(m);
	if (!list_val || !ByondValue_IsList(list_val)) return 1;
	u4c len = 0;
	(void)Byond_ReadListAssoc(list_val, NULL, &len);
	if (len == 0) return 1;
	CByondValue stack_items[128];
	CByondValue *items = (len <= 128u) ? stack_items : (CByondValue *)malloc((size_t)len * sizeof(CByondValue));
	if (!items) return 0;
	u4c rlen = len;
	if (!Byond_ReadListAssoc(list_val, items, &rlen)) {
		if (items != stack_items) free(items);
		return 0;
	}
	uint32_t pairs = (uint32_t)(rlen / 2u);
	if (!refmap_alloc(m, pairs, stack_buf, stack_cap)) {
		dec_ref_array(items, rlen);
		if (items != stack_items) free(items);
		return 0;
	}
	for (uint32_t i = 0; i < pairs; i++) {
		uint64_t k = byond_ref_key(&items[i * 2u]);
		if (k != 0ULL && ByondValue_IsNum(&items[i * 2u + 1u])) {
			refmap_put(m, k, val_to_u32(&items[i * 2u + 1u]));
		}
	}
	dec_ref_array(items, rlen);
	if (items != stack_items) free(items);
	return 1;
}

/* Unpacks a DM plain list OR assoc set (key -> truthy) into a RefMap once per bulk call. */
static int refmap_load_set(RefMap *m, const CByondValue *list_val, RefMapEntry *stack_buf, uint32_t stack_cap) {
	refmap_init_empty(m);
	if (!list_val || !ByondValue_IsList(list_val)) return 1;
	u4c len = 0;
	(void)Byond_ReadListAssoc(list_val, NULL, &len);
	if (len == 0) return 1;
	CByondValue stack_items[128];
	CByondValue *items = (len <= 128u) ? stack_items : (CByondValue *)malloc((size_t)len * sizeof(CByondValue));
	if (!items) return 0;
	u4c rlen = len;
	if (!Byond_ReadListAssoc(list_val, items, &rlen)) {
		if (items != stack_items) free(items);
		return 0;
	}
	uint32_t pairs = (uint32_t)(rlen / 2u);
	int is_assoc = 0;
	for (uint32_t i = 0; i < pairs; i++) {
		if (!ByondValue_IsNull(&items[i * 2u + 1u])) {
			is_assoc = 1;
			break;
		}
	}
	if (!refmap_alloc(m, pairs, stack_buf, stack_cap)) {
		dec_ref_array(items, rlen);
		if (items != stack_items) free(items);
		return 0;
	}
	for (uint32_t i = 0; i < pairs; i++) {
		if (is_assoc && !ByondValue_IsTrue(&items[i * 2u + 1u])) continue;
		uint64_t k = byond_ref_key(&items[i * 2u]);
		if (k != 0ULL) refmap_put(m, k, 1u);
	}
	dec_ref_array(items, rlen);
	if (items != stack_items) free(items);
	return 1;
}

/* Unpacks an assoc map keyed by "1".."max_idx" (or numeric 1..max_idx) with truthy values into mask_out[1..max_idx]. */
static int unpack_index_mask(const CByondValue *assoc_val, uint8_t *mask_out, uint32_t max_idx) {
	memset(mask_out, 0, (size_t)max_idx + 1u);
	if (!assoc_val || !ByondValue_IsList(assoc_val)) return 1;
	u4c len = 0;
	(void)Byond_ReadListAssoc(assoc_val, NULL, &len);
	if (len == 0) return 1;
	CByondValue stack_items[128];
	CByondValue *items = (len <= 128u) ? stack_items : (CByondValue *)malloc((size_t)len * sizeof(CByondValue));
	if (!items) return 0;
	u4c rlen = len;
	if (!Byond_ReadListAssoc(assoc_val, items, &rlen)) {
		if (items != stack_items) free(items);
		return 0;
	}
	uint32_t pairs = (uint32_t)(rlen / 2u);
	for (uint32_t i = 0; i < pairs; i++) {
		if (!ByondValue_IsTrue(&items[i * 2u + 1u])) continue;
		uint32_t idx = 0u;
		if (ByondValue_IsNum(&items[i * 2u])) {
			idx = val_to_u32(&items[i * 2u]);
		} else if (ByondValue_IsStr(&items[i * 2u])) {
			char kbuf[32];
			size_t klen = 0;
			char *ks = val_to_cstr_fast(&items[i * 2u], kbuf, sizeof(kbuf), &klen);
			if (ks && klen > 0 && ks[0] >= '1' && ks[0] <= '9') {
				char *ep = NULL;
				unsigned long v = strtoul(ks, &ep, 10);
				if (ep && *ep == '\0' && v <= (unsigned long)max_idx) {
					idx = (uint32_t)v;
				}
			}
			if (ks && ks != kbuf) free(ks);
		}
		if (idx >= 1u && idx <= max_idx) mask_out[idx] = 1u;
	}
	dec_ref_array(items, rlen);
	if (items != stack_items) free(items);
	return 1;
}

static int make_u32_byond_list(const uint32_t *arr, uint32_t count, CByondValue *out) {
	ByondValue_Clear(out);
	if (count == 0u) return Byond_CreateList(out) ? 1 : 0;
	if (!Byond_CreateListLen(out, count)) return 0;
	CByondValue stack_v[128];
	CByondValue *vals = (count <= 128u) ? stack_v : (CByondValue *)malloc((size_t)count * sizeof(CByondValue));
	if (!vals) {
		ByondValue_DecRef(out);
		ByondValue_Clear(out);
		return 0;
	}
	for (uint32_t i = 0; i < count; i++) {
		ByondValue_Clear(&vals[i]);
		ByondValue_SetNum(&vals[i], (float)arr[i]);
	}
	int ok = Byond_WriteList(out, vals, count) ? 1 : 0;
	if (vals != stack_v) free(vals);
	if (!ok) {
		ByondValue_DecRef(out);
		ByondValue_Clear(out);
		return 0;
	}
	return 1;
}

static int make_val_byond_list(const CByondValue *arr, uint32_t count, CByondValue *out) {
	ByondValue_Clear(out);
	if (count == 0u) return Byond_CreateList(out) ? 1 : 0;
	if (!Byond_CreateListLen(out, count)) return 0;
	if (!Byond_WriteList(out, arr, count)) {
		ByondValue_DecRef(out);
		ByondValue_Clear(out);
		return 0;
	}
	return 1;
}

/* Compiled per-/obj-type saved var schema for zero-string-table C tile fingerprinting. */
#define OW_MAX_OBJ_SCHEMAS 512u

typedef struct {
	int      used;
	u4c     *strids;
	uint32_t count;
} ObjSchema;

static ObjSchema g_obj_schemas[OW_MAX_OBJ_SCHEMAS];

/* Registers an /obj type's saved field names under schema_id (1..511). Fails closed (0) if any field strid is NONE. */
OW_EXPORT CByondValue register_obj_schema(u4c n, CByondValue v[]) {
	if (n < 2 || !ByondValue_IsList(&v[1])) return ret_num_val(0.0f);
	uint32_t sid = arg_to_u32(n, v, 0);
	if (sid == 0u || sid >= OW_MAX_OBJ_SCHEMAS) return ret_num_val(0.0f);
	u4c len = 0;
	(void)Byond_ReadList(&v[1], NULL, &len);
	CByondValue *items = (len > 0) ? (CByondValue *)malloc((size_t)len * sizeof(CByondValue)) : NULL;
	if (len > 0 && !items) return ret_num_val(0.0f);
	u4c rlen = len;
	if (len > 0 && !Byond_ReadList(&v[1], items, &rlen)) {
		free(items);
		return ret_num_val(0.0f);
	}
	u4c *strids = (rlen > 0) ? (u4c *)malloc((size_t)rlen * sizeof(u4c)) : NULL;
	if (rlen > 0 && !strids) {
		if (items) { dec_ref_array(items, rlen); free(items); }
		return ret_num_val(0.0f);
	}
	int failed = 0;
	for (u4c i = 0; i < rlen; i++) {
		char kbuf[128];
		size_t klen = 0;
		char *ks = val_to_cstr_fast(&items[i], kbuf, sizeof(kbuf), &klen);
		if (!ks || klen == 0) {
			if (ks && ks != kbuf) free(ks);
			failed = 1;
			break;
		}
		u4c stid = Byond_GetStrId(ks);
		if (ks != kbuf) free(ks);
		if (stid == 0xffffu) {
			failed = 1;
			break;
		}
		strids[i] = stid;
	}
	if (items) {
		dec_ref_array(items, rlen);
		free(items);
	}
	if (failed) {
		free(strids);
		return ret_num_val(0.0f);
	}
	free(g_obj_schemas[sid].strids);
	g_obj_schemas[sid].strids = strids;
	g_obj_schemas[sid].count = (uint32_t)rlen;
	g_obj_schemas[sid].used = 1;
	return ret_num_val(1.0f);
}

/* Reads turf flooring state matching ground_turf_has_flooring() and ground_turf_laid() != null. */
static int turf_floor_status(const CByondValue *turf, int *out_has_floor, int *out_laid_changed) {
	*out_has_floor = 0;
	*out_laid_changed = 0;
	CByondValue v_fl;
	ByondValue_Clear(&v_fl);
	if (!Byond_ReadVarByStrId(turf, g_strids.flooring, &v_fl)) {
		/* Not a /turf/floor (e.g. /turf/wall or filler). */
		return 1;
	}
	CByondValue v_strip, v_init;
	ByondValue_Clear(&v_strip);
	ByondValue_Clear(&v_init);
	if (!Byond_ReadVarByStrId(turf, g_strids.flooring_stripped, &v_strip)
		|| !Byond_ReadVarByStrId(turf, g_strids.initial_flooring, &v_init)) {
		dec_ref_val(&v_fl);
		dec_ref_val(&v_strip);
		dec_ref_val(&v_init);
		return 0;
	}
	int fl_null = ByondValue_IsNull(&v_fl) ? 1 : 0;
	int stripped = ByondValue_IsTrue(&v_strip) ? 1 : 0;
	int init_null = ByondValue_IsNull(&v_init) ? 1 : 0;

	*out_has_floor = (!fl_null || (!init_null && !stripped)) ? 1 : 0;
	if (fl_null && !stripped) {
		*out_laid_changed = 0;
	} else if (!fl_null) {
		CByondValue v_flt;
		ByondValue_Clear(&v_flt);
		if (!Byond_ReadVarByStrId(&v_fl, g_strids.type, &v_flt)) {
			*out_laid_changed = 1;
		} else {
			*out_laid_changed = (byond_ref_key(&v_flt) != byond_ref_key(&v_init)) ? 1 : 0;
			dec_ref_val(&v_flt);
		}
	} else {
		/* fl_null && stripped: effective_flooring() is null; changed iff initial_flooring != null. */
		*out_laid_changed = init_null ? 0 : 1;
	}
	dec_ref_val(&v_fl);
	dec_ref_val(&v_strip);
	dec_ref_val(&v_init);
	return 1;
}

typedef struct {
	uint32_t h1; /* 24-bit (< 2^24, exact in BYOND 32-bit float) */
	uint32_t h2; /* 24-bit */
	uint32_t h3; /* 24-bit */
} Hash72;

enum {
	TILE_C_FALLBACK = -1,
	TILE_C_EMPTY    = 0,
	TILE_C_HASHED   = 1
};

/* Subtype-aware ground_ignores() type classifier with per-call RefMap caching.
 * Fast O(1) hit for exact ign_types / registered obj_map; checks the 9 ignorable
 * base types at most once per distinct unknown type per square. */
static int is_am_ignored_type(
	const CByondValue *am,
	uint64_t am_type_key,
	const RefMap *ign_types,
	const RefMap *obj_map,
	RefMap *ign_sub_cache
) {
	if (refmap_has(ign_types, am_type_key)) return 1;
	if (obj_map && refmap_has(obj_map, am_type_key)) return 0;
	uint32_t cached = 0u;
	if (ign_sub_cache && refmap_get(ign_sub_cache, am_type_key, &cached)) {
		return (int)cached;
	}
	int is_ign = (ByondValue_IsType(am, "/obj/effect")
		|| ByondValue_IsType(am, "/atom/movable/overlay")
		|| ByondValue_IsType(am, "/obj/chat_text")
		|| ByondValue_IsType(am, "/atom/movable/lighting_overlay")
		|| ByondValue_IsType(am, "/atom/movable/lighting_fullbright")
		|| ByondValue_IsType(am, "/mob/observer")
		|| ByondValue_IsType(am, "/obj/roof/canopy")
		|| ByondValue_IsType(am, "/obj/map_metadata")
		|| ByondValue_IsType(am, "/mob/living/simple_animal/hostile/human/zombie/walker")) ? 1 : 0;
	if (ign_sub_cache && ign_sub_cache->slots && ign_sub_cache->count * 2u < ign_sub_cache->mask) {
		refmap_put(ign_sub_cache, am_type_key, is_ign ? 1u : 0u);
	}
	return is_ign;
}

/* Computes a deterministic 72-bit numeric fingerprint for a tile's saved turf/obj state with zero string interning.
 * Returns TILE_C_EMPTY (clean default empty tile), TILE_C_HASHED (out_hash populated), or TILE_C_FALLBACK (needs DM). */
static int compute_tile_c_hash(
	const CByondValue *turf,
	uint64_t lo_key,
	const RefMap *turf_fl,
	const RefMap *turf_pl,
	const RefMap *obj_map,
	const RefMap *ign_types,
	const RefMap *aboard,
	const RefMap *extra_ign,
	RefMap *ign_sub_cache,
	Hash72 *out_hash
) {
	int has_floor = 0;
	int laid_changed = 0;
	if (!turf_floor_status(turf, &has_floor, &laid_changed) || laid_changed) {
		return TILE_C_FALLBACK;
	}

	CByondValue v_tt;
	ByondValue_Clear(&v_tt);
	if (!Byond_ReadVarByStrId(turf, g_strids.type, &v_tt)) return TILE_C_FALLBACK;
	uint64_t tt_key = byond_ref_key(&v_tt);
	dec_ref_val(&v_tt);

	uint32_t t_sid = 0u;
	if (!refmap_get(has_floor ? turf_fl : turf_pl, tt_key, &t_sid)
		|| t_sid == 0u || t_sid >= OW_MAX_TURF_SCHEMAS || !g_turf_schemas[t_sid].used) {
		return TILE_C_FALLBACK;
	}

	Hash128 h;
	h128_init(&h);
	int has_data = 0;

	if (has_floor) {
		/* Floored turf: turf vars are not in tile_print, but tile_fresh requires ground_turf_fresh(). */
		if (turf_dirty_check(turf, t_sid) != 0) {
			return TILE_C_FALLBACK;
		}
	} else {
		/* Unfloored turf (e.g. /turf/wall): ground_turf_compared(T) is TRUE -> hash any changed saved turf var. */
		const TurfSchema *ts = &g_turf_schemas[t_sid];
		for (uint32_t i = 0; i < ts->count; i++) {
			const TurfFieldDef *f = &ts->fields[i];
			CByondValue cur;
			ByondValue_Clear(&cur);
			if (!Byond_ReadVarByStrId(turf, f->strid, &cur)) {
				return TILE_C_FALLBACK;
			}
			if (ByondValue_IsNull(&cur)) {
				if (f->kind != TFD_NULL) {
					h128_mix_u64(&h, 0x21ULL | ((uint64_t)f->strid << 8));
					has_data = 1;
				}
				continue;
			}
			if (ByondValue_IsNum(&cur)) {
				float fv = ByondValue_GetNum(&cur);
				if (f->kind != TFD_NUM || fv != f->num_val) {
					uint32_t bits = 0u;
					if (!(fv == fv)) bits = 0x7fc00000u;
					else {
						if (fv == 0.0f) fv = 0.0f;
						memcpy(&bits, &fv, 4u);
					}
					h128_mix_u64(&h, 0x22ULL | ((uint64_t)f->strid << 8));
					h128_mix_u64(&h, (uint64_t)bits);
					has_data = 1;
				}
				continue;
			}
			if (ByondValue_IsStr(&cur)) {
				char sbuf[512];
				size_t slen = 0;
				char *s = val_to_cstr_fast(&cur, sbuf, sizeof(sbuf), &slen);
				if (!s) {
					ByondValue_DecRef(&cur);
					return TILE_C_FALLBACK;
				}
				if (!(f->kind == TFD_STR && f->str_val && slen == f->str_len && memcmp(s, f->str_val, slen) == 0)) {
					h128_mix_u64(&h, 0x23ULL | ((uint64_t)f->strid << 8));
					h128_mix_bytes(&h, (const uint8_t *)s, slen);
					has_data = 1;
				}
				if (s != sbuf) free(s);
				ByondValue_DecRef(&cur);
				continue;
			}
			if (ByondValue_IsList(&cur)) {
				u4c llen = 0;
				(void)Byond_ReadList(&cur, NULL, &llen);
				ByondValue_DecRef(&cur);
				if (llen > 0) return TILE_C_FALLBACK;
				continue;
			}
			ByondValue_DecRef(&cur);
		}
	}

	CByondValue v_contents;
	ByondValue_Clear(&v_contents);
	if (!Byond_ReadVarByStrId(turf, g_strids.contents, &v_contents)) {
		return TILE_C_FALLBACK;
	}
	u4c clen = 0;
	(void)Byond_ReadList(&v_contents, NULL, &clen);
	if (clen > 0) {
		CByondValue stack_c[32];
		CByondValue *c_arr = (clen <= 32u) ? stack_c : (CByondValue *)malloc((size_t)clen * sizeof(CByondValue));
		if (!c_arr) {
			dec_ref_val(&v_contents);
			return TILE_C_FALLBACK;
		}
		u4c rlen = clen;
		if (!Byond_ReadList(&v_contents, c_arr, &rlen)) {
			if (c_arr != stack_c) free(c_arr);
			dec_ref_val(&v_contents);
			return TILE_C_FALLBACK;
		}
		uint64_t turf_key = byond_ref_key(turf);
		int rc = TILE_C_EMPTY;
		for (u4c k = 0; k < rlen; k++) {
			const CByondValue *am = &c_arr[k];
			uint64_t am_key = byond_ref_key(am);
			if (am_key == 0ULL) continue;
			if (lo_key && am_key == lo_key) continue;
			if (refmap_has(aboard, am_key)) continue;
			if (extra_ign && refmap_has(extra_ign, am_key)) continue;

			CByondValue v_loc;
			ByondValue_Clear(&v_loc);
			if (!Byond_ReadVarByStrId(am, g_strids.loc, &v_loc)) { rc = TILE_C_FALLBACK; break; }
			int same_loc = (byond_ref_key(&v_loc) == turf_key) ? 1 : 0;
			dec_ref_val(&v_loc);
			if (!same_loc) continue;

			if (g_strids.gc_destroyed != 0xffffu) {
				CByondValue v_gc;
				ByondValue_Clear(&v_gc);
				if (Byond_ReadVarByStrId(am, g_strids.gc_destroyed, &v_gc)) {
					int qdel_flag = ByondValue_IsTrue(&v_gc) ? 1 : 0;
					dec_ref_val(&v_gc);
					if (qdel_flag) continue;
				}
			}

			CByondValue v_at;
			ByondValue_Clear(&v_at);
			if (!Byond_ReadVarByStrId(am, g_strids.type, &v_at)) { rc = TILE_C_FALLBACK; break; }
			uint64_t am_type_key = byond_ref_key(&v_at);
			dec_ref_val(&v_at);

			if (is_am_ignored_type(am, am_type_key, ign_types, obj_map, ign_sub_cache)) continue;

			uint32_t obj_sid = 0u;
			if (!refmap_get(obj_map, am_type_key, &obj_sid)
				|| obj_sid == 0u || obj_sid >= OW_MAX_OBJ_SCHEMAS || !g_obj_schemas[obj_sid].used) {
				rc = TILE_C_FALLBACK;
				break;
			}

			/* Bail objects with active reagents, fitted locks, or before_save hooks (seasonal/corpse/magic_repo). */
			if (g_strids.reagents != 0xffffu) {
				CByondValue v_r;
				ByondValue_Clear(&v_r);
				if (Byond_ReadVarByStrId(am, g_strids.reagents, &v_r)) {
					int has_r = !ByondValue_IsNull(&v_r);
					dec_ref_val(&v_r);
					if (has_r) { rc = TILE_C_FALLBACK; break; }
				}
			}
			if (g_strids.fitted_lock != 0xffffu) {
				CByondValue v_lk;
				ByondValue_Clear(&v_lk);
				if (Byond_ReadVarByStrId(am, g_strids.fitted_lock, &v_lk)) {
					int has_lk = !ByondValue_IsNull(&v_lk);
					dec_ref_val(&v_lk);
					if (has_lk) { rc = TILE_C_FALLBACK; break; }
				}
			}
			if (g_strids.door_lock != 0xffffu) {
				CByondValue v_lk;
				ByondValue_Clear(&v_lk);
				if (Byond_ReadVarByStrId(am, g_strids.door_lock, &v_lk)) {
					int has_lk = !ByondValue_IsNull(&v_lk);
					dec_ref_val(&v_lk);
					if (has_lk) { rc = TILE_C_FALLBACK; break; }
				}
			}
			if (g_strids.seasonal_construction_index != 0xffffu) {
				CByondValue v_sc;
				ByondValue_Clear(&v_sc);
				if (Byond_ReadVarByStrId(am, g_strids.seasonal_construction_index, &v_sc)) {
					int has_sc = ByondValue_IsTrue(&v_sc) ? 1 : 0;
					dec_ref_val(&v_sc);
					if (has_sc) { rc = TILE_C_FALLBACK; break; }
				}
			}
			if (g_strids.corpse_decay_record != 0xffffu) {
				CByondValue v_cd;
				ByondValue_Clear(&v_cd);
				if (Byond_ReadVarByStrId(am, g_strids.corpse_decay_record, &v_cd)) {
					int has_cd = !ByondValue_IsNull(&v_cd);
					dec_ref_val(&v_cd);
					if (has_cd) { rc = TILE_C_FALLBACK; break; }
				}
			}
			if (g_strids.magic_repo_id != 0xffffu) {
				CByondValue v_mr;
				ByondValue_Clear(&v_mr);
				if (Byond_ReadVarByStrId(am, g_strids.magic_repo_id, &v_mr)) {
					int has_mr = ByondValue_IsTrue(&v_mr) ? 1 : 0;
					dec_ref_val(&v_mr);
					if (has_mr) { rc = TILE_C_FALLBACK; break; }
				}
			}

			/* Deferred-loot unopened container check (matches tile_print ignoring ground_unstocked & contents). */
			int unopened_stocked = 0;
			{
				CByondValue v_st;
				ByondValue_Clear(&v_st);
				if (Byond_ReadVarByStrId(am, g_strids.ground_stock, &v_st)) {
					if (!ByondValue_IsNull(&v_st) && (ByondValue_IsList(&v_st) || ByondValue_IsTrue(&v_st))) {
						CByondValue v_op;
						ByondValue_Clear(&v_op);
						if (Byond_ReadVarByStrId(am, g_strids.ground_opened, &v_op)) {
							if (ByondValue_IsNull(&v_op)) unopened_stocked = 1;
							dec_ref_val(&v_op);
						}
					}
					dec_ref_val(&v_st);
				}
			}

			if (!unopened_stocked) {
				CByondValue v_ic;
				ByondValue_Clear(&v_ic);
				if (!Byond_ReadVarByStrId(am, g_strids.contents, &v_ic)) { rc = TILE_C_FALLBACK; break; }
				u4c ilen = 0;
				(void)Byond_ReadList(&v_ic, NULL, &ilen);
				dec_ref_val(&v_ic);
				if (ilen > 0) { rc = TILE_C_FALLBACK; break; }
			}

			h128_mix_u64(&h, 0x31ULL | ((uint64_t)obj_sid << 8));
			h128_mix_u64(&h, am_type_key);
			has_data = 1;

			const ObjSchema *os = &g_obj_schemas[obj_sid];
			for (uint32_t fi = 0; fi < os->count; fi++) {
				u4c f_strid = os->strids[fi];
				if (unopened_stocked && f_strid == g_strids.ground_unstocked) continue;
				CByondValue fv;
				ByondValue_Clear(&fv);
				if (!Byond_ReadVarByStrId(am, f_strid, &fv)) { rc = TILE_C_FALLBACK; break; }

				if (ByondValue_IsNull(&fv)) {
					h128_mix_u64(&h, 0x41ULL | ((uint64_t)f_strid << 8));
				} else if (ByondValue_IsNum(&fv)) {
					float f = ByondValue_GetNum(&fv);
					uint32_t bits = 0u;
					if (!(f == f)) bits = 0x7fc00000u;
					else {
						if (f == 0.0f) f = 0.0f;
						memcpy(&bits, &f, 4u);
					}
					h128_mix_u64(&h, 0x42ULL | ((uint64_t)f_strid << 8));
					h128_mix_u64(&h, (uint64_t)bits);
				} else if (ByondValue_IsStr(&fv)) {
					char sbuf[512];
					size_t slen = 0;
					char *s = val_to_cstr_fast(&fv, sbuf, sizeof(sbuf), &slen);
					if (!s) {
						ByondValue_DecRef(&fv);
						rc = TILE_C_FALLBACK;
						break;
					}
					h128_mix_u64(&h, 0x43ULL | ((uint64_t)f_strid << 8));
					h128_mix_bytes(&h, (const uint8_t *)s, slen);
					if (s != sbuf) free(s);
					ByondValue_DecRef(&fv);
				} else if (ByondValue_IsList(&fv)) {
					h128_mix_u64(&h, 0x44ULL | ((uint64_t)f_strid << 8));
					if (!hash_byond_value(&h, &fv, 0)) {
						ByondValue_DecRef(&fv);
						rc = TILE_C_FALLBACK;
						break;
					}
					ByondValue_DecRef(&fv);
				} else {
					/* Material datum -> hash name; other /datum -> skipped (null); type path -> hash "/..."; icon/file -> skipped. */
					if (ByondValue_IsType(&fv, "/material") && g_strids.name != 0xffffu) {
						CByondValue v_mn;
						ByondValue_Clear(&v_mn);
						if (Byond_ReadVarByStrId(&fv, g_strids.name, &v_mn) && ByondValue_IsStr(&v_mn)) {
							char mbuf[128];
							size_t mlen = 0;
							char *ms = val_to_cstr_fast(&v_mn, mbuf, sizeof(mbuf), &mlen);
							if (ms) {
								h128_mix_u64(&h, 0x45ULL | ((uint64_t)f_strid << 8));
								h128_mix_bytes(&h, (const uint8_t *)ms, mlen);
								if (ms != mbuf) free(ms);
							}
							ByondValue_DecRef(&v_mn);
						} else {
							dec_ref_val(&v_mn);
							h128_mix_u64(&h, 0x41ULL | ((uint64_t)f_strid << 8));
						}
					} else if (ByondValue_IsType(&fv, "/datum")) {
						h128_mix_u64(&h, 0x41ULL | ((uint64_t)f_strid << 8));
					} else {
						char pbuf[256];
						size_t plen = 0;
						char *ps = val_to_cstr_fast(&fv, pbuf, sizeof(pbuf), &plen);
						if (ps && plen > 0 && ps[0] == '/') {
							h128_mix_u64(&h, 0x46ULL | ((uint64_t)f_strid << 8));
							h128_mix_bytes(&h, (const uint8_t *)ps, plen);
						} else {
							h128_mix_u64(&h, 0x41ULL | ((uint64_t)f_strid << 8));
						}
						if (ps && ps != pbuf) free(ps);
					}
					ByondValue_DecRef(&fv);
				}
			}
			if (rc == TILE_C_FALLBACK) break;
		}
		dec_ref_array(c_arr, rlen);
		if (c_arr != stack_c) free(c_arr);
		dec_ref_val(&v_contents);
		if (rc == TILE_C_FALLBACK) return TILE_C_FALLBACK;
	} else {
		dec_ref_val(&v_contents);
	}

	if (!has_data) return TILE_C_EMPTY;
	if (out_hash) {
		out_hash->h1 = (uint32_t)(h.h1 & 0xffffffULL);
		out_hash->h2 = (uint32_t)((h.h1 >> 24) & 0xffffffULL);
		out_hash->h3 = (uint32_t)(((h.h1 >> 48) ^ (h.h2 & 0xffffffULL) ^ ((h.h2 >> 24) & 0xffffffULL)) & 0xffffffULL);
	}
	return TILE_C_HASHED;
}

/* Bulk C print_square() pass over square_turfs:
 * returns list(c_prints, changed_indices, dm_fallback_indices) or null. */
OW_EXPORT CByondValue print_square(u4c n, CByondValue v[]) {
	if (n < 9 || !ByondValue_IsList(&v[0]) || !init_bridge_strids()) return ret_null_val();

	u4c tlen = 0;
	(void)Byond_ReadList(&v[0], NULL, &tlen);
	if (tlen == 0 || tlen > 4096u) return ret_null_val();

	CByondValue *turfs = (CByondValue *)malloc((size_t)tlen * sizeof(CByondValue));
	if (!turfs) return ret_null_val();
	u4c r_tlen = tlen;
	int ok_t = Byond_ReadList(&v[0], turfs, &r_tlen) ? 1 : 0;
	if (!ok_t || r_tlen == 0) {
		if (ok_t) dec_ref_array(turfs, r_tlen);
		free(turfs);
		return ret_null_val();
	}

	uint8_t *has_saved = (uint8_t *)malloc((size_t)r_tlen + 1u);
	int32_t *made_cnt = NULL;
	int made_has = 0;
	uint32_t *c_prints = (uint32_t *)malloc((size_t)r_tlen * 4u * sizeof(uint32_t));
	uint32_t *changed = (uint32_t *)malloc((size_t)r_tlen * sizeof(uint32_t));
	uint32_t *fallback = (uint32_t *)malloc((size_t)r_tlen * sizeof(uint32_t));

	RefMap turf_fl, turf_pl, obj_map, ign_types, aboard, ign_sub_cache;
	RefMapEntry s_tfl[128], s_tpl[128], s_obj[256], s_ign[64], s_ab[64], s_isc[256];
	refmap_init_empty(&turf_fl); refmap_init_empty(&turf_pl);
	refmap_init_empty(&obj_map); refmap_init_empty(&ign_types);
	refmap_init_empty(&aboard); refmap_init_empty(&ign_sub_cache);

	int ok = (has_saved && c_prints && changed && fallback) ? 1 : 0;
	if (ok) ok = unpack_index_mask(&v[1], has_saved, (uint32_t)r_tlen);
	if (ok && ByondValue_IsList(&v[2])) {
		u4c mlen = 0;
		(void)Byond_ReadList(&v[2], NULL, &mlen);
		if (mlen >= r_tlen) {
			CByondValue *mvals = (CByondValue *)malloc((size_t)mlen * sizeof(CByondValue));
			made_cnt = (int32_t *)calloc((size_t)r_tlen + 1u, sizeof(int32_t));
			if (!mvals || !made_cnt) {
				free(mvals);
				ok = 0;
			} else {
				u4c rmlen = mlen;
				int ok_m = Byond_ReadList(&v[2], mvals, &rmlen) ? 1 : 0;
				if (!ok_m || rmlen < r_tlen) {
					if (ok_m) dec_ref_array(mvals, rmlen);
					free(mvals);
					ok = 0;
				} else {
					for (u4c i = 0; i < r_tlen; i++) {
						made_cnt[i + 1u] = ByondValue_IsNum(&mvals[i]) ? val_to_i32(&mvals[i]) : 0;
					}
					made_has = 1;
					dec_ref_array(mvals, rmlen);
					free(mvals);
				}
			}
		}
	}
	if (ok) ok = refmap_load_num_map(&turf_fl, &v[4], s_tfl, 128u);
	if (ok) ok = refmap_load_num_map(&turf_pl, &v[5], s_tpl, 128u);
	if (ok) ok = refmap_load_num_map(&obj_map, &v[6], s_obj, 256u);
	if (ok) ok = refmap_load_set(&ign_types, &v[7], s_ign, 64u);
	if (ok) ok = refmap_load_set(&aboard, &v[8], s_ab, 64u);
	if (ok) ok = refmap_alloc(&ign_sub_cache, 120u, s_isc, 256u);

	uint32_t base_mark = arg_to_u32(n, v, 3);
	uint32_t cp_len = 0u, ch_len = 0u, fb_len = 0u;

	if (ok) {
		for (uint32_t idx = 1u; idx <= (uint32_t)r_tlen; idx++) {
			if (has_saved[idx]) continue;
			const CByondValue *T = &turfs[idx - 1u];
			if (ByondValue_IsNull(T)) continue;

			if (made_has) {
				int32_t exp_cnt = made_cnt[idx];
				if (exp_cnt < 0) {
					changed[ch_len++] = idx;
					continue;
				}
				CByondValue v_c;
				ByondValue_Clear(&v_c);
				if (!Byond_ReadVarByStrId(T, g_strids.contents, &v_c)) {
					fallback[fb_len++] = idx;
					continue;
				}
				u4c clen = 0;
				(void)Byond_ReadList(&v_c, NULL, &clen);
				if (clen == 0) {
					dec_ref_val(&v_c);
					if (exp_cnt != 0) {
						changed[ch_len++] = idx;
						continue;
					}
				} else {
					CByondValue stack_c[32];
					CByondValue *carr = (clen <= 32u) ? stack_c : (CByondValue *)malloc((size_t)clen * sizeof(CByondValue));
					if (!carr) {
						dec_ref_val(&v_c);
						fallback[fb_len++] = idx;
						continue;
					}
					u4c rclen = clen;
					if (!Byond_ReadList(&v_c, carr, &rclen)) {
						if (carr != stack_c) free(carr);
						dec_ref_val(&v_c);
						fallback[fb_len++] = idx;
						continue;
					}
					uint64_t t_key = byond_ref_key(T);
					uint32_t want_mark = base_mark + idx;
					int32_t left = exp_cnt;
					int made_mismatch = 0;
					int made_fallback = 0;
					for (u4c k = 0; k < rclen; k++) {
						const CByondValue *am = &carr[k];
						uint64_t am_key = byond_ref_key(am);
						if (am_key == 0ULL || refmap_has(&aboard, am_key)) continue;
						CByondValue v_loc;
						ByondValue_Clear(&v_loc);
						if (!Byond_ReadVarByStrId(am, g_strids.loc, &v_loc)) { made_fallback = 1; break; }
						int same_loc = (byond_ref_key(&v_loc) == t_key) ? 1 : 0;
						dec_ref_val(&v_loc);
						if (!same_loc) continue;

						CByondValue v_at;
						ByondValue_Clear(&v_at);
						if (!Byond_ReadVarByStrId(am, g_strids.type, &v_at)) { made_fallback = 1; break; }
						uint64_t am_tk = byond_ref_key(&v_at);
						dec_ref_val(&v_at);
						if (is_am_ignored_type(am, am_tk, &ign_types, &obj_map, &ign_sub_cache)) continue;

						/* Unignored /mob may be an on_demand_temporary simple_animal -> defer to DM tile_as_made. */
						if (!refmap_has(&obj_map, am_tk) && ByondValue_IsType(am, "/mob")) { made_fallback = 1; break; }

						CByondValue v_gm;
						ByondValue_Clear(&v_gm);
						if (!Byond_ReadVarByStrId(am, g_strids.ground_mark, &v_gm)) { made_fallback = 1; break; }
						uint32_t gm = val_to_u32(&v_gm);
						dec_ref_val(&v_gm);
						if (gm != want_mark) { made_mismatch = 1; break; }
						left--;
					}
					dec_ref_array(carr, rclen);
					if (carr != stack_c) free(carr);
					dec_ref_val(&v_c);
					if (made_fallback) {
						fallback[fb_len++] = idx;
						continue;
					}
					if (made_mismatch || left != 0) {
						changed[ch_len++] = idx;
						continue;
					}
				}
			}

			Hash72 h72 = { 0u, 0u, 0u };
			int rc = compute_tile_c_hash(T, 0ULL, &turf_fl, &turf_pl, &obj_map, &ign_types, &aboard, NULL, &ign_sub_cache, &h72);
			if (rc == TILE_C_HASHED) {
				c_prints[cp_len++] = idx;
				c_prints[cp_len++] = h72.h1;
				c_prints[cp_len++] = h72.h2;
				c_prints[cp_len++] = h72.h3;
			} else if (rc == TILE_C_FALLBACK) {
				fallback[fb_len++] = idx;
			}
		}
	}

	CByondValue res;
	ByondValue_Clear(&res);
	if (ok) {
		CByondValue parts[3];
		ByondValue_Clear(&parts[0]); ByondValue_Clear(&parts[1]); ByondValue_Clear(&parts[2]);
		if (make_u32_byond_list(c_prints, cp_len, &parts[0])
			&& make_u32_byond_list(changed, ch_len, &parts[1])
			&& make_u32_byond_list(fallback, fb_len, &parts[2])) {
			(void)make_val_byond_list(parts, 3u, &res);
		}
		dec_ref_array(parts, 3u);
	}

	refmap_free(&turf_fl); refmap_free(&turf_pl);
	refmap_free(&obj_map); refmap_free(&ign_types);
	refmap_free(&aboard); refmap_free(&ign_sub_cache);
	free(has_saved); free(made_cnt);
	free(c_prints); free(changed); free(fallback);
	dec_ref_array(turfs, r_tlen);
	free(turfs);
	return res;
}

/* Bulk C write_square() dirty scan over square_turfs:
 * returns list(dirty_indices, unlight_indices) or null. */
OW_EXPORT CByondValue scan_square_dirty(u4c n, CByondValue v[]) {
	if (n < 10 || !ByondValue_IsList(&v[0]) || !ByondValue_IsList(&v[1]) || !init_bridge_strids()) return ret_null_val();

	u4c tlen = 0, elen = 0;
	(void)Byond_ReadList(&v[0], NULL, &tlen);
	(void)Byond_ReadList(&v[1], NULL, &elen);
	if (tlen == 0 || tlen > 4096u || tlen != elen) return ret_null_val();

	CByondValue *turfs = (CByondValue *)malloc((size_t)tlen * sizeof(CByondValue));
	CByondValue *exp_types = (CByondValue *)malloc((size_t)elen * sizeof(CByondValue));
	if (!turfs || !exp_types) {
		free(turfs); free(exp_types);
		return ret_null_val();
	}
	u4c r_tlen = tlen, r_elen = elen;
	int ok_t = Byond_ReadList(&v[0], turfs, &r_tlen) ? 1 : 0;
	int ok_e = Byond_ReadList(&v[1], exp_types, &r_elen) ? 1 : 0;
	if (!ok_t || !ok_e || r_tlen != r_elen || r_tlen == 0) {
		if (ok_t) dec_ref_array(turfs, r_tlen);
		if (ok_e) dec_ref_array(exp_types, r_elen);
		free(turfs); free(exp_types);
		return ret_null_val();
	}

	uint8_t *has_saved = (uint8_t *)malloc((size_t)r_tlen + 1u);
	uint8_t *has_dm_print = (uint8_t *)malloc((size_t)r_tlen + 1u);
	uint8_t *has_c_print = (uint8_t *)calloc((size_t)r_tlen + 1u, 1u);
	Hash72  *c_hashes = (Hash72 *)calloc((size_t)r_tlen + 1u, sizeof(Hash72));
	uint32_t *dirty = (uint32_t *)malloc((size_t)r_tlen * sizeof(uint32_t));
	uint32_t *unlight = (uint32_t *)malloc((size_t)r_tlen * sizeof(uint32_t));

	RefMap turf_fl, turf_pl, obj_map, ign_types, aboard, ign_sub_cache;
	RefMapEntry s_tfl[128], s_tpl[128], s_obj[256], s_ign[64], s_ab[64], s_isc[256];
	refmap_init_empty(&turf_fl); refmap_init_empty(&turf_pl);
	refmap_init_empty(&obj_map); refmap_init_empty(&ign_types);
	refmap_init_empty(&aboard); refmap_init_empty(&ign_sub_cache);

	int has_any_prints = (ByondValue_IsList(&v[3]) || ByondValue_IsList(&v[4])) ? 1 : 0;
	int ok = (has_saved && has_dm_print && has_c_print && c_hashes && dirty && unlight) ? 1 : 0;
	if (ok) ok = unpack_index_mask(&v[2], has_saved, (uint32_t)r_tlen);
	if (ok) ok = unpack_index_mask(&v[3], has_dm_print, (uint32_t)r_tlen);
	if (ok && ByondValue_IsList(&v[4])) {
		u4c cplen = 0;
		(void)Byond_ReadList(&v[4], NULL, &cplen);
		if (cplen >= 4u) {
			CByondValue *cp = (CByondValue *)malloc((size_t)cplen * sizeof(CByondValue));
			if (!cp) {
				ok = 0;
			} else {
				u4c rcplen = cplen;
				if (!Byond_ReadList(&v[4], cp, &rcplen)) {
					free(cp);
					ok = 0;
				} else {
					for (u4c k = 0; k + 3u < rcplen; k += 4u) {
						uint32_t idx = val_to_u32(&cp[k]);
						if (idx >= 1u && idx <= (uint32_t)r_tlen) {
							has_c_print[idx] = 1u;
							c_hashes[idx].h1 = val_to_u32(&cp[k + 1u]);
							c_hashes[idx].h2 = val_to_u32(&cp[k + 2u]);
							c_hashes[idx].h3 = val_to_u32(&cp[k + 3u]);
						}
					}
					dec_ref_array(cp, rcplen);
					free(cp);
				}
			}
		}
	}
	if (ok) ok = refmap_load_num_map(&turf_fl, &v[5], s_tfl, 128u);
	if (ok) ok = refmap_load_num_map(&turf_pl, &v[6], s_tpl, 128u);
	if (ok) ok = refmap_load_num_map(&obj_map, &v[7], s_obj, 256u);
	if (ok) ok = refmap_load_set(&ign_types, &v[8], s_ign, 64u);
	if (ok) ok = refmap_load_set(&aboard, &v[9], s_ab, 64u);
	if (ok) ok = refmap_alloc(&ign_sub_cache, 120u, s_isc, 256u);

	uint32_t d_len = 0u, u_len = 0u;
	if (ok) {
		for (uint32_t idx = 1u; idx <= (uint32_t)r_tlen; idx++) {
			const CByondValue *T = &turfs[idx - 1u];
			if (ByondValue_IsNull(T)) {
				dirty[d_len++] = idx;
				continue;
			}
			uint64_t lo_key = 0ULL;
			CByondValue v_lo;
			ByondValue_Clear(&v_lo);
			if (Byond_ReadVarByStrId(T, g_strids.lighting_overlay, &v_lo)) {
				if (!ByondValue_IsNull(&v_lo)) {
					lo_key = byond_ref_key(&v_lo);
					unlight[u_len++] = idx;
				}
				dec_ref_val(&v_lo);
			}

			if (!has_any_prints || has_saved[idx] || has_dm_print[idx]) {
				dirty[d_len++] = idx;
				continue;
			}

			CByondValue v_tt;
			ByondValue_Clear(&v_tt);
			if (!Byond_ReadVarByStrId(T, g_strids.type, &v_tt)) {
				dirty[d_len++] = idx;
				continue;
			}
			int same_type = (byond_ref_key(&v_tt) == byond_ref_key(&exp_types[idx - 1u])) ? 1 : 0;
			dec_ref_val(&v_tt);
			if (!same_type) {
				dirty[d_len++] = idx;
				continue;
			}

			Hash72 h72 = { 0u, 0u, 0u };
			int rc = compute_tile_c_hash(T, lo_key, &turf_fl, &turf_pl, &obj_map, &ign_types, &aboard, NULL, &ign_sub_cache, &h72);
			if (has_c_print[idx]) {
				if (rc != TILE_C_HASHED
					|| h72.h1 != c_hashes[idx].h1
					|| h72.h2 != c_hashes[idx].h2
					|| h72.h3 != c_hashes[idx].h3) {
					dirty[d_len++] = idx;
				}
			} else {
				if (rc != TILE_C_EMPTY) {
					dirty[d_len++] = idx;
				}
			}
		}
	}

	CByondValue res;
	ByondValue_Clear(&res);
	if (ok) {
		CByondValue parts[2];
		ByondValue_Clear(&parts[0]); ByondValue_Clear(&parts[1]);
		if (make_u32_byond_list(dirty, d_len, &parts[0])
			&& make_u32_byond_list(unlight, u_len, &parts[1])) {
			(void)make_val_byond_list(parts, 2u, &res);
		}
		dec_ref_array(parts, 2u);
	}

	refmap_free(&turf_fl); refmap_free(&turf_pl);
	refmap_free(&obj_map); refmap_free(&ign_types);
	refmap_free(&aboard); refmap_free(&ign_sub_cache);
	free(has_saved); free(has_dm_print); free(has_c_print);
	free(c_hashes); free(dirty); free(unlight);
	dec_ref_array(turfs, r_tlen); free(turfs);
	dec_ref_array(exp_types, r_elen); free(exp_types);
	return res;
}

/* Single-tile C fingerprint verification for tile_fresh() fallback on a c_prints tile. */
OW_EXPORT CByondValue tile_c_match(u4c n, CByondValue v[]) {
	if (n < 9 || ByondValue_IsNull(&v[0]) || !init_bridge_strids()) return ret_num_val(0.0f);
	uint32_t eh1 = arg_to_u32(n, v, 1);
	uint32_t eh2 = arg_to_u32(n, v, 2);
	uint32_t eh3 = arg_to_u32(n, v, 3);

	RefMap turf_fl, turf_pl, obj_map, ign_types, aboard, extra_ign;
	RefMapEntry s_tfl[128], s_tpl[128], s_obj[256], s_ign[64], s_ab[64], s_ex[32];
	refmap_init_empty(&turf_fl); refmap_init_empty(&turf_pl);
	refmap_init_empty(&obj_map); refmap_init_empty(&ign_types);
	refmap_init_empty(&aboard); refmap_init_empty(&extra_ign);

	int ok = refmap_load_num_map(&turf_fl, &v[4], s_tfl, 128u)
		&& refmap_load_num_map(&turf_pl, &v[5], s_tpl, 128u)
		&& refmap_load_num_map(&obj_map, &v[6], s_obj, 256u)
		&& refmap_load_set(&ign_types, &v[7], s_ign, 64u)
		&& refmap_load_set(&aboard, &v[8], s_ab, 64u)
		&& ((n >= 10) ? refmap_load_set(&extra_ign, &v[9], s_ex, 32u) : 1);

	int matched = 0;
	if (ok) {
		Hash72 h72 = { 0u, 0u, 0u };
		int rc = compute_tile_c_hash(&v[0], 0ULL, &turf_fl, &turf_pl, &obj_map, &ign_types, &aboard, (n >= 10) ? &extra_ign : NULL, NULL, &h72);
		if (rc == TILE_C_HASHED && h72.h1 == eh1 && h72.h2 == eh2 && h72.h3 == eh3) {
			matched = 1;
		}
	}

	refmap_free(&turf_fl); refmap_free(&turf_pl);
	refmap_free(&obj_map); refmap_free(&ign_types);
	refmap_free(&aboard); refmap_free(&extra_ign);
	return ret_num_val(matched ? 1.0f : 0.0f);
}

/* Bulk C square_untouched() scan over square_turfs:
 * returns 1 (untouched), 0 (touched), or -1 (indeterminate -> DM fallback). */
OW_EXPORT CByondValue scan_square_untouched(u4c n, CByondValue v[]) {
	if (n < 8 || !ByondValue_IsList(&v[0]) || !ByondValue_IsList(&v[1]) || !init_bridge_strids()) {
		return ret_num_val(-1.0f);
	}
	u4c tlen = 0, elen = 0;
	(void)Byond_ReadList(&v[0], NULL, &tlen);
	(void)Byond_ReadList(&v[1], NULL, &elen);
	if (tlen == 0 || tlen > 4096u || tlen != elen) return ret_num_val(-1.0f);

	CByondValue *turfs = (CByondValue *)malloc((size_t)tlen * sizeof(CByondValue));
	CByondValue *exp_types = (CByondValue *)malloc((size_t)elen * sizeof(CByondValue));
	if (!turfs || !exp_types) {
		free(turfs); free(exp_types);
		return ret_num_val(-1.0f);
	}
	u4c r_tlen = tlen, r_elen = elen;
	int ok_t = Byond_ReadList(&v[0], turfs, &r_tlen) ? 1 : 0;
	int ok_e = Byond_ReadList(&v[1], exp_types, &r_elen) ? 1 : 0;
	if (!ok_t || !ok_e || r_tlen != r_elen || r_tlen == 0) {
		if (ok_t) dec_ref_array(turfs, r_tlen);
		if (ok_e) dec_ref_array(exp_types, r_elen);
		free(turfs); free(exp_types);
		return ret_num_val(-1.0f);
	}

	uint8_t *has_saved = (uint8_t *)malloc((size_t)r_tlen + 1u);
	int32_t *made_cnt = NULL;
	int made_has = 0;
	RefMap ign_types, aboard, ign_sub_cache;
	RefMapEntry s_ign[64], s_ab[64], s_isc[256];
	refmap_init_empty(&ign_types); refmap_init_empty(&aboard); refmap_init_empty(&ign_sub_cache);

	int ok = has_saved ? 1 : 0;
	if (ok) ok = unpack_index_mask(&v[3], has_saved, (uint32_t)r_tlen);
	if (ok && ByondValue_IsList(&v[2])) {
		u4c mlen = 0;
		(void)Byond_ReadList(&v[2], NULL, &mlen);
		if (mlen >= r_tlen) {
			CByondValue *mvals = (CByondValue *)malloc((size_t)mlen * sizeof(CByondValue));
			made_cnt = (int32_t *)calloc((size_t)r_tlen + 1u, sizeof(int32_t));
			if (!mvals || !made_cnt) {
				free(mvals);
				ok = 0;
			} else {
				u4c rmlen = mlen;
				int ok_m = Byond_ReadList(&v[2], mvals, &rmlen) ? 1 : 0;
				if (!ok_m || rmlen < r_tlen) {
					if (ok_m) dec_ref_array(mvals, rmlen);
					free(mvals);
					ok = 0;
				} else {
					for (u4c i = 0; i < r_tlen; i++) {
						made_cnt[i + 1u] = ByondValue_IsNum(&mvals[i]) ? val_to_i32(&mvals[i]) : 0;
					}
					made_has = 1;
					dec_ref_array(mvals, rmlen);
					free(mvals);
				}
			}
		}
	}
	if (ok) ok = refmap_load_set(&ign_types, &v[6], s_ign, 64u);
	if (ok) ok = refmap_load_set(&aboard, &v[7], s_ab, 64u);
	if (ok) ok = refmap_alloc(&ign_sub_cache, 120u, s_isc, 256u);

	uint32_t base_mark = arg_to_u32(n, v, 4);
	uint32_t exp_things = arg_to_u32(n, v, 5);
	int result = -1; /* -1 fallback, 0 touched, 1 untouched */

	if (ok) {
		result = 1;
		uint32_t total_things = 0u;
		for (uint32_t idx = 1u; idx <= (uint32_t)r_tlen; idx++) {
			const CByondValue *T = &turfs[idx - 1u];
			if (ByondValue_IsNull(T)) { result = -1; break; }

			CByondValue v_c;
			ByondValue_Clear(&v_c);
			if (!Byond_ReadVarByStrId(T, g_strids.contents, &v_c)) { result = -1; break; }
			u4c clen = 0;
			(void)Byond_ReadList(&v_c, NULL, &clen);
			if (clen > 0) {
				CByondValue stack_c[32];
				CByondValue *carr = (clen <= 32u) ? stack_c : (CByondValue *)malloc((size_t)clen * sizeof(CByondValue));
				if (!carr) {
					dec_ref_val(&v_c);
					result = -1;
					break;
				}
				u4c rclen = clen;
				if (!Byond_ReadList(&v_c, carr, &rclen)) {
					if (carr != stack_c) free(carr);
					dec_ref_val(&v_c);
					result = -1;
					break;
				}
				uint64_t t_key = byond_ref_key(T);
				uint32_t want_mark = base_mark + idx;
				uint32_t tile_cnt = 0u;
				int mark_ok = 1;
				int bail = 0;
				for (u4c k = 0; k < rclen; k++) {
					const CByondValue *am = &carr[k];
					uint64_t am_key = byond_ref_key(am);
					if (am_key == 0ULL || refmap_has(&aboard, am_key)) continue;

					CByondValue v_loc;
					ByondValue_Clear(&v_loc);
					if (!Byond_ReadVarByStrId(am, g_strids.loc, &v_loc)) { bail = 1; break; }
					int same_loc = (byond_ref_key(&v_loc) == t_key) ? 1 : 0;
					dec_ref_val(&v_loc);
					if (!same_loc) continue;

					CByondValue v_at;
					ByondValue_Clear(&v_at);
					if (!Byond_ReadVarByStrId(am, g_strids.type, &v_at)) { bail = 1; break; }
					uint64_t am_tk = byond_ref_key(&v_at);
					dec_ref_val(&v_at);
					if (is_am_ignored_type(am, am_tk, &ign_types, NULL, &ign_sub_cache)) continue;

					if (ByondValue_IsType(am, "/mob")) { bail = 1; break; }

					tile_cnt++;
					CByondValue v_gm;
					ByondValue_Clear(&v_gm);
					if (!Byond_ReadVarByStrId(am, g_strids.ground_mark, &v_gm)) { bail = 1; break; }
					uint32_t gm = val_to_u32(&v_gm);
					dec_ref_val(&v_gm);
					if (gm != want_mark) mark_ok = 0;
				}
				dec_ref_array(carr, rclen);
				if (carr != stack_c) free(carr);
				dec_ref_val(&v_c);
				if (bail) { result = -1; break; }
				total_things += tile_cnt;
				if (made_has && !has_saved[idx] && (!mark_ok || (int32_t)tile_cnt != made_cnt[idx])) {
					result = 0;
					break;
				}
			} else {
				dec_ref_val(&v_c);
				if (made_has && !has_saved[idx] && made_cnt[idx] != 0) {
					result = 0;
					break;
				}
			}

			int has_floor = 0, laid_changed = 0;
			if (!turf_floor_status(T, &has_floor, &laid_changed)) { result = -1; break; }
			CByondValue v_tt;
			ByondValue_Clear(&v_tt);
			if (!Byond_ReadVarByStrId(T, g_strids.type, &v_tt)) { result = -1; break; }
			int same_type = (byond_ref_key(&v_tt) == byond_ref_key(&exp_types[idx - 1u])) ? 1 : 0;
			dec_ref_val(&v_tt);
			if (!same_type || laid_changed) {
				result = has_saved[idx] ? -1 : 0;
				break;
			}
		}
		if (result == 1 && total_things != exp_things) {
			result = 0;
		}
	}

	refmap_free(&ign_types); refmap_free(&aboard); refmap_free(&ign_sub_cache);
	free(has_saved); free(made_cnt);
	dec_ref_array(turfs, r_tlen); free(turfs);
	dec_ref_array(exp_types, r_elen); free(exp_types);
	return ret_num_val((float)result);
}

/* Bulk C draw_floors() 8-neighbor edge scan:
 * returns list(update_turfs, override_turfs, unknown_turfs) or null. */
OW_EXPORT CByondValue scan_floor_edges(u4c n, CByondValue v[]) {
	if (n < 4 || !ByondValue_IsList(&v[0]) || !init_bridge_strids()) return ret_null_val();
	uint32_t across = arg_to_u32(n, v, 1);
	if (across < 3u || across > 128u) return ret_null_val();
	uint32_t expect_len = across * across;

	u4c glen = 0;
	(void)Byond_ReadList(&v[0], NULL, &glen);
	if (glen != expect_len) return ret_null_val();

	CByondValue *grid = (CByondValue *)malloc((size_t)glen * sizeof(CByondValue));
	if (!grid) return ret_null_val();
	u4c rglen = glen;
	int ok_g = Byond_ReadList(&v[0], grid, &rglen) ? 1 : 0;
	if (!ok_g || rglen != expect_len) {
		if (ok_g) dec_ref_array(grid, rglen);
		free(grid);
		return ret_null_val();
	}

	uint64_t filler_key = byond_ref_key(&v[2]);
	RefMap floor_info, is_floor_cache;
	RefMapEntry s_fi[128], s_fc[64];
	refmap_init_empty(&floor_info); refmap_init_empty(&is_floor_cache);

	uint64_t *kinds = (uint64_t *)malloc((size_t)expect_len * sizeof(uint64_t));
	CByondValue *upd = (CByondValue *)malloc((size_t)expect_len * sizeof(CByondValue));
	CByondValue *ovr = (CByondValue *)malloc((size_t)expect_len * sizeof(CByondValue));
	CByondValue *unk = (CByondValue *)malloc((size_t)expect_len * sizeof(CByondValue));

	int ok = (kinds && upd && ovr && unk)
		&& refmap_load_num_map(&floor_info, &v[3], s_fi, 128u)
		&& refmap_alloc(&is_floor_cache, 32u, s_fc, 64u);

	uint32_t upd_n = 0u, ovr_n = 0u, unk_n = 0u;
	if (ok) {
		for (uint32_t i = 0; i < expect_len; i++) {
			if (ByondValue_IsNull(&grid[i])) {
				kinds[i] = filler_key;
				continue;
			}
			CByondValue v_tt;
			ByondValue_Clear(&v_tt);
			if (Byond_ReadVarByStrId(&grid[i], g_strids.type, &v_tt)) {
				kinds[i] = byond_ref_key(&v_tt);
				dec_ref_val(&v_tt);
			} else {
				kinds[i] = filler_key;
			}
		}

		for (uint32_t y = 1u; y <= across - 2u; y++) {
			uint32_t row = y * across;
			for (uint32_t x = 1u; x <= across - 2u; x++) {
				uint32_t at = row + x;
				const CByondValue *T = &grid[at];
				if (ByondValue_IsNull(T)) continue;
				uint64_t kind = kinds[at];
				if (kind == filler_key) continue;

				uint32_t finfo = 0u;
				int known = refmap_get(&floor_info, kind, &finfo);
				if (!known) {
					uint32_t is_fl = 0u;
					if (!refmap_get(&is_floor_cache, kind, &is_fl)) {
						is_fl = ByondValue_IsType(T, "/turf/floor") ? 1u : 0u;
						refmap_put(&is_floor_cache, kind, is_fl);
					}
					if (!is_fl) continue;
					unk[unk_n++] = *T;
					continue;
				}

				/* Known floor_info entry: verify flooring state. */
				CByondValue v_fl;
				ByondValue_Clear(&v_fl);
				if (!Byond_ReadVarByStrId(T, g_strids.flooring, &v_fl)) continue;
				int needs_draw = 0;
				if (!ByondValue_IsNull(&v_fl)) {
					CByondValue v_flt, v_init;
					ByondValue_Clear(&v_flt); ByondValue_Clear(&v_init);
					if (Byond_ReadVarByStrId(&v_fl, g_strids.type, &v_flt)
						&& Byond_ReadVarByStrId(T, g_strids.initial_flooring, &v_init)) {
						if (byond_ref_key(&v_flt) != byond_ref_key(&v_init)) {
							needs_draw = 1;
						}
					} else {
						needs_draw = 1;
					}
					dec_ref_val(&v_flt);
					dec_ref_val(&v_init);
					dec_ref_val(&v_fl);
				} else {
					dec_ref_val(&v_fl);
					CByondValue v_st;
					ByondValue_Clear(&v_st);
					if (Byond_ReadVarByStrId(T, g_strids.flooring_stripped, &v_st)) {
						int stripped = ByondValue_IsTrue(&v_st) ? 1 : 0;
						dec_ref_val(&v_st);
						if (stripped) continue;
					}
					if (finfo == 0u) continue;
				}

				if (!needs_draw) {
					if (g_strids.decals != 0xffffu) {
						CByondValue v_d; ByondValue_Clear(&v_d);
						if (Byond_ReadVarByStrId(T, g_strids.decals, &v_d)) {
							if (ByondValue_IsTrue(&v_d)) needs_draw = 1;
							dec_ref_val(&v_d);
						}
					}
					if (!needs_draw && g_strids.weather_snow != 0xffffu) {
						CByondValue v_w; ByondValue_Clear(&v_w);
						if (Byond_ReadVarByStrId(T, g_strids.weather_snow, &v_w)) {
							if (ByondValue_IsTrue(&v_w)) needs_draw = 1;
							dec_ref_val(&v_w);
						}
					}
					if (!needs_draw && g_strids.broken != 0xffffu) {
						CByondValue v_b; ByondValue_Clear(&v_b);
						if (Byond_ReadVarByStrId(T, g_strids.broken, &v_b)) {
							if (!ByondValue_IsNull(&v_b)) needs_draw = 1;
							dec_ref_val(&v_b);
						}
					}
					if (!needs_draw && g_strids.burnt != 0xffffu) {
						CByondValue v_b; ByondValue_Clear(&v_b);
						if (Byond_ReadVarByStrId(T, g_strids.burnt, &v_b)) {
							if (!ByondValue_IsNull(&v_b)) needs_draw = 1;
							dec_ref_val(&v_b);
						}
					}
					if (!needs_draw && g_strids.radiation != 0xffffu) {
						CByondValue v_r; ByondValue_Clear(&v_r);
						if (Byond_ReadVarByStrId(T, g_strids.radiation, &v_r)) {
							if (ByondValue_IsNum(&v_r) && ByondValue_GetNum(&v_r) > 15.0f) needs_draw = 1;
							dec_ref_val(&v_r);
						}
					}
				}

				if (!needs_draw && (finfo & 2u)) {
					uint64_t k;
					if (((k = kinds[at - 1u]) != kind && k != filler_key)
						|| ((k = kinds[at + 1u]) != kind && k != filler_key)
						|| ((k = kinds[at - across]) != kind && k != filler_key)
						|| ((k = kinds[at + across]) != kind && k != filler_key)
						|| ((k = kinds[at - across - 1u]) != kind && k != filler_key)
						|| ((k = kinds[at - across + 1u]) != kind && k != filler_key)
						|| ((k = kinds[at + across - 1u]) != kind && k != filler_key)
						|| ((k = kinds[at + across + 1u]) != kind && k != filler_key)) {
						needs_draw = 1;
					}
				}

				if (needs_draw) {
					upd[upd_n++] = *T;
				} else if (g_strids.flooring_override != 0xffffu && g_strids.set_update_icon != 0xffffu) {
					CByondValue v_fo;
					ByondValue_Clear(&v_fo);
					if (Byond_ReadVarByStrId(T, g_strids.flooring_override, &v_fo)) {
						int has_fo = ByondValue_IsTrue(&v_fo) ? 1 : 0;
						dec_ref_val(&v_fo);
						if (has_fo) {
							CByondValue v_su;
							ByondValue_Clear(&v_su);
							int is_set = 0;
							if (Byond_ReadVarByStrId(T, g_strids.set_update_icon, &v_su)) {
								is_set = ByondValue_IsTrue(&v_su) ? 1 : 0;
								dec_ref_val(&v_su);
							}
							if (!is_set) ovr[ovr_n++] = *T;
						}
					}
				}
			}
		}
	}

	CByondValue res;
	ByondValue_Clear(&res);
	if (ok) {
		CByondValue parts[3];
		ByondValue_Clear(&parts[0]); ByondValue_Clear(&parts[1]); ByondValue_Clear(&parts[2]);
		if (make_val_byond_list(upd, upd_n, &parts[0])
			&& make_val_byond_list(ovr, ovr_n, &parts[1])
			&& make_val_byond_list(unk, unk_n, &parts[2])) {
			(void)make_val_byond_list(parts, 3u, &res);
		}
		dec_ref_array(parts, 3u);
	}

	refmap_free(&floor_info);
	refmap_free(&is_floor_cache);
	free(kinds); free(upd); free(ovr); free(unk);
	dec_ref_array(grid, rglen);
	free(grid);
	return res;
}

/* ---------- Direct Zero-String-Table C JSON Decoder & Binary SPK Meta Decoder ---------- */

typedef struct {
	const char *s;
	size_t      len;
	size_t      pos;
} JsonReader;

static void jr_skip_ws(JsonReader *jr) {
	while (jr->pos < jr->len) {
		char c = jr->s[jr->pos];
		if (c == ' ' || c == '\t' || c == '\r' || c == '\n') jr->pos++;
		else break;
	}
}

static int jr_hex4(const char *p, uint32_t *out) {
	uint32_t v = 0u;
	for (int i = 0; i < 4; i++) {
		char c = p[i];
		v <<= 4u;
		if (c >= '0' && c <= '9') v |= (uint32_t)(c - '0');
		else if (c >= 'a' && c <= 'f') v |= (uint32_t)(c - 'a' + 10);
		else if (c >= 'A' && c <= 'F') v |= (uint32_t)(c - 'A' + 10);
		else return 0;
	}
	*out = v;
	return 1;
}

static int jr_append_utf8(char **buf, size_t *len, size_t *cap, int *heap, uint32_t cp) {
	char tmp[4];
	size_t n = 0;
	if (cp < 0x80u) {
		tmp[0] = (char)cp; n = 1;
	} else if (cp < 0x800u) {
		tmp[0] = (char)(0xc0u | (cp >> 6));
		tmp[1] = (char)(0x80u | (cp & 0x3fu));
		n = 2;
	} else if (cp < 0x10000u) {
		tmp[0] = (char)(0xe0u | (cp >> 12));
		tmp[1] = (char)(0x80u | ((cp >> 6) & 0x3fu));
		tmp[2] = (char)(0x80u | (cp & 0x3fu));
		n = 3;
	} else {
		tmp[0] = (char)(0xf0u | (cp >> 18));
		tmp[1] = (char)(0x80u | ((cp >> 12) & 0x3fu));
		tmp[2] = (char)(0x80u | ((cp >> 6) & 0x3fu));
		tmp[3] = (char)(0x80u | (cp & 0x3fu));
		n = 4;
	}
	if (*len + n + 1u > *cap) {
		size_t ncap = (*cap) * 2u;
		while (ncap < *len + n + 1u) ncap *= 2u;
		if (ncap > OW_MAX_SQUARE_BYTES + 16u) return 0;
		char *p;
		if (*heap) {
			p = (char *)realloc(*buf, ncap);
		} else {
			p = (char *)malloc(ncap);
			if (p && *len > 0) memcpy(p, *buf, *len);
		}
		if (!p) return 0;
		*buf = p;
		*cap = ncap;
		*heap = 1;
	}
	memcpy(*buf + *len, tmp, n);
	*len += n;
	(*buf)[*len] = '\0';
	return 1;
}

static int jr_parse_string_val(JsonReader *jr, CByondValue *out, int *out_needs_decref) {
	if (jr->pos >= jr->len || jr->s[jr->pos] != '"') return 0;
	jr->pos++;
	/* Fast scan when there are no escapes. */
	size_t start = jr->pos;
	int has_esc = 0;
	while (jr->pos < jr->len) {
		unsigned char c = (unsigned char)jr->s[jr->pos];
		if (c == '"') break;
		if (c == '\\') { has_esc = 1; break; }
		if (c < 0x20u) return 0;
		jr->pos++;
	}
	if (!has_esc) {
		if (jr->pos >= jr->len || jr->s[jr->pos] != '"') return 0;
		size_t slen = jr->pos - start;
		jr->pos++;
		char sbuf[512];
		char *dst = (slen < sizeof(sbuf)) ? sbuf : (char *)malloc(slen + 1u);
		if (!dst) return 0;
		if (slen > 0) memcpy(dst, jr->s + start, slen);
		dst[slen] = '\0';
		set_str_reuse(out, dst, out_needs_decref);
		if (dst != sbuf) free(dst);
		return 1;
	}

	/* Slow path with JSON escapes. */
	jr->pos = start;
	char sbuf[512];
	char *buf = sbuf;
	size_t cap = sizeof(sbuf);
	size_t blen = 0;
	int heap = 0;
	buf[0] = '\0';
	while (jr->pos < jr->len) {
		unsigned char c = (unsigned char)jr->s[jr->pos++];
		if (c == '"') {
			set_str_reuse(out, buf, out_needs_decref);
			if (heap) free(buf);
			return 1;
		}
		if (c < 0x20u) { if (heap) free(buf); return 0; }
		if (c == '\\') {
			if (jr->pos >= jr->len) { if (heap) free(buf); return 0; }
			char e = jr->s[jr->pos++];
			uint32_t cp = 0u;
			switch (e) {
				case '"':  cp = '"'; break;
				case '\\': cp = '\\'; break;
				case '/':  cp = '/'; break;
				case 'b':  cp = '\b'; break;
				case 'f':  cp = '\f'; break;
				case 'n':  cp = '\n'; break;
				case 'r':  cp = '\r'; break;
				case 't':  cp = '\t'; break;
				case 'u': {
					if (jr->pos + 4u > jr->len || !jr_hex4(jr->s + jr->pos, &cp)) { if (heap) free(buf); return 0; }
					jr->pos += 4u;
					if (cp >= 0xd800u && cp <= 0xdbffu && jr->pos + 6u <= jr->len
						&& jr->s[jr->pos] == '\\' && jr->s[jr->pos + 1u] == 'u') {
						uint32_t low = 0u;
						if (jr_hex4(jr->s + jr->pos + 2u, &low) && low >= 0xdc00u && low <= 0xdfffu) {
							jr->pos += 6u;
							cp = 0x10000u + (((cp - 0xd800u) << 10) | (low - 0xdc00u));
						}
					}
					break;
				}
				default:
					if (heap) free(buf);
					return 0;
			}
			if (!jr_append_utf8(&buf, &blen, &cap, &heap, cp)) { if (heap) free(buf); return 0; }
		} else {
			if (blen + 2u > cap) {
				if (!jr_append_utf8(&buf, &blen, &cap, &heap, c)) { if (heap) free(buf); return 0; }
			} else {
				buf[blen++] = (char)c;
				buf[blen] = '\0';
			}
		}
	}
	if (heap) free(buf);
	return 0;
}

static int jr_parse_val(JsonReader *jr, CByondValue *out, int *out_needs_decref, int depth) {
	if (depth > 16) return 0;
	jr_skip_ws(jr);
	if (jr->pos >= jr->len) return 0;
	char c = jr->s[jr->pos];

	if (c == '"') {
		return jr_parse_string_val(jr, out, out_needs_decref);
	}
	if (c == '{') {
		jr->pos++;
		CByondValue obj;
		ByondValue_Clear(&obj);
		if (!Byond_CreateList(&obj)) return 0;
		jr_skip_ws(jr);
		if (jr->pos < jr->len && jr->s[jr->pos] == '}') {
			jr->pos++;
			*out = obj;
			*out_needs_decref = 1;
			return 1;
		}
		for (;;) {
			jr_skip_ws(jr);
			CByondValue key, val;
			ByondValue_Clear(&key); ByondValue_Clear(&val);
			int k_dec = 0, v_dec = 0;
			if (!jr_parse_string_val(jr, &key, &k_dec)) {
				ByondValue_DecRef(&obj);
				return 0;
			}
			jr_skip_ws(jr);
			if (jr->pos >= jr->len || jr->s[jr->pos] != ':') {
				if (k_dec) ByondValue_DecRef(&key);
				ByondValue_DecRef(&obj);
				return 0;
			}
			jr->pos++;
			if (!jr_parse_val(jr, &val, &v_dec, depth + 1)) {
				if (k_dec) ByondValue_DecRef(&key);
				ByondValue_DecRef(&obj);
				return 0;
			}
			bool wok = Byond_WriteListIndex(&obj, &key, &val);
			if (k_dec) ByondValue_DecRef(&key);
			if (v_dec) ByondValue_DecRef(&val);
			if (!wok) {
				ByondValue_DecRef(&obj);
				return 0;
			}
			jr_skip_ws(jr);
			if (jr->pos >= jr->len) { ByondValue_DecRef(&obj); return 0; }
			if (jr->s[jr->pos] == '}') {
				jr->pos++;
				*out = obj;
				*out_needs_decref = 1;
				return 1;
			}
			if (jr->s[jr->pos] != ',') { ByondValue_DecRef(&obj); return 0; }
			jr->pos++;
		}
	}
	if (c == '[') {
		jr->pos++;
		jr_skip_ws(jr);
		if (jr->pos < jr->len && jr->s[jr->pos] == ']') {
			jr->pos++;
			ByondValue_Clear(out);
			if (!Byond_CreateList(out)) return 0;
			*out_needs_decref = 1;
			return 1;
		}
		uint32_t cap = 16u;
		uint32_t cnt = 0u;
		CByondValue *elems = (CByondValue *)malloc((size_t)cap * sizeof(CByondValue));
		uint8_t *decs = (uint8_t *)malloc((size_t)cap);
		if (!elems || !decs) { free(elems); free(decs); return 0; }
		int ok = 1;
		for (;;) {
			if (cnt == cap) {
				uint32_t ncap = cap * 2u;
				if (ncap > 65536u) { ok = 0; break; }
				CByondValue *ne = (CByondValue *)realloc(elems, (size_t)ncap * sizeof(CByondValue));
				uint8_t *nd = (uint8_t *)realloc(decs, (size_t)ncap);
				if (!ne || !nd) {
					if (ne) elems = ne;
					if (nd) decs = nd;
					ok = 0;
					break;
				}
				elems = ne;
				decs = nd;
				cap = ncap;
			}
			int v_dec = 0;
			ByondValue_Clear(&elems[cnt]);
			if (!jr_parse_val(jr, &elems[cnt], &v_dec, depth + 1)) { ok = 0; break; }
			decs[cnt] = (uint8_t)v_dec;
			cnt++;
			jr_skip_ws(jr);
			if (jr->pos >= jr->len) { ok = 0; break; }
			if (jr->s[jr->pos] == ']') { jr->pos++; break; }
			if (jr->s[jr->pos] != ',') { ok = 0; break; }
			jr->pos++;
		}
		CByondValue arr;
		ByondValue_Clear(&arr);
		if (ok) {
			if (!Byond_CreateListLen(&arr, cnt) || !Byond_WriteList(&arr, elems, cnt)) {
				dec_ref_val(&arr);
				ok = 0;
			}
		}
		for (uint32_t i = 0; i < cnt; i++) {
			if (decs[i]) ByondValue_DecRef(&elems[i]);
		}
		free(elems);
		free(decs);
		if (!ok) return 0;
		*out = arr;
		*out_needs_decref = 1;
		return 1;
	}
	if (c == 'n' && jr->pos + 4u <= jr->len && memcmp(jr->s + jr->pos, "null", 4u) == 0) {
		jr->pos += 4u;
		ByondValue_Clear(out);
		*out_needs_decref = 0;
		return 1;
	}
	if (c == 't' && jr->pos + 4u <= jr->len && memcmp(jr->s + jr->pos, "true", 4u) == 0) {
		jr->pos += 4u;
		ByondValue_Clear(out);
		ByondValue_SetNum(out, 1.0f);
		*out_needs_decref = 0;
		return 1;
	}
	if (c == 'f' && jr->pos + 5u <= jr->len && memcmp(jr->s + jr->pos, "false", 5u) == 0) {
		jr->pos += 5u;
		ByondValue_Clear(out);
		ByondValue_SetNum(out, 0.0f);
		*out_needs_decref = 0;
		return 1;
	}
	if (c == '-' || (c >= '0' && c <= '9')) {
		const char *start = jr->s + jr->pos;
		char *ep = NULL;
		double d = strtod(start, &ep);
		if (!ep || ep == start || (size_t)(ep - jr->s) > jr->len) return 0;
		jr->pos = (size_t)(ep - jr->s);
		ByondValue_Clear(out);
		ByondValue_SetNum(out, (float)d);
		*out_needs_decref = 0;
		return 1;
	}
	return 0;
}

/* Reads square cx, cy JSON from 64-bit KKV WAL and decodes directly to a DM list in C (zero whole-square string interning). */
OW_EXPORT CByondValue get_square_list(u4c n, CByondValue v[]) {
	if (!g_conn.alive || n < 2) return ret_null_val();
	uint8_t req[8];
	wr_u32(req + 0, arg_to_u32(n, v, 0));
	wr_u32(req + 4, arg_to_u32(n, v, 1));
	uint8_t st = 0;
	uint8_t *body = NULL;
	uint32_t blen = 0;
	int ok = sidecar_rpc(OW_OP_GET_SQUARE, req, 8u, &st, &body, &blen);
	if (!ok || st != OW_STATUS_OK || !body || blen == 0) {
		sidecar_reply_free(body);
		return ret_null_val();
	}
	JsonReader jr = { (const char *)body, (size_t)blen, 0u };
	CByondValue root;
	ByondValue_Clear(&root);
	int r_dec = 0;
	int parsed = jr_parse_val(&jr, &root, &r_dec, 0);
	if (parsed) {
		jr_skip_ws(&jr);
		if (jr.pos != jr.len || !ByondValue_IsList(&root)) {
			if (r_dec) ByondValue_DecRef(&root);
			ByondValue_Clear(&root);
			parsed = 0;
		}
	}
	sidecar_reply_free(body);
	return parsed ? root : ret_null_val();
}

/* Fetches binary PZMC metadata via OW_OP_SPK_SQUARE_META_BIN and builds list("t"=..., "r"=..., "p"=...) directly in C. */
OW_EXPORT CByondValue spk_square_meta_list(u4c n, CByondValue v[]) {
	if (!g_conn.alive || n < 2) return ret_null_val();
	uint8_t req[8];
	wr_u32(req + 0, arg_to_u32(n, v, 0));
	wr_u32(req + 4, arg_to_u32(n, v, 1));
	uint8_t st = 0;
	uint8_t *body = NULL;
	uint32_t blen = 0;
	int ok = sidecar_rpc(OW_OP_SPK_SQUARE_META_BIN, req, 8u, &st, &body, &blen);
	if (!ok || st != OW_STATUS_OK || !body || blen < 1029u) {
		sidecar_reply_free(body);
		return ret_null_val();
	}

	uint8_t has_roof = body[1024];
	size_t pos = 1025u;
	if (has_roof) {
		if (blen < pos + 1024u + 4u) {
			sidecar_reply_free(body);
			return ret_null_val();
		}
		pos += 1024u;
	}
	if (blen < pos + 4u) {
		sidecar_reply_free(body);
		return ret_null_val();
	}
	uint32_t prop_count = rd_u32(body + pos);
	pos += 4u;
	if (prop_count > 8192u || (size_t)blen < pos + (size_t)prop_count * 8u) {
		sidecar_reply_free(body);
		return ret_null_val();
	}

	CByondValue res;
	ByondValue_Clear(&res);
	if (!Byond_CreateList(&res)) {
		sidecar_reply_free(body);
		return ret_null_val();
	}

	int built = 1;
	/* "t" -> 1024-char terrain strip */
	{
		char t_str[1025];
		memcpy(t_str, body, 1024u);
		t_str[1024] = '\0';
		CByondValue kt, vt;
		int kt_d = 0, vt_d = 0;
		set_str_reuse(&kt, "t", &kt_d);
		set_str_reuse(&vt, t_str, &vt_d);
		if (!Byond_WriteListIndex(&res, &kt, &vt)) built = 0;
		if (kt_d) ByondValue_DecRef(&kt);
		if (vt_d) ByondValue_DecRef(&vt);
	}
	/* Optional "r" -> 1024-char roof strip */
	if (built && has_roof) {
		char r_str[1025];
		memcpy(r_str, body + 1025u, 1024u);
		r_str[1024] = '\0';
		CByondValue kr, vr;
		int kr_d = 0, vr_d = 0;
		set_str_reuse(&kr, "r", &kr_d);
		set_str_reuse(&vr, r_str, &vr_d);
		if (!Byond_WriteListIndex(&res, &kr, &vr)) built = 0;
		if (kr_d) ByondValue_DecRef(&kr);
		if (vr_d) ByondValue_DecRef(&vr);
	}
	/* "p" -> list of 6-element numeric prop records */
	if (built) {
		CByondValue p_list;
		ByondValue_Clear(&p_list);
		if (prop_count == 0u) {
			if (!Byond_CreateList(&p_list)) built = 0;
		} else {
			CByondValue *p_items = (CByondValue *)malloc((size_t)prop_count * sizeof(CByondValue));
			if (!p_items) {
				built = 0;
			} else {
				uint32_t made_p = 0u;
				for (uint32_t i = 0; i < prop_count; i++) {
					const uint8_t *rp = body + pos + (size_t)i * 8u;
					uint32_t nums[6];
					nums[0] = (uint32_t)rd_u16(rp + 0);
					nums[1] = (uint32_t)rd_u16(rp + 2);
					nums[2] = (uint32_t)rp[4];
					nums[3] = (uint32_t)rp[5];
					nums[4] = (uint32_t)rp[6];
					nums[5] = (uint32_t)rp[7];
					if (!make_u32_byond_list(nums, 6u, &p_items[i])) {
						built = 0;
						break;
					}
					made_p++;
				}
				if (built) {
					if (!Byond_CreateListLen(&p_list, prop_count) || !Byond_WriteList(&p_list, p_items, prop_count)) {
						dec_ref_val(&p_list);
						built = 0;
					}
				}
				dec_ref_array(p_items, made_p);
				free(p_items);
			}
		}
		if (built) {
			CByondValue kp;
			int kp_d = 0;
			set_str_reuse(&kp, "p", &kp_d);
			if (!Byond_WriteListIndex(&res, &kp, &p_list)) built = 0;
			if (kp_d) ByondValue_DecRef(&kp);
			ByondValue_DecRef(&p_list);
		}
	}

	sidecar_reply_free(body);
	if (!built) {
		ByondValue_DecRef(&res);
		return ret_null_val();
	}
	return res;
}

static uint32_t ow_ref_ground_hash(uint32_t seed, uint32_t a, uint32_t b, uint32_t salt) {
	uint64_t v = (uint64_t)seed % 65521ULL;
	v = (v * 251ULL + (uint64_t)a) % 65521ULL;
	v = (v * 251ULL + (uint64_t)b) % 65521ULL;
	v = (v * 251ULL + (uint64_t)salt) % 65521ULL;
	uint64_t m1 = v % 4093ULL;
	v = ((m1 * m1) % 65521ULL + v * 7ULL) % 65521ULL;
	uint64_t m2 = v % 4091ULL;
	v = ((m2 * m2) % 65521ULL + v * 11ULL + 17ULL) % 65521ULL;
	return (uint32_t)v;
}

/* Protocol rev 5: 64-bit Sapphire batched ground_hash RPC: sim_hash_batch(seed, salt, flat_ab_pairs_list) -> list of u32 hashes */
OW_EXPORT CByondValue sim_hash_batch(u4c n, CByondValue v[]) {
	if (!g_conn.alive || n < 3 || !ByondValue_IsList(&v[2])) return ret_null_val();
	uint32_t seed_v = arg_to_u32(n, v, 0);
	uint32_t salt_v = arg_to_u32(n, v, 1);
	u4c llen = 0;
	(void)Byond_ReadList(&v[2], NULL, &llen);
	if (llen == 0 || (llen & 1u) != 0u || llen > 32768u) return ret_null_val();
	CByondValue *items = (CByondValue *)malloc((size_t)llen * sizeof(CByondValue));
	if (!items) return ret_null_val();
	if (!Byond_ReadList(&v[2], items, &llen)) {
		free(items);
		return ret_null_val();
	}
	uint32_t count = (uint32_t)(llen / 2u);
	uint32_t req_len = 12u + count * 8u;
	uint8_t *req = (uint8_t *)malloc(req_len);
	if (!req) {
		dec_ref_array(items, llen);
		free(items);
		return ret_null_val();
	}
	wr_u32(req + 0, seed_v);
	wr_u32(req + 4, salt_v);
	wr_u32(req + 8, count);
	for (uint32_t i = 0; i < count; i++) {
		wr_u32(req + 12u + i * 8u,      val_to_u32(&items[i * 2u]));
		wr_u32(req + 12u + i * 8u + 4u, val_to_u32(&items[i * 2u + 1u]));
	}
	dec_ref_array(items, llen);
	free(items);

	uint8_t st = 0;
	uint8_t *body = NULL;
	uint32_t blen = 0;
	int ok = sidecar_rpc(OW_OP_SIM_HASH_BATCH, req, req_len, &st, &body, &blen);
	free(req);
	if (!ok || st != OW_STATUS_OK || !body || blen != count * 4u) {
		sidecar_reply_free(body);
		return ret_null_val();
	}
	uint32_t *out_nums = (uint32_t *)malloc((size_t)count * sizeof(uint32_t));
	if (!out_nums) {
		sidecar_reply_free(body);
		return ret_null_val();
	}
	for (uint32_t i = 0; i < count; i++) {
		out_nums[i] = rd_u32(body + i * 4u);
	}
	sidecar_reply_free(body);
	CByondValue res;
	int built = make_u32_byond_list(out_nums, count, &res);
	free(out_nums);
	return built ? res : ret_null_val();
}

/* Protocol rev 5: In-process C fast-path computing 1,024-tile draw_country(S) codes & flora kinds in-place into codes_list & props_list.
 * Args: country_square(seed, cx, cy, left, bottom, codes_list, props_list, flora_palette_list) -> 1 on success, 0 on fallback.
 * Matches DM IEEE-754 single-precision float arithmetic in county.dm:draw_country() bit-for-bit.
 */
OW_EXPORT CByondValue country_square(u4c n, CByondValue v[]) {
	if (n < 8 || !ByondValue_IsList(&v[5]) || !ByondValue_IsList(&v[6]) || !ByondValue_IsList(&v[7])) {
		return ret_num_val(0.0f);
	}
	uint32_t seed = arg_to_u32(n, v, 0);
	uint32_t cx   = arg_to_u32(n, v, 1);
	uint32_t cy   = arg_to_u32(n, v, 2);
	uint32_t left = arg_to_u32(n, v, 3);
	uint32_t bot  = arg_to_u32(n, v, 4);

	u4c pal_len = 0;
	(void)Byond_ReadList(&v[7], NULL, &pal_len);
	if (pal_len < 6u) {
		return ret_num_val(0.0f);
	}
	CByondValue *pal = (CByondValue *)malloc((size_t)pal_len * sizeof(CByondValue));
	if (!pal) return ret_num_val(0.0f);
	if (!Byond_ReadList(&v[7], pal, &pal_len)) {
		free(pal);
		return ret_num_val(0.0f);
	}
	/* Palette layout:
	 * pal[0] = /obj/structure/wild/tree/live_tree
	 * pal[1] = /obj/structure/wild/tree/live_tree/pine
	 * pal[2] = /obj/structure/wild/bush
	 * pal[3] = /obj/structure/wild/berrybush
	 * pal[4] = /obj/structure/wild/tallgrass
	 * pal[5..pal_len-1] = outbreak_wild_plants() (1..plants_len)
	 */
	uint32_t plants_len = (uint32_t)(pal_len - 5u);

	const uint32_t PATCH = 64u;
	uint32_t over   = left / PATCH;
	uint32_t up     = bot / PATCH;
	uint32_t part_x = left % PATCH;
	uint32_t part_y = bot % PATCH;

	float sw     = (float)(ow_ref_ground_hash(seed, over,      up,      90u) % 100u);
	float se     = (float)(ow_ref_ground_hash(seed, over + 1u, up,      90u) % 100u);
	float nw     = (float)(ow_ref_ground_hash(seed, over,      up + 1u, 90u) % 100u);
	float ne     = (float)(ow_ref_ground_hash(seed, over + 1u, up + 1u, 90u) % 100u);
	float wet_sw = (float)(ow_ref_ground_hash(seed, over,      up,      91u) % 100u);
	float wet_se = (float)(ow_ref_ground_hash(seed, over + 1u, up,      91u) % 100u);
	float wet_nw = (float)(ow_ref_ground_hash(seed, over,      up + 1u, 91u) % 100u);
	float wet_ne = (float)(ow_ref_ground_hash(seed, over + 1u, up + 1u, 91u) % 100u);

	float max_wet = wet_sw;
	if (wet_se > max_wet) max_wet = wet_se;
	if (wet_nw > max_wet) max_wet = wet_nw;
	if (wet_ne > max_wet) max_wet = wet_ne;
	int may_be_wet = (max_wet > 84.0f) ? 1 : 0;

	uint32_t roll = ow_ref_ground_hash(seed, cx, cy, 92u);
	CByondValue codes_out[1024];
	CByondValue props_out[1024];
	uint32_t idx = 0u;

	for (uint32_t y = 1u; y <= 32u; y++) {
		float share_y   = (float)(part_y + y) / 64.0f;
		float west      = sw + (nw - sw) * share_y;
		float slope     = (se + (ne - se) * share_y - west) / 64.0f;
		float wet_west  = wet_sw + (wet_nw - wet_sw) * share_y;
		float wet_slope = (wet_se + (wet_ne - wet_se) * share_y - wet_west) / 64.0f;
		for (uint32_t x = 1u; x <= 32u; x++) {
			ByondValue_Clear(&props_out[idx]);
			roll = (roll * 241u + 17u) % 65521u;
			if (may_be_wet) {
				float wet = wet_west + wet_slope * (float)(part_x + x);
				if (wet > 81.0f) {
					ByondValue_SetNum(&codes_out[idx], (wet > 84.0f) ? 27.0f : 28.0f);
					idx++;
					continue;
				}
			}
			ByondValue_SetNum(&codes_out[idx], 26.0f);
			float woods = west + slope * (float)(part_x + x);
			float chance = (float)(roll % 1000u);
			if (woods > 48.0f) {
				float trees = (woods - 48.0f) * 8.0f;
				if (trees > 240.0f) trees = 240.0f;
				if (chance < trees) {
					props_out[idx] = ((roll % 7u) < 2u) ? pal[1] : pal[0];
				} else if (chance < trees + 25.0f) {
					props_out[idx] = pal[2];
				} else if (chance < trees + 31.0f) {
					props_out[idx] = pal[3];
				} else if (chance < trees + 39.0f) {
					uint32_t pidx = ((roll / 11u) % plants_len);
					props_out[idx] = pal[5u + pidx];
				}
			} else if (chance < 14.0f) {
				props_out[idx] = pal[4];
			} else if (chance < 20.0f) {
				props_out[idx] = pal[2];
			} else if (chance < 23.0f) {
				props_out[idx] = pal[0];
			}
			idx++;
		}
	}

	int ok = Byond_WriteList(&v[5], codes_out, 1024u) && Byond_WriteList(&v[6], props_out, 1024u);
	dec_ref_array(pal, pal_len);
	free(pal);
	return ret_num_val(ok ? 1.0f : 0.0f);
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
	if (!sidecar_rpc(OW_OP_SPK_SQUARE_META_BIN, sreq, 8u, &st, &body, &blen) || st != OW_STATUS_OK
		|| blen < 2053u || body[1024] != 1u
		|| body[8u * 32u + 8u] != (uint8_t)('@' + 9u)
		|| body[9u * 32u + 9u] != (uint8_t)('@' + 8u)
		|| rd_u32(body + 2049u) == 0u
		|| blen != 2053u + rd_u32(body + 2049u) * 8u
		|| rd_u16(body + 2053u) == 0u) {
		fprintf(stderr, "FAIL: spk_square_meta_bin st=%u len=%u\n", (unsigned)st, (unsigned)blen);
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

	/* 5. Protocol rev 5 OW_OP_SIM_HASH_BATCH over 32-bit <-> 64-bit IPC */
	{
		uint8_t hbreq[12u + 3u * 8u];
		wr_u32(hbreq + 0, 777u);
		wr_u32(hbreq + 4, 92u);
		wr_u32(hbreq + 8, 3u);
		wr_u32(hbreq + 12, 10u); wr_u32(hbreq + 16, 20u);
		wr_u32(hbreq + 20, 311u); wr_u32(hbreq + 24, 240u);
		wr_u32(hbreq + 28, 623u); wr_u32(hbreq + 32, 503u);
		if (!sidecar_rpc(OW_OP_SIM_HASH_BATCH, hbreq, sizeof(hbreq), &st, &body, &blen) || st != OW_STATUS_OK || blen != 12u) {
			fprintf(stderr, "FAIL: ipc sim_hash_batch st=%u len=%u\n", (unsigned)st, (unsigned)blen);
			sidecar_reply_free(body);
			return 1;
		}
		const uint32_t exp_a[3] = { 10u, 311u, 623u };
		const uint32_t exp_b[3] = { 20u, 240u, 503u };
		for (int hi = 0; hi < 3; hi++) {
			uint64_t ref = 777ULL % 65521ULL;
			ref = (ref * 251ULL + exp_a[hi]) % 65521ULL;
			ref = (ref * 251ULL + exp_b[hi]) % 65521ULL;
			ref = (ref * 251ULL + 92ULL) % 65521ULL;
			uint64_t m1 = ref % 4093ULL;
			ref = ((m1 * m1) % 65521ULL + ref * 7ULL) % 65521ULL;
			uint64_t m2 = ref % 4091ULL;
			ref = ((m2 * m2) % 65521ULL + ref * 11ULL + 17ULL) % 65521ULL;
			if (rd_u32(body + hi * 4) != (uint32_t)ref) {
				fprintf(stderr, "FAIL: ipc sim_hash_batch[%d]=%u expected %u\n", hi, (unsigned)rd_u32(body + hi * 4), (unsigned)ref);
				sidecar_reply_free(body);
				return 1;
			}
		}
		sidecar_reply_free(body);
	}

	sidecar_stop();
	printf("PASS 32-bit shim <-> 64-bit Sapphire sidecar IPC verified! (320KB+1.5MB+4MB round-trip=%lluus)\n", (unsigned long long)t_ipc_us);
	return 0;
}

#endif
