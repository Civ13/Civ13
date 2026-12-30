// tools/outbreak_world/sapphire/world_store.asm
// 64-bit portable Sapphire object library for the Civ13 Outbreak world sidecar.
// Targets: win64_x64 (COFF64 .obj) and sysv_x64 (ELF64 .o).
// Provides contract-verified C-ABI wrappers around Sapphire stdlib HashMap, LZ4,
// CRC32C, BLAKE3, and SPK archive reader/builder, plus 64-bit spatial sim kernels.

import "std/mem.asm" as smem
import "std/hash/crc32c.asm" as crc32c
import "std/crypto/blake3.asm" as blake3
import "std/compress/lz4.asm" as lz4
import "std/compress/zstd.asm" as zstd
import "std/compress/corphish.asm" as crph
import "std/ds/hashmap.asm" as hm
import "std/storage/spk.asm" as spk

struct OwLz4DecompressReq, layout=c
	src:     u64
	src_len: u64
	dst:     u64
	dst_cap: u64
	out_len: u64
end
assert OwLz4DecompressReq.SIZE == 40
assert OwLz4DecompressReq.src == 0
assert OwLz4DecompressReq.src_len == 8
assert OwLz4DecompressReq.dst == 16
assert OwLz4DecompressReq.dst_cap == 24
assert OwLz4DecompressReq.out_len == 32

struct OwHotScanReq, layout=c
	heat:     u64
	width_sq: u32
	x0:       u32
	y0:       u32
	x1:       u32
	y1:       u32
	_pad0:    u32
end
assert OwHotScanReq.SIZE == 32
assert OwHotScanReq.heat == 0
assert OwHotScanReq.width_sq == 8
assert OwHotScanReq.x0 == 12
assert OwHotScanReq.y0 == 16
assert OwHotScanReq.x1 == 20
assert OwHotScanReq.y1 == 24

struct OwHeatDecayReq, layout=c
	heat:         u64
	ts:           u64
	inv_half_q32: u64
	max_dt:       u32
	now_ds:       u32
	min_keep:     u32
	width_sq:     u32
	x0:           u32
	y0:           u32
	x1:           u32
	y1:           u32
	_pad0:        u64
end
assert OwHeatDecayReq.SIZE == 64
assert OwHeatDecayReq.heat == 0
assert OwHeatDecayReq.ts == 8
assert OwHeatDecayReq.inv_half_q32 == 16
assert OwHeatDecayReq.max_dt == 24
assert OwHeatDecayReq.now_ds == 28
assert OwHeatDecayReq.min_keep == 32
assert OwHeatDecayReq.width_sq == 36
assert OwHeatDecayReq.x0 == 40
assert OwHeatDecayReq.y0 == 44
assert OwHeatDecayReq.x1 == 48
assert OwHeatDecayReq.y1 == 52

struct OwHordePullReq, layout=c
	dead:      u64
	width_sq:  u32
	height_sq: u32
	center_x:  u32
	center_y:  u32
	rings:     u32
	share_q16: u32
end
assert OwHordePullReq.SIZE == 32
assert OwHordePullReq.dead == 0
assert OwHordePullReq.width_sq == 8
assert OwHordePullReq.height_sq == 12
assert OwHordePullReq.center_x == 16
assert OwHordePullReq.center_y == 20
assert OwHordePullReq.rings == 24
assert OwHordePullReq.share_q16 == 28

struct OwDeadReturnReq, layout=c
	dead_moved: u64
	heat_milli: u64
	home_mask:  u64
	total_sq:   u64
	return_q16: u32
	rng_state:  u32
end
assert OwDeadReturnReq.SIZE == 40
assert OwDeadReturnReq.dead_moved == 0
assert OwDeadReturnReq.heat_milli == 8
assert OwDeadReturnReq.home_mask == 16
assert OwDeadReturnReq.total_sq == 24
assert OwDeadReturnReq.return_q16 == 32
assert OwDeadReturnReq.rng_state == 36

struct OwHashBatchReq, layout=c
	ab_pairs:   u64
	out_hashes: u64
	count:      u64
	seed:       u32
	salt:       u32
end
assert OwHashBatchReq.SIZE == 32
assert OwHashBatchReq.ab_pairs == 0
assert OwHashBatchReq.out_hashes == 8
assert OwHashBatchReq.count == 16
assert OwHashBatchReq.seed == 24
assert OwHashBatchReq.salt == 28

export ow_hm_init, function
export ow_hm_get, function
export ow_hm_put, function
export ow_hm_remove, function
export ow_hm_clear, function
export ow_hm_next_entry, function
export ow_hm_rehash, function
export ow_lz4_compress_bound, function
export ow_lz4_compress, function
export ow_lz4_decompress, function
export ow_crc32c_hash, function
export ow_crc32c_update, function
export ow_spk_validate, function
export ow_spk_get_dir, function
export ow_spk_get_blob, function
export ow_spk_find, function
export ow_spk_slice_raw, function
export ow_spk_read_range, function
export ow_spk_build_init, function
export ow_spk_build_add, function
export ow_spk_build_finish, function
export ow_dead_sum, function
export ow_dead_range_sum, function
export ow_dead_sum_rect, function
export ow_dead_delta_sum, function
export ow_dead_come_back, function
export ow_hottest_scan, function
export ow_heat_decay_rect, function
export ow_heat_decay_batch, function
export ow_horde_pull_ring, function
export ow_ground_hash_batch, function

