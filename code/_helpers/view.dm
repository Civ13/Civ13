/// Returns a list of the view width and height for a view setting that is a number or a WxH text.
/proc/getviewsize(view)
	if(isnum(view))
		var/totalviewrange = (view < 0 ? -1 : 1) + 2 * view
		return list(totalviewrange, totalviewrange)
	else
		var/list/viewrangelist = splittext_char(view,"x")
		return list(text2num(viewrangelist[1]), text2num(viewrangelist[2]))


