// Admin memos, shown to staff at login on every region (shared_memos.dm).
/// Admin verb that writes an admin memo.
/client/proc/admin_memo_write()
	set category = "Admin"
	set name = "Write Admin Memo"
	memo_write("admin_memo", src)

/// Admin verb that shows the admin memos.
/client/proc/admin_memo_show()
	set category = "Admin"
	set name = "Show Admin Memos"
	memo_show("admin_memo", src)

/// Admin verb that deletes an admin memo.
/client/proc/admin_memo_delete()
	set category = "Admin"
	set name = "Delete Admin Memo"
	memo_delete("admin_memo", src)