alias ow_dead_sum_rect = ow_dead_range_sum
alias ow_heat_decay_batch = ow_heat_decay_rect

alias ow_hm_init = hm.init
alias ow_hm_clear = hm.clear
alias ow_hm_next_entry = hm.next_entry
alias ow_hm_rehash = hm.rehash
alias ow_lz4_compress_bound = lz4.compress_bound
alias ow_crc32c_hash = crc32c.hash
alias ow_crc32c_update = crc32c.update
alias ow_spk_validate = spk.spk_validate
alias ow_spk_get_dir = spk.spk_get_dir
alias ow_spk_get_blob = spk.spk_get_blob
alias ow_spk_find = spk.spk_find
alias ow_spk_slice_raw = spk.spk_slice_raw
alias ow_spk_read_range = spk.spk_read_range
alias ow_spk_build_init = spk.spk_build_init
alias ow_spk_build_add = spk.spk_build_add
alias ow_spk_build_finish = spk.spk_build_finish

contract ow_hm_get
	inputs    abi.arg0, abi.arg1, abi.arg2
	outputs   abi.ret0
	clobbers  abi.volatile_gp, abi.lr, flags
	stack_max 160
	stack_net 0
end

contract ow_hm_put
	inputs    abi.arg0, abi.arg1, abi.arg2
	outputs   abi.ret0
	clobbers  abi.volatile_gp, abi.lr, flags
	stack_max 160
	stack_net 0
end

contract ow_hm_remove
	inputs    abi.arg0, abi.arg1
	outputs   abi.ret0
	clobbers  abi.volatile_gp, abi.lr, flags
	stack_max 160
	stack_net 0
end

contract ow_lz4_compress
	inputs    abi.arg0, abi.arg1
	outputs   abi.ret0
	clobbers  abi.volatile_gp, abi.lr, flags
	stack_max 192
	stack_net 0
end

contract ow_lz4_decompress
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  abi.volatile_gp, abi.lr, flags
	stack_max 128
	stack_net 0
end

contract _ow_shr64
	inputs    abi.arg0, abi.arg1
	outputs   abi.ret0
	clobbers  abi.arg0, abi.arg3, flags
	stack_max 0
	stack_net 0
end

contract _ow_pull_step
	inputs    abi.arg0, abi.arg1, abi.arg2, abi.arg3
	outputs   abi.ret0
	clobbers  abi.arg3, abi.t0, abi.t1, flags
	stack_max 0
	stack_net 0
end

contract ow_dead_sum
	inputs    abi.arg0, abi.arg1
	outputs   abi.ret0
	clobbers  abi.volatile_gp, flags
	stack_max 0
	stack_net 0
end

contract ow_dead_range_sum
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  abi.volatile_gp, flags
	stack_max 64
	stack_net 0
end

contract ow_dead_delta_sum
	inputs    abi.arg0, abi.arg1
	outputs   abi.ret0
	clobbers  abi.volatile_gp, flags
	stack_max 0
	stack_net 0
end

contract ow_hottest_scan
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  abi.volatile_gp, flags
	stack_max 64
	stack_net 0
end

contract ow_heat_decay_rect
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  abi.volatile_gp, abi.lr, flags
	stack_max 192
	stack_net 0
end

contract ow_horde_pull_ring
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  abi.volatile_gp, abi.lr, flags
	stack_max 192
	stack_net 0
end

contract ow_dead_come_back
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  abi.volatile_gp, flags
	stack_max 128
	stack_net 0
end

contract ow_ground_hash_batch
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  abi.volatile_gp, flags
	stack_max 128
	stack_net 0
end

region text, exec, align=16
	emit_once smem.text
	emit_once crc32c.text
	emit_once blake3.text
	emit_once lz4.text
	emit_once zstd.text
	emit_once crph.text
	emit_once hm.text
	emit_once spk.text
align 16
	emit_once crph.rodata
	emit_once crc32c.rodata

