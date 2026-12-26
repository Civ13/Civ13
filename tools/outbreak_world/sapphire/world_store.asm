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

export ow_hm_init, function
export ow_hm_get, function
export ow_hm_put, function
export ow_hm_remove, function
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
export ow_hottest_scan, function

alias ow_hm_init = hm.init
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

contract ow_dead_sum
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

// ow_hottest_scan(req: *const OwHotScanReq) -> u64 packed (best_heat << 32) | (best_cx << 16) | best_cy
align 16
ow_hottest_scan:
	do
		let req_in @ abi.arg0
		let heat_arr @ abi.s0, width_sq @ abi.s1, best_h @ abi.s2, best_xy @ abi.s3
		let x0_v @ abi.s4
		let row_y @ abi.arg1, col_x @ abi.arg2, y1_v @ abi.arg3
		let x1_v @ abi.t0, cell_v @ abi.t1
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
				col_x = x0_v
				while col_x <=u x1_v do
					cell_v = row_y
					cell_v *= width_sq
					cell_v += col_x
					cell_v = mem32[heat_arr + cell_v * 4]
					if cell_v >u best_h then
						best_h = cell_v
						best_xy = col_x
						best_xy <<= 16
						best_xy |= row_y
					end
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
end
