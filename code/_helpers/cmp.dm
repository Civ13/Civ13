/// Comparison proc for sorting numbers in descending order.
/proc/cmp_numeric_dsc(a,b)
	return b - a

/// Comparison proc for sorting numbers in ascending order.
/proc/cmp_numeric_asc(a,b)
	return a - b

/// Comparison proc for sorting text in ascending order.
/proc/cmp_text_asc(a,b)
	return sorttext(b,a)

/// Comparison proc for sorting text in descending order.
/proc/cmp_text_dsc(a,b)
	return sorttext(a,b)

var/atom/cmp_dist_origin=null

/datum/qdel_item
	var/name = ""
	var/qdels = 0			//Total number of times it's passed thru qdel.
	var/destroy_time = 0	//Total amount of milliseconds spent processing this type's Destroy()
	var/failures = 0		//Times it was queued for soft deletion but failed to soft delete.
	var/hard_delete_time = 0//Total amount of milliseconds spent hard deleting this type.

/datum/qdel_item/New(mytype)
	name = "[mytype]"