align 16
_ow_decay_lut:
	dword 65536, 65359, 65182, 65006, 64830, 64655, 64480, 64306
	dword 64132, 63958, 63785, 63613, 63441, 63269, 63098, 62928
	dword 62757, 62588, 62419, 62250, 62081, 61914, 61746, 61579
	dword 61413, 61247, 61081, 60916, 60751, 60587, 60423, 60260
	dword 60097, 59934, 59772, 59611, 59449, 59289, 59128, 58968
	dword 58809, 58650, 58491, 58333, 58176, 58018, 57861, 57705
	dword 57549, 57393, 57238, 57083, 56929, 56775, 56622, 56468
	dword 56316, 56163, 56012, 55860, 55709, 55558, 55408, 55258
	dword 55109, 54960, 54811, 54663, 54515, 54368, 54221, 54074
	dword 53928, 53782, 53637, 53492, 53347, 53203, 53059, 52916
	dword 52773, 52630, 52488, 52346, 52204, 52063, 51922, 51782
	dword 51642, 51502, 51363, 51224, 51085, 50947, 50810, 50672
	dword 50535, 50399, 50262, 50126, 49991, 49856, 49721, 49586
	dword 49452, 49319, 49185, 49052, 48920, 48787, 48655, 48524
	dword 48393, 48262, 48131, 48001, 47871, 47742, 47613, 47484
	dword 47356, 47228, 47100, 46973, 46846, 46719, 46593, 46467
	dword 46341, 46216, 46091, 45966, 45842, 45718, 45594, 45471
	dword 45348, 45225, 45103, 44981, 44859, 44738, 44617, 44497
	dword 44376, 44256, 44137, 44017, 43898, 43780, 43661, 43543
	dword 43425, 43308, 43191, 43074, 42958, 42841, 42726, 42610
	dword 42495, 42380, 42265, 42151, 42037, 41923, 41810, 41697
	dword 41584, 41472, 41360, 41248, 41136, 41025, 40914, 40804
	dword 40693, 40583, 40473, 40364, 40255, 40146, 40037, 39929
	dword 39821, 39714, 39606, 39499, 39392, 39286, 39180, 39074
	dword 38968, 38863, 38757, 38653, 38548, 38444, 38340, 38236
	dword 38133, 38030, 37927, 37824, 37722, 37620, 37518, 37417
	dword 37316, 37215, 37114, 37014, 36914, 36814, 36715, 36615
	dword 36516, 36417, 36319, 36221, 36123, 36025, 35928, 35831
	dword 35734, 35637, 35541, 35445, 35349, 35253, 35158, 35063
	dword 34968, 34874, 34779, 34685, 34591, 34498, 34405, 34312
	dword 34219, 34126, 34034, 33942, 33850, 33759, 33667, 33576
	dword 33486, 33395, 33305, 33215, 33125, 33035, 32946, 32857
	assert $ - _ow_decay_lut == 256 * 4

	align 16
ow_hm_get:
	do
		let out_ptr @ abi.s0
		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2
		let r0 @ abi.ret0, r1 @ abi.ret1
		frame save abi.s0, abi.lr, align 16
			out_ptr = a2
			invoke hm.get
			if out_ptr ~= 0 then
				mem64[out_ptr] = r0
			end
			r0 = r1
		end
		ret
	end

align 16
ow_hm_put:
	do
		let r0 @ abi.ret0, r1 @ abi.ret1
		frame save abi.lr, align 16
			invoke hm.put
			r0 = r1
		end
		ret
	end

align 16
ow_hm_remove:
	do
		let r0 @ abi.ret0, r1 @ abi.ret1
		frame save abi.lr, align 16
			invoke hm.remove
			r0 = r1
		end
		ret
	end

align 16
ow_lz4_compress:
	do
		let out_ptr @ abi.s0
		let a0 @ abi.arg0, a1 @ abi.arg1
		let r0 @ abi.ret0, r1 @ abi.ret1
		frame save abi.s0, abi.lr, align 16
			out_ptr = a1
			invoke lz4.compress_cfg
			if out_ptr ~= 0 then
				mem64[out_ptr] = r0
			end
			r0 = r1
		end
		ret
	end

align 16
ow_lz4_decompress:
	do
		let out_ptr @ abi.s0
		let req_ptr @ abi.t0
		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3
		let r0 @ abi.ret0, r1 @ abi.ret1
		frame save abi.s0, abi.lr, align 16
			req_ptr = a0
			out_ptr = mem64[req_ptr + OwLz4DecompressReq.out_len]
			a0 = mem64[req_ptr + OwLz4DecompressReq.src]
			a1 = mem64[req_ptr + OwLz4DecompressReq.src_len]
			a2 = mem64[req_ptr + OwLz4DecompressReq.dst]
			a3 = mem64[req_ptr + OwLz4DecompressReq.dst_cap]
			invoke lz4.decompress
			if out_ptr ~= 0 then
				mem64[out_ptr] = r0
			end
			r0 = r1
		end
		ret
	end

// _ow_shr64(val: u64, shift: u64) -> u64
align 16
_ow_shr64:
	do
		let val @ abi.arg0, cnt @ abi.arg1
		let res @ abi.ret0
		if_arch x86_64
			mov @res, @val
			mov rcx, @cnt
			shr @res, cl
		elseif_arch aarch64
			lsr @res, @val, @cnt
		end
		ret
	end

