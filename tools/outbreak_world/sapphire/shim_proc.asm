// tools/outbreak_world/sapphire/shim_proc.asm
// 32-bit x86 Sapphire object library wrapping std/i386/proc.asm for outbreak_shim.
// Targets: win32_x86 (COFF32 .obj) and sysv_x86 (ELF32 PIC .o).

import "std/i386/proc.asm" as proc32

export sapphire_detached_query, function
export sapphire_spawn_detached, function
export sapphire_detached_close, function

alias sapphire_detached_query = proc32.detached_query
alias sapphire_spawn_detached = proc32.spawn_detached
alias sapphire_detached_close = proc32.detached_close

region text, exec, align=16
	emit_once proc32.text
end