// _ow_pull_step(dead_arr: *u32, src_idx: u64, dst_idx: u64, share_q16: u64) -> u64 moved
align 16
_ow_pull_step:
	do
		let dead_arr @ abi.arg0, src_idx @ abi.arg1, dst_idx @ abi.arg2, share_q @ abi.arg3
		let cnt @ abi.t0, mv @ abi.t1
		let r0 @ abi.ret0
		cnt = mem32[dead_arr + src_idx * 4]
		if cnt == 0 then
			r0 = 0
			ret
		end
		mv = cnt
		mv *= share_q
		share_q = 32768
		mv += share_q
		mv >>= 16
		if mv >u cnt then
			mv = cnt
		end
		if mv == 0 then
			r0 = 0
			ret
		end
		cnt -= mv
		mem32[dead_arr + src_idx * 4] = cnt:32
		cnt = mem32[dead_arr + dst_idx * 4]
		cnt += mv
		mem32[dead_arr + dst_idx * 4] = cnt:32
		r0 = mv
		ret
	end

// ow_dead_sum(counts: *const u32, len: usize) -> u64
align 16
ow_dead_sum:
	do
		let ptr_in @ abi.arg0, count @ abi.arg1
		let acc @ abi.arg2, idx @ abi.t0, item @ abi.t1
		let r0 @ abi.ret0
		acc = 0
		if ptr_in == 0 then
			goto .done
		end
		idx = 0
		while idx <u count do
			item = mem32[ptr_in + idx * 4]
			acc += item
			idx += 1
		end
		.done:
		r0 = acc
		ret
	end

// ow_dead_range_sum(req: *const OwHotScanReq) -> u64 sum of u32 grid in [x0..x1] x [y0..y1]
align 16
ow_dead_range_sum:
	do
		let req_in @ abi.arg0
		let arr @ abi.s0, width_sq @ abi.s1, acc @ abi.s2, x0_v @ abi.s3
		let row_y @ abi.arg1, col_x @ abi.arg2, y1_v @ abi.arg3
		let x1_v @ abi.t0, cell_idx @ abi.t1
		let r0 @ abi.ret0
		frame save abi.s0, abi.s1, abi.s2, abi.s3, align 16
			acc = 0
			if req_in == 0 then
				goto .done
			end
			arr = mem64[req_in + OwHotScanReq.heat]
			if arr == 0 then
				goto .done
			end
			width_sq = mem32[req_in + OwHotScanReq.width_sq]
			x0_v = mem32[req_in + OwHotScanReq.x0]
			row_y = mem32[req_in + OwHotScanReq.y0]
			x1_v = mem32[req_in + OwHotScanReq.x1]
			y1_v = mem32[req_in + OwHotScanReq.y1]
			while row_y <=u y1_v do
				cell_idx = row_y
				cell_idx *= width_sq
				cell_idx += x0_v
				col_x = x0_v
				while col_x <=u x1_v do
					r0 = mem32[arr + cell_idx * 4]
					acc += r0
					cell_idx += 1
					col_x += 1
				end
				row_y += 1
			end
			.done:
			r0 = acc
		end
		ret
	end

// ow_dead_delta_sum(deltas: *const i32, len: usize) -> i64
align 16
ow_dead_delta_sum:
	do
		let ptr_in @ abi.arg0, count @ abi.arg1
		let acc @ abi.arg2, idx @ abi.t0, item @ abi.t1
		let r0 @ abi.ret0
		acc = 0
		if ptr_in == 0 then
			goto .done
		end
		idx = 0
		while idx <u count do
			item = mem32[ptr_in + idx * 4]
			item <<= 32
			item >>>= 32
			acc += item
			idx += 1
		end
		.done:
		r0 = acc
		ret
	end

// ow_hottest_scan(req: *const OwHotScanReq) -> u64 packed (best_heat << 32) | (best_cx << 16) | best_cy
align 16
ow_hottest_scan:
	do
		let req_in @ abi.arg0
		let heat_arr @ abi.s0, width_sq @ abi.s1, best_h @ abi.s2, best_xy @ abi.s3
		let x0_v @ abi.s4
		let row_y @ abi.arg1, col_x @ abi.arg2, y1_v @ abi.arg3
		let x1_v @ abi.t0, cell_idx @ abi.t1
		let r0 @ abi.ret0
		frame save abi.s0, abi.s1, abi.s2, abi.s3, abi.s4, align 16
			if req_in == 0 then
				r0 = 0
				goto .done
			end
			heat_arr = mem64[req_in + OwHotScanReq.heat]
			if heat_arr == 0 then
				r0 = 0
				goto .done
			end
			width_sq = mem32[req_in + OwHotScanReq.width_sq]
			x0_v = mem32[req_in + OwHotScanReq.x0]
			row_y = mem32[req_in + OwHotScanReq.y0]
			x1_v = mem32[req_in + OwHotScanReq.x1]
			y1_v = mem32[req_in + OwHotScanReq.y1]
			best_h = 0
			best_xy = 0
			while row_y <=u y1_v do
				cell_idx = row_y
				cell_idx *= width_sq
				cell_idx += x0_v
				col_x = x0_v
				while col_x <=u x1_v do
					r0 = mem32[heat_arr + cell_idx * 4]
					if r0 >u best_h then
						best_h = r0
						best_xy = col_x
						best_xy <<= 16
						best_xy |= row_y
					end
					cell_idx += 1
					col_x += 1
				end
				row_y += 1
			end
			r0 = best_h
			r0 <<= 32
			r0 |= best_xy
			.done:
		end
		ret
	end

// ow_heat_decay_rect(req: *const OwHeatDecayReq) -> u64 count of surviving hot cells
align 16
ow_heat_decay_rect:
	do
		let req_in @ abi.arg0
		let a0 @ abi.arg0, a1 @ abi.arg1
		let t0 @ abi.t0, t1 @ abi.t1
		let r0 @ abi.ret0
		let heat_arr @ abi.s0, ts_arr @ abi.s1, row_y @ abi.s2, col_x @ abi.s3, cur_idx @ abi.s4
		frame save abi.s0, abi.s1, abi.s2, abi.s3, abi.s4, abi.lr, locals(inv_half: u64, max_dt: u64, now_ds: u64, min_keep: u64, width_sq: u64, x0_v: u64, x1_v: u64, y1_v: u64, lut_p: u64, live_cnt: u64), align 16
			if req_in == 0 then
				r0 = 0
				goto .done
			end
			heat_arr = mem64[req_in + OwHeatDecayReq.heat]
			ts_arr = mem64[req_in + OwHeatDecayReq.ts]
			if heat_arr == 0 then
				r0 = 0
				goto .done
			end
			if ts_arr == 0 then
				r0 = 0
				goto .done
			end
			t0 = mem64[req_in + OwHeatDecayReq.inv_half_q32]
			mem64[stack + frame.inv_half] = t0
			t0 = mem32[req_in + OwHeatDecayReq.max_dt]
			mem64[stack + frame.max_dt] = t0
			t0 = mem32[req_in + OwHeatDecayReq.now_ds]
			mem64[stack + frame.now_ds] = t0
			t0 = mem32[req_in + OwHeatDecayReq.min_keep]
			mem64[stack + frame.min_keep] = t0
			t0 = mem32[req_in + OwHeatDecayReq.width_sq]
			mem64[stack + frame.width_sq] = t0
			t0 = mem32[req_in + OwHeatDecayReq.x0]
			mem64[stack + frame.x0_v] = t0
			row_y = mem32[req_in + OwHeatDecayReq.y0]
			t0 = mem32[req_in + OwHeatDecayReq.x1]
			mem64[stack + frame.x1_v] = t0
			t0 = mem32[req_in + OwHeatDecayReq.y1]
			mem64[stack + frame.y1_v] = t0
			addr @t0, _ow_decay_lut
			mem64[stack + frame.lut_p] = t0
			t0 = 0
			mem64[stack + frame.live_cnt] = t0

			.row_loop:
			t0 = mem64[stack + frame.y1_v]
			if row_y >u t0 then
				goto .finished
			end
			cur_idx = row_y
			t0 = mem64[stack + frame.width_sq]
			cur_idx *= t0
			col_x = mem64[stack + frame.x0_v]
			cur_idx += col_x

			.col_loop:
			t0 = mem64[stack + frame.x1_v]
			if col_x >u t0 then
				goto .next_row
			end
			a0 = mem32[heat_arr + cur_idx * 4]
			if a0 ~= 0 then
				a1 = mem32[ts_arr + cur_idx * 4]
				t0 = mem64[stack + frame.now_ds]
				if a1 <u t0 then
					t0 -= a1
					t1 = mem64[stack + frame.max_dt]
					if t0 >=u t1 then
						a0 = 0
					else
						t1 = mem64[stack + frame.inv_half]
						t0 *= t1
						t0 >>= 32
						a1 = t0
						a1 >>= 8
						if a1 >=u 31 then
							a0 = 0
						else
							t0 &= 255
							t1 = mem64[stack + frame.lut_p]
							t0 = mem32[t1 + t0 * 4]
							a0 *= t0
							a0 >>= 16
							if a1 ~= 0 then
								invoke _ow_shr64
								a0 = r0
							end
						end
					end
					t0 = mem64[stack + frame.min_keep]
					if a0 <u t0 then
						a0 = 0
					end
					mem32[heat_arr + cur_idx * 4] = a0:32
					t0 = mem64[stack + frame.now_ds]
					mem32[ts_arr + cur_idx * 4] = t0:32
				else
					t0 = mem64[stack + frame.min_keep]
					if a0 <u t0 then
						a0 = 0
						mem32[heat_arr + cur_idx * 4] = a0:32
					end
				end
				if a0 ~= 0 then
					t0 = mem64[stack + frame.live_cnt]
					t0 += 1
					mem64[stack + frame.live_cnt] = t0
				end
			end
			col_x += 1
			cur_idx += 1
			goto .col_loop

			.next_row:
			row_y += 1
			goto .row_loop

			.finished:
			r0 = mem64[stack + frame.live_cnt]
			.done:
		end
		ret
	end

// ow_horde_pull_ring(req: *const OwHordePullReq) -> u64 total dead moved inward
align 16
ow_horde_pull_ring:
	do
		let req_in @ abi.arg0
		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3
		let t0 @ abi.t0, t1 @ abi.t1
		let r0 @ abi.ret0
		let dead_arr @ abi.s0, width_sq @ abi.s1, ring @ abi.s2, iter @ abi.s3, total_mv @ abi.s4
		frame save abi.s0, abi.s1, abi.s2, abi.s3, abi.s4, abi.lr, locals(height_sq: u64, center_x: u64, center_y: u64, max_rings: u64, share_q: u64, x_min: u64, x_max: u64, iy_min: u64, iy_max: u64, edge_y: u64, edge_x: u64), align 16
			total_mv = 0
			if req_in == 0 then
				goto .done
			end
			dead_arr = mem64[req_in + OwHordePullReq.dead]
			if dead_arr == 0 then
				goto .done
			end
			width_sq = mem32[req_in + OwHordePullReq.width_sq]
			t0 = mem32[req_in + OwHordePullReq.height_sq]
			if width_sq == 0 then
				goto .done
			end
			if t0 == 0 then
				goto .done
			end
			mem64[stack + frame.height_sq] = t0
			t0 = mem32[req_in + OwHordePullReq.center_x]
			if t0 >=u width_sq then
				goto .done
			end
			mem64[stack + frame.center_x] = t0
			t0 = mem32[req_in + OwHordePullReq.center_y]
			t1 = mem64[stack + frame.height_sq]
			if t0 >=u t1 then
				goto .done
			end
			mem64[stack + frame.center_y] = t0
			t0 = mem32[req_in + OwHordePullReq.rings]
			mem64[stack + frame.max_rings] = t0
			t0 = mem32[req_in + OwHordePullReq.share_q16]
			mem64[stack + frame.share_q] = t0

			ring = 1
			.ring_loop:
			t0 = mem64[stack + frame.max_rings]
			if ring >u t0 then
				goto .done
			end

			// Compute clamped x_min, x_max for this ring
			t0 = mem64[stack + frame.center_x]
			if t0 >u ring then
				t1 = t0
				t1 -= ring
			else
				t1 = 0
			end
			mem64[stack + frame.x_min] = t1

			t1 = t0
			t1 += ring
			if t1 >=u width_sq then
				t1 = width_sq
				t1 -= 1
			end
			mem64[stack + frame.x_max] = t1

			// 1. South edge: y = center_y - ring (if center_y >= ring)
			t0 = mem64[stack + frame.center_y]
			if t0 >=u ring then
				t0 -= ring
				mem64[stack + frame.edge_y] = t0
				iter = mem64[stack + frame.x_min]
				.south_loop:
				t0 = mem64[stack + frame.x_max]
				if iter >u t0 then
					goto .south_done
				end
				// src = edge_y * width_sq + iter; dst = (edge_y + 1) * width_sq + iter + sign(cx - iter)
				a1 = mem64[stack + frame.edge_y]
				a1 *= width_sq
				a1 += iter
				a2 = a1
				a2 += width_sq
				t0 = mem64[stack + frame.center_x]
				if iter <u t0 then
					a2 += 1
				elseif iter >u t0 then
					a2 -= 1
				end
				a0 = dead_arr
				a3 = mem64[stack + frame.share_q]
				invoke _ow_pull_step
				total_mv += r0
				iter += 1
				goto .south_loop
				.south_done:
			end

			// 2. North edge: y = center_y + ring (if center_y + ring < height_sq)
			t0 = mem64[stack + frame.center_y]
			t0 += ring
			t1 = mem64[stack + frame.height_sq]
			if t0 <u t1 then
				mem64[stack + frame.edge_y] = t0
				iter = mem64[stack + frame.x_min]
				.north_loop:
				t0 = mem64[stack + frame.x_max]
				if iter >u t0 then
					goto .north_done
				end
				a1 = mem64[stack + frame.edge_y]
				a1 *= width_sq
				a1 += iter
				a2 = a1
				a2 -= width_sq
				t0 = mem64[stack + frame.center_x]
				if iter <u t0 then
					a2 += 1
				elseif iter >u t0 then
					a2 -= 1
				end
				a0 = dead_arr
				a3 = mem64[stack + frame.share_q]
				invoke _ow_pull_step
				total_mv += r0
				iter += 1
				goto .north_loop
				.north_done:
			end

			// Compute interior Y range excluding corners already moved on south/north edges
			t0 = mem64[stack + frame.center_y]
			if t0 >=u ring then
				t1 = t0
				t1 -= ring
				t1 += 1
			else
				t1 = 0
			end
			mem64[stack + frame.iy_min] = t1

			t1 = t0
			t1 += ring
			t0 = mem64[stack + frame.height_sq]
			if t1 <u t0 then
				t1 -= 1
			else
				t1 = t0
				t1 -= 1
			end
			mem64[stack + frame.iy_max] = t1

			t0 = mem64[stack + frame.iy_min]
			if t0 <=u t1 then
				// 3. West edge: x = center_x - ring (if center_x >= ring)
				t0 = mem64[stack + frame.center_x]
				if t0 >=u ring then
					t0 -= ring
					mem64[stack + frame.edge_x] = t0
					iter = mem64[stack + frame.iy_min]
					.west_loop:
					t0 = mem64[stack + frame.iy_max]
					if iter >u t0 then
						goto .west_done
					end
					a1 = iter
					a1 *= width_sq
					t0 = mem64[stack + frame.edge_x]
					a1 += t0
					a2 = a1
					a2 += 1
					t0 = mem64[stack + frame.center_y]
					if iter <u t0 then
						a2 += width_sq
					elseif iter >u t0 then
						a2 -= width_sq
					end
					a0 = dead_arr
					a3 = mem64[stack + frame.share_q]
					invoke _ow_pull_step
					total_mv += r0
					iter += 1
					goto .west_loop
					.west_done:
				end

				// 4. East edge: x = center_x + ring (if center_x + ring < width_sq)
				t0 = mem64[stack + frame.center_x]
				t0 += ring
				if t0 <u width_sq then
					mem64[stack + frame.edge_x] = t0
					iter = mem64[stack + frame.iy_min]
					.east_loop:
					t0 = mem64[stack + frame.iy_max]
					if iter >u t0 then
						goto .east_done
					end
					a1 = iter
					a1 *= width_sq
					t0 = mem64[stack + frame.edge_x]
					a1 += t0
					a2 = a1
					a2 -= 1
					t0 = mem64[stack + frame.center_y]
					if iter <u t0 then
						a2 += width_sq
					elseif iter >u t0 then
						a2 -= width_sq
					end
					a0 = dead_arr
					a3 = mem64[stack + frame.share_q]
					invoke _ow_pull_step
					total_mv += r0
					iter += 1
					goto .east_loop
					.east_done:
				end
			end

			ring += 1
			goto .ring_loop

			.done:
			r0 = total_mv
		end
		ret
	end

// ow_dead_come_back(req: *const OwDeadReturnReq) -> u64 total missing dead returned toward 0
align 16
ow_dead_come_back:
	do
		let req_in @ abi.arg0
		let moved_arr @ abi.s0, heat_arr @ abi.s1, home_arr @ abi.s2, total_sq @ abi.s3, restored @ abi.s4
		let idx @ abi.arg1, rng @ abi.arg2, ret_q @ abi.arg3
		let t0 @ abi.t0, t1 @ abi.t1
		let r0 @ abi.ret0
		frame save abi.s0, abi.s1, abi.s2, abi.s3, abi.s4, locals(lcg_mul: u64, lcg_inc: u64), align 16
			restored = 0
			if req_in == 0 then
				goto .done
			end
			moved_arr = mem64[req_in + OwDeadReturnReq.dead_moved]
			heat_arr = mem64[req_in + OwDeadReturnReq.heat_milli]
			home_arr = mem64[req_in + OwDeadReturnReq.home_mask]
			total_sq = mem64[req_in + OwDeadReturnReq.total_sq]
			ret_q = mem32[req_in + OwDeadReturnReq.return_q16]
			rng = mem32[req_in + OwDeadReturnReq.rng_state]
			if moved_arr == 0 then
				goto .done
			end
			if heat_arr == 0 then
				goto .done
			end
			if ret_q == 0 then
				goto .done
			end
			movi @t0, 1664525
			mem64[stack + frame.lcg_mul] = t0
			movi @t0, 1013904223
			mem64[stack + frame.lcg_inc] = t0
			idx = 0
			while idx <u total_sq do
				t0 = mem32[moved_arr + idx * 4]
				t0 <<= 32
				t0 >>>= 32
				if t0 <s 0 then
					t1 = mem32[heat_arr + idx * 4]
					if t1 <u 1000 then
						if home_arr ~= 0 then
							t1 = mem8[home_arr + idx]
							if t1 ~= 0 then
								goto .skip_cell
							end
						end
						// missing = -delta (positive u64)
						r0 = 0
						r0 -= t0
						t1 = r0
						t1 *= ret_q
						// whole = t1 >> 16, frac = t1 & 0xffff
						t0 = t1
						t0 >>= 16
						t1 &= 0xffff
						if t1 ~= 0 then
							// Advance deterministic 32-bit LCG for fractional rounding
							t0 = mem64[stack + frame.lcg_mul]
							rng *= t0
							t0 = mem64[stack + frame.lcg_inc]
							rng += t0
							rng <<= 32
							rng >>= 32
							t0 = r0
							t0 *= ret_q
							t0 >>= 16
							t1 <<= 16
							if rng <u t1 then
								t0 += 1
							end
						end
						if t0 >u r0 then
							t0 = r0
						end
						if t0 ~= 0 then
							r0 = mem32[moved_arr + idx * 4]
							r0 <<= 32
							r0 >>>= 32
							r0 += t0
							mem32[moved_arr + idx * 4] = r0:32
							restored += t0
						end
					end
				end
				.skip_cell:
				idx += 1
			end
			.done:
			r0 = restored
		end
		ret
	end

// ow_ground_hash_batch(req: *const OwHashBatchReq) -> u64 number of hashes computed
// Uses exact magic-multiplier reciprocal division (zero hardware DIV instructions):
//   for x < 2^33: floor(x / 65521) = (x * 4295951605) >> 48
//   for x < 65521: floor(x / 4093) = (x * 16789509)   >> 36
//   for x < 65521: floor(x / 4091) = (x * 16797717)   >> 36
align 16
ow_ground_hash_batch:
	do
		let req_in @ abi.arg0
		let pairs_arr @ abi.s0, out_arr @ abi.s1, count @ abi.s2, seed_mod @ abi.s3, salt_v @ abi.s4
		let idx @ abi.arg1, acc @ abi.arg2, m65521 @ abi.arg3
		let t0 @ abi.t0, t1 @ abi.t1
		let r0 @ abi.ret0
		frame save abi.s0, abi.s1, abi.s2, abi.s3, abi.s4, locals(m4093: u64, m4091: u64, p65521: u64), align 16
			idx = 0
			if req_in == 0 then
				goto .done
			end
			pairs_arr = mem64[req_in + OwHashBatchReq.ab_pairs]
			out_arr = mem64[req_in + OwHashBatchReq.out_hashes]
			count = mem64[req_in + OwHashBatchReq.count]
			seed_mod = mem32[req_in + OwHashBatchReq.seed]
			salt_v = mem32[req_in + OwHashBatchReq.salt]
			if pairs_arr == 0 then
				goto .done
			end
			if out_arr == 0 then
				goto .done
			end
			movi @m65521, 4295951605
			movi @t0, 16789509
			mem64[stack + frame.m4093] = t0
			movi @t0, 16797717
			mem64[stack + frame.m4091] = t0
			movi @t0, 65521
			mem64[stack + frame.p65521] = t0

			// seed_mod = seed % 65521
			r0 = mem64[stack + frame.p65521]
			t0 = seed_mod
			t0 *= m65521
			t0 >>= 48
			t0 *= r0
			seed_mod -= t0

			idx = 0
			while idx <u count do
				r0 = idx
				r0 <<= 1
				t1 = 251
				acc = seed_mod
				acc *= t1
				t0 = mem32[pairs_arr + r0 * 4]
				acc += t0
				t0 = acc
				t0 *= m65521
				t0 >>= 48
				t1 = mem64[stack + frame.p65521]
				t0 *= t1
				acc -= t0

				r0 += 1
				t1 = 251
				acc *= t1
				t0 = mem32[pairs_arr + r0 * 4]
				acc += t0
				t0 = acc
				t0 *= m65521
				t0 >>= 48
				t1 = mem64[stack + frame.p65521]
				t0 *= t1
				acc -= t0

				t1 = 251
				acc *= t1
				acc += salt_v
				t0 = acc
				t0 *= m65521
				t0 >>= 48
				t1 = mem64[stack + frame.p65521]
				t0 *= t1
				acc -= t0

				// m1 = acc % 4093
				t0 = acc
				t1 = mem64[stack + frame.m4093]
				t0 *= t1
				t0 >>= 36
				r0 = 4093
				t0 *= r0
				t1 = acc
				t1 -= t0
				t1 *= t1
				r0 = mem64[stack + frame.p65521]
				t0 = t1
				t0 *= m65521
				t0 >>= 48
				t0 *= r0
				t1 -= t0
				t0 = 7
				t0 *= acc
				t1 += t0
				acc = t1
				t1 *= m65521
				t1 >>= 48
				t1 *= r0
				acc -= t1

				// m2 = acc % 4091
				t0 = acc
				t1 = mem64[stack + frame.m4091]
				t0 *= t1
				t0 >>= 36
				r0 = 4091
				t0 *= r0
				t1 = acc
				t1 -= t0
				t1 *= t1
				r0 = mem64[stack + frame.p65521]
				t0 = t1
				t0 *= m65521
				t0 >>= 48
				t0 *= r0
				t1 -= t0
				t0 = 11
				t0 *= acc
				t1 += t0
				t1 += 17
				acc = t1
				t1 *= m65521
				t1 >>= 48
				t1 *= r0
				acc -= t1

				mem32[out_arr + idx * 4] = acc:32
				idx += 1
			end
			.done:
			r0 = idx
		end
		ret
	end
end
