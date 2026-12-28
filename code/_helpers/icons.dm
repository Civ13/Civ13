/*
IconProcs README

A BYOND library for manipulating icons and colors

by Lummox JR

version 1.0

The IconProcs library was made to make a lot of common icon operations much easier. BYOND's icon manipulation
routines are very capable but some of the advanced capabilities like using alpha transparency can be unintuitive to beginners.

CHANGING ICONS

Several new procs have been added to the /icon datum to simplify working with icons. To use them,
remember you first need to setup an /icon var like so:

var/icon/my_icon = new('iconfile.dmi')

icon/ChangeOpacity(amount = TRUE)
	A very common operation in DM is to try to make an icon more or less transparent. Making an icon more
	transparent is usually much easier than making it less so, however. This proc basically is a frontend
	for MapColors() which can change opacity any way you like, in much the same way that SetIntensity()
	can make an icon lighter or darker. If amount is 0.5, the opacity of the icon will be cut in half.
	If amount is 2, opacity is doubled and anything more than half-opaque will become fully opaque.
icon/GrayScale()
	Converts the icon to grayscale instead of a fully colored icon. Alpha values are left intact.
icon/ColorTone(tone)
	Similar to GrayScale(), this proc converts the icon to a range of black -> tone -> white, where tone is an
	RGB color (its alpha is ignored). This can be used to create a sepia tone or similar effect.
	See also the global ColorTone() proc.
icon/MinColors(icon)
	The icon is blended with a second icon where the minimum of each RGB pixel is the result.
	Transparency may increase, as if the icons were blended with ICON_ADD. You may supply a color in place of an icon.
icon/MaxColors(icon)
	The icon is blended with a second icon where the maximum of each RGB pixel is the result.
	Opacity may increase, as if the icons were blended with ICON_OR. You may supply a color in place of an icon.
icon/Opaque(background = "#000000")
	All alpha values are set to 255 throughout the icon. Transparent pixels become black, or whatever background color you specify.
icon/BecomeAlphaMask()
	You can convert a simple grayscale icon into an alpha mask to use with other icons very easily with this proc.
	The black parts become transparent, the white parts stay white, and anything in between becomes a translucent shade of white.
icon/AddAlphaMask(mask)
	The alpha values of the mask icon will be blended with the current icon. Anywhere the mask is opaque,
	the current icon is untouched. Anywhere the mask is transparent, the current icon becomes transparent.
	Where the mask is translucent, the current icon becomes more transparent.
icon/UseAlphaMask(mask, mode)
	Sometimes you may want to take the alpha values from one icon and use them on a different icon.
	This proc will do that. Just supply the icon whose alpha mask you want to use, and src will change
	so it has the same colors as before but uses the mask for opacity.

COLOR MANAGEMENT AND HSV

RGB isn't the only way to represent color. Sometimes it's more useful to work with a model called HSV, which stands for hue, saturation, and value.

	* The hue of a color describes where it is along the color wheel. It goes from red to yellow to green to
	cyan to blue to magenta and back to red.
	* The saturation of a color is how much color is in it. A color with low saturation will be more gray,
	and with no saturation at all it is a shade of gray.
	* The value of a color determines how bright it is. A high-value color is vivid, moderate value is dark,
	and no value at all is black.

Just as BYOND uses "#rrggbb" to represent RGB values, a similar format is used for HSV: "#hhhssvv". The hue is three
hex digits because it ranges from FALSE to 0x5FF.

	* FALSE to 0xFF - red to yellow
	* 0x100 to 0x1FF - yellow to green
	* 0x200 to 0x2FF - green to cyan
	* 0x300 to 0x3FF - cyan to blue
	* 0x400 to 0x4FF - blue to magenta
	* 0x500 to 0x5FF - magenta to red

Knowing this, you can figure out that red is "#000ffff" in HSV format, which is hue FALSE (red), saturation 255 (as colorful as possible),
value 255 (as bright as possible). Green is "#200ffff" and blue is "#400ffff".

More than one HSV color can match the same RGB color.

Here are some procs you can use for color management:

ReadRGB(rgb)
	Takes an RGB string like "#ffaa55" and converts it to a list such as list(255,170,85). If an RGBA format is used
	that includes alpha, the list will have a fourth item for the alpha value.
hsv(hue, sat, val, apha)
	Counterpart to rgb(), this takes the values you input and converts them to a string in "#hhhssvv" or "#hhhssvvaa"
	format. Alpha is not included in the result if null.
ReadHSV(rgb)
	Takes an HSV string like "#100FF80" and converts it to a list such as list(256,255,128). If an HSVA format is used that
	includes alpha, the list will have a fourth item for the alpha value.
RGBtoHSV(rgb)
	Takes an RGB or RGBA string like "#ffaa55" and converts it into an HSV or HSVA color such as "#080aaff".
HSVtoRGB(hsv)
	Takes an HSV or HSVA string like "#080aaff" and converts it into an RGB or RGBA color such as "#ff55aa".
BlendRGB(rgb1, rgb2, amount)
	Blends between two RGB or RGBA colors using regular RGB blending. If amount is FALSE, the first color is the result;
	if TRUE, the second color is the result. 0.5 produces an average of the two. Values outside the FALSE to TRUE range are allowed as well.
	The returned value is an RGB or RGBA color.
BlendHSV(hsv1, hsv2, amount)
	Blends between two HSV or HSVA colors using HSV blending, which tends to produce nicer results than regular RGB
	blending because the brightness of the color is left intact. If amount is FALSE, the first color is the result; if TRUE,
	the second color is the result. 0.5 produces an average of the two. Values outside the FALSE to TRUE range are allowed as well.
	The returned value is an HSV or HSVA color.
BlendRGBasHSV(rgb1, rgb2, amount)
	Like BlendHSV(), but the colors used and the return value are RGB or RGBA colors. The blending is done in HSV form.
HueToAngle(hue)
	Converts a hue to an angle range of FALSE to 360. Angle FALSE is red, 120 is green, and 240 is blue.
AngleToHue(hue)
	Converts an angle to a hue in the valid range.
RotateHue(hsv, angle)
	Takes an HSV or HSVA value and rotates the hue forward through red, green, and blue by an angle from FALSE to 360.
	(Rotating red by 60� produces yellow.) The result is another HSV or HSVA color with the same saturation and value
	as the original, but a different hue.
GrayScale(rgb)
	Takes an RGB or RGBA color and converts it to grayscale. Returns an RGB or RGBA string.
ColorTone(rgb, tone)
	Similar to GrayScale(), this proc converts an RGB or RGBA color to a range of black -> tone -> white instead of
	using strict shades of gray. The tone value is an RGB color; any alpha value is ignored.
*/



#define TO_HEX_DIGIT(n) ascii2text((n&15) + ((n&15)<10 ? 48 : 87))

icon
	proc/MakeLying()
		var/icon/I = new(src,dir=SOUTH)
		I.BecomeLying()
		return I

	proc/BecomeLying()
		Turn(90)
		Shift(SOUTH,6)
		Shift(EAST,1)

	// Multiply all alpha values by this float
	proc/ChangeOpacity(opacity = 1.0)
		MapColors(1,0,0,0, FALSE,1,0,0, FALSE,0,1,0, FALSE,0,0,opacity, FALSE,0,0,0)

	// Convert to grayscale
	proc/GrayScale()
		MapColors(0.3,0.3,0.3, 0.59,0.59,0.59, 0.11,0.11,0.11, FALSE,0,0)

	proc/ColorTone(tone)
		GrayScale()

		var/list/TONE = ReadRGB(tone)
		var/gray = round(TONE[1]*0.3 + TONE[2]*0.59 + TONE[3]*0.11, TRUE)

		var/icon/upper = (255-gray) ? new(src) : null

		if (gray)
			MapColors(255/gray,0,0, FALSE,255/gray,0, FALSE,0,255/gray, FALSE,0,0)
			Blend(tone, ICON_MULTIPLY)
		else SetIntensity(0)
		if (255-gray)
			upper.Blend(rgb(gray,gray,gray), ICON_SUBTRACT)
			upper.MapColors((255-TONE[1])/(255-gray),0,0,0, FALSE,(255-TONE[2])/(255-gray),0,0, FALSE,0,(255-TONE[3])/(255-gray),0, FALSE,0,0,0, FALSE,0,0,1)
			Blend(upper, ICON_ADD)

	// make this icon fully opaque--transparent pixels become black
	proc/Opaque(background = "#000000")
		SwapColor(null, background)
		MapColors(1,0,0,0, FALSE,1,0,0, FALSE,0,1,0, FALSE,0,0,0, FALSE,0,0,1)

	// Change a grayscale icon into a white icon where the original color becomes the alpha
	// I.e., black -> transparent, gray -> translucent white, white -> solid white
	proc/BecomeAlphaMask()
		SwapColor(null, "#000000ff")	// don't let transparent become gray
		MapColors(0,0,0,0.3, FALSE,0,0,0.59, FALSE,0,0,0.11, FALSE,0,0,0, TRUE,1,1,0)

	proc/UseAlphaMask(mask)
		Opaque()
		AddAlphaMask(mask)

	proc/AddAlphaMask(mask)
		var/icon/M = new(mask)
		M.Blend("#ffffff", ICON_SUBTRACT)
		// apply mask
		Blend(M, ICON_ADD)

/*
	HSV format is represented as "#hhhssvv" or "#hhhssvvaa"

	Hue ranges from FALSE to 0x5ff (1535)

		0x000 = red
		0x100 = yellow
		0x200 = green
		0x300 = cyan
		0x400 = blue
		0x500 = magenta

	Saturation is from FALSE to 0xff (255)

		More saturation = more color
		Less saturation = more gray

	Value ranges from FALSE to 0xff (255)

		Higher value means brighter color
 */

proc/ReadRGB(rgb)
	if (!rgb) return

	// interpret the HSV or HSVA value
	var/i=1,start=1
	if (text2ascii(rgb) == 35) ++start // skip opening #
	var/ch,which=0,r=0,g=0,b=0,alpha=0,usealpha
	var/digits=0
	for (i=start, i<=length(rgb), ++i)
		ch = text2ascii(rgb, i)
		if (ch < 48 || (ch > 57 && ch < 65) || (ch > 70 && ch < 97) || ch > 102) break
		++digits
		if (digits == 8) break

	var/single = digits < 6
	if (digits != 3 && digits != 4 && digits != 6 && digits != 8) return
	if (digits == 4 || digits == 8) usealpha = TRUE
	for (i=start, digits>0, ++i)
		ch = text2ascii(rgb, i)
		if (ch >= 48 && ch <= 57) ch -= 48
		else if (ch >= 65 && ch <= 70) ch -= 55
		else if (ch >= 97 && ch <= 102) ch -= 87
		else break
		--digits
		switch(which)
			if (0)
				r = (r << 4) | ch
				if (single)
					r |= r << 4
					++which
				else if (!(digits & TRUE)) ++which
			if (1)
				g = (g << 4) | ch
				if (single)
					g |= g << 4
					++which
				else if (!(digits & TRUE)) ++which
			if (2)
				b = (b << 4) | ch
				if (single)
					b |= b << 4
					++which
				else if (!(digits & TRUE)) ++which
			if (3)
				alpha = (alpha << 4) | ch
				if (single) alpha |= alpha << 4

	. = list(r, g, b)
	if (usealpha) . += alpha

proc/ReadHSV(hsv)
	if (!hsv) return

	// interpret the HSV or HSVA value
	var/i=1,start=1
	if (text2ascii(hsv) == 35) ++start // skip opening #
	var/ch,which=0,hue=0,sat=0,val=0,alpha=0,usealpha
	var/digits=0
	for (i=start, i<=length(hsv), ++i)
		ch = text2ascii(hsv, i)
		if (ch < 48 || (ch > 57 && ch < 65) || (ch > 70 && ch < 97) || ch > 102) break
		++digits
		if (digits == 9) break
	if (digits > 7) usealpha = TRUE
	if (digits <= 4) ++which
	if (digits <= 2) ++which
	for (i=start, digits>0, ++i)
		ch = text2ascii(hsv, i)
		if (ch >= 48 && ch <= 57) ch -= 48
		else if (ch >= 65 && ch <= 70) ch -= 55
		else if (ch >= 97 && ch <= 102) ch -= 87
		else break
		--digits
		switch(which)
			if (0)
				hue = (hue << 4) | ch
				if (digits == (usealpha ? 6 : 4)) ++which
			if (1)
				sat = (sat << 4) | ch
				if (digits == (usealpha ? 4 : 2)) ++which
			if (2)
				val = (val << 4) | ch
				if (digits == (usealpha ? 2 : FALSE)) ++which
			if (3)
				alpha = (alpha << 4) | ch

	. = list(hue, sat, val)
	if (usealpha) . += alpha

proc/HSVtoRGB(hsv)
	if (!hsv) return "#000000"
	var/list/HSV = ReadHSV(hsv)
	if (!HSV) return "#000000"

	var/hue = HSV[1]
	var/sat = HSV[2]
	var/val = HSV[3]

	// Compress hue into easier-to-manage range
	hue -= hue >> 8
	if (hue >= 0x5fa) hue -= 0x5fa

	var/hi,mid,lo,r,g,b
	hi = val
	lo = round((255 - sat) * val / 255, TRUE)
	mid = lo + round(abs(round(hue, 510) - hue) * (hi - lo) / 255, TRUE)
	if (hue >= 765)
		if (hue >= 1275)	  {r=hi;  g=lo;  b=mid}
		else if (hue >= 1020) {r=mid; g=lo;  b=hi }
		else				 {r=lo;  g=mid; b=hi }
	else
		if (hue >= 510)	   {r=lo;  g=hi;  b=mid}
		else if (hue >= 255)  {r=mid; g=hi;  b=lo }
		else				 {r=hi;  g=mid; b=lo }

	return (HSV.len > 3) ? rgb(r,g,b,HSV[4]) : rgb(r,g,b)

proc/RGBtoHSV(rgb)
	if (!rgb) return "#0000000"
	var/list/RGB = ReadRGB(rgb)
	if (!RGB) return "#0000000"

	var/r = RGB[1]
	var/g = RGB[2]
	var/b = RGB[3]
	var/hi = max(r,g,b)
	var/lo = min(r,g,b)

	var/val = hi
	var/sat = hi ? round((hi-lo) * 255 / hi, TRUE) : FALSE
	var/hue = FALSE

	if (sat)
		var/dir
		var/mid
		if (hi == r)
			if (lo == b) {hue=0; dir=1; mid=g}
			else {hue=1535; dir=-1; mid=b}
		else if (hi == g)
			if (lo == r) {hue=512; dir=1; mid=b}
			else {hue=511; dir=-1; mid=r}
		else if (hi == b)
			if (lo == g) {hue=1024; dir=1; mid=r}
			else {hue=1023; dir=-1; mid=g}
		hue += dir * round((mid-lo) * 255 / (hi-lo), TRUE)

	return hsv(hue, sat, val, (RGB.len>3 ? RGB[4] : null))

proc/hsv(hue, sat, val, alpha)
	if (hue < 0 || hue >= 1536) hue %= 1536
	if (hue < 0) hue += 1536
	if ((hue & 0xFF) == 0xFF)
		++hue
		if (hue >= 1536) hue = FALSE
	if (sat < 0) sat = FALSE
	if (sat > 255) sat = 255
	if (val < 0) val = FALSE
	if (val > 255) val = 255
	. = "#"
	. += TO_HEX_DIGIT(hue >> 8)
	. += TO_HEX_DIGIT(hue >> 4)
	. += TO_HEX_DIGIT(hue)
	. += TO_HEX_DIGIT(sat >> 4)
	. += TO_HEX_DIGIT(sat)
	. += TO_HEX_DIGIT(val >> 4)
	. += TO_HEX_DIGIT(val)
	if (!isnull(alpha))
		if (alpha < 0) alpha = FALSE
		if (alpha > 255) alpha = 255
		. += TO_HEX_DIGIT(alpha >> 4)
		. += TO_HEX_DIGIT(alpha)

/*
	Smooth blend between HSV colors

	amount=0 is the first color
	amount=1 is the second color
	amount=0.5 is directly between the two colors

	amount<0 or amount>1 are allowed
 */
proc/BlendHSV(hsv1, hsv2, amount)
	var/list/HSV1 = ReadHSV(hsv1)
	var/list/HSV2 = ReadHSV(hsv2)

	// add missing alpha if needed
	if (HSV1.len < HSV2.len) HSV1 += 255
	else if (HSV2.len < HSV1.len) HSV2 += 255
	var/usealpha = HSV1.len > 3

	// normalize hsv values in case anything is screwy
	if (HSV1[1] > 1536) HSV1[1] %= 1536
	if (HSV2[1] > 1536) HSV2[1] %= 1536
	if (HSV1[1] < 0) HSV1[1] += 1536
	if (HSV2[1] < 0) HSV2[1] += 1536
	if (!HSV1[3]) {HSV1[1] = FALSE; HSV1[2] = FALSE}
	if (!HSV2[3]) {HSV2[1] = FALSE; HSV2[2] = FALSE}

	// no value for one color means don't change saturation
	if (!HSV1[3]) HSV1[2] = HSV2[2]
	if (!HSV2[3]) HSV2[2] = HSV1[2]
	// no saturation for one color means don't change hues
	if (!HSV1[2]) HSV1[1] = HSV2[1]
	if (!HSV2[2]) HSV2[1] = HSV1[1]

	// Compress hues into easier-to-manage range
	HSV1[1] -= HSV1[1] >> 8
	HSV2[1] -= HSV2[1] >> 8

	var/hue_diff = HSV2[1] - HSV1[1]
	if (hue_diff > 765) hue_diff -= 1530
	else if (hue_diff <= -765) hue_diff += 1530

	var/hue = round(HSV1[1] + hue_diff * amount, TRUE)
	var/sat = round(HSV1[2] + (HSV2[2] - HSV1[2]) * amount, TRUE)
	var/val = round(HSV1[3] + (HSV2[3] - HSV1[3]) * amount, TRUE)
	var/alpha = usealpha ? round(HSV1[4] + (HSV2[4] - HSV1[4]) * amount, TRUE) : null

	// normalize hue
	if (hue < 0 || hue >= 1530) hue %= 1530
	if (hue < 0) hue += 1530
	// decompress hue
	hue += round(hue / 255)

	return hsv(hue, sat, val, alpha)

/*
	Smooth blend between RGB colors

	amount=0 is the first color
	amount=1 is the second color
	amount=0.5 is directly between the two colors

	amount<0 or amount>1 are allowed
 */
proc/BlendRGB(rgb1, rgb2, amount)
	var/list/RGB1 = ReadRGB(rgb1)
	var/list/RGB2 = ReadRGB(rgb2)

	// add missing alpha if needed
	if (RGB1.len < RGB2.len) RGB1 += 255
	else if (RGB2.len < RGB1.len) RGB2 += 255
	var/usealpha = RGB1.len > 3

	var/r = round(RGB1[1] + (RGB2[1] - RGB1[1]) * amount, TRUE)
	var/g = round(RGB1[2] + (RGB2[2] - RGB1[2]) * amount, TRUE)
	var/b = round(RGB1[3] + (RGB2[3] - RGB1[3]) * amount, TRUE)
	var/alpha = usealpha ? round(RGB1[4] + (RGB2[4] - RGB1[4]) * amount, TRUE) : null

	return isnull(alpha) ? rgb(r, g, b) : rgb(r, g, b, alpha)

proc/BlendRGBasHSV(rgb1, rgb2, amount)
	return HSVtoRGB(BlendHSV(RGBtoHSV(rgb1), RGBtoHSV(rgb2), amount))

proc/HueToAngle(hue)
	// normalize hsv in case anything is screwy
	if (hue < 0 || hue >= 1536) hue %= 1536
	if (hue < 0) hue += 1536
	// Compress hue into easier-to-manage range
	hue -= hue >> 8
	return hue / (1530/360)

proc/AngleToHue(angle)
	// normalize hsv in case anything is screwy
	if (angle < 0 || angle >= 360) angle -= 360 * round(angle / 360)
	var/hue = angle * (1530/360)
	// Decompress hue
	hue += round(hue / 255)
	return hue


// positive angle rotates forward through red->green->blue
proc/RotateHue(hsv, angle)
	var/list/HSV = ReadHSV(hsv)

	// normalize hsv in case anything is screwy
	if (HSV[1] >= 1536) HSV[1] %= 1536
	if (HSV[1] < 0) HSV[1] += 1536

	// Compress hue into easier-to-manage range
	HSV[1] -= HSV[1] >> 8

	if (angle < 0 || angle >= 360) angle -= 360 * round(angle / 360)
	HSV[1] = round(HSV[1] + angle * (1530/360), TRUE)

	// normalize hue
	if (HSV[1] < 0 || HSV[1] >= 1530) HSV[1] %= 1530
	if (HSV[1] < 0) HSV[1] += 1530
	// decompress hue
	HSV[1] += round(HSV[1] / 255)

	return hsv(HSV[1], HSV[2], HSV[3], (HSV.len > 3 ? HSV[4] : null))

/// Convert an rgb color to grayscale
proc/GrayScale(rgb)
	var/list/RGB = ReadRGB(rgb)
	var/gray = RGB[1]*0.3 + RGB[2]*0.59 + RGB[3]*0.11
	return (RGB.len > 3) ? rgb(gray, gray, gray, RGB[4]) : rgb(gray, gray, gray)

// Change grayscale color to black->tone->white range
proc/ColorTone(rgb, tone)
	var/list/RGB = ReadRGB(rgb)
	var/list/TONE = ReadRGB(tone)

	var/gray = RGB[1]*0.3 + RGB[2]*0.59 + RGB[3]*0.11
	var/tone_gray = TONE[1]*0.3 + TONE[2]*0.59 + TONE[3]*0.11

	if (gray <= tone_gray) return BlendRGB("#000000", tone, gray/(tone_gray || TRUE))
	else return BlendRGB(tone, "#ffffff", (gray-tone_gray)/((255-tone_gray) || TRUE))


/*
Get flat icon by DarkCampainger. As it says on the tin, will return an icon with all the overlays
as a single icon. Useful for when you want to manipulate an icon via the above as overlays are not normally included.
The _flatIcons list is a cache for generated icon files.
*/

/// Creates a single icon from a given /atom or /image.  Only the first argument is required.
proc/getFlatIcon(A, defdir=2, deficon=null, defstate="", defblend=BLEND_DEFAULT, always_use_defdir = FALSE, no_anim = TRUE)
	// We start with a blank canvas, otherwise some icon procs crash silently
	var/static/icon/flat_template
	if (!flat_template)
		var/icon/template = icon(icon('icons/32x32.dmi', "nothing"))
		template.Insert(icon('icons/effects/effects.dmi', "nothing"), "", SOUTH, 1, 0)
		template.Scale(32, 32) // Force into memory as single state
		flat_template = template
	var/icon/flat = icon(flat_template)
	if (!A || (!istype(A, /image) && !istype(A, /atom)))
		return flat
	var/appearance_alpha = limbs_own_alpha(A)
	if (appearance_alpha <= 0)
		return flat
	var/noIcon = FALSE

	var/curicon = A:icon
	if (!curicon)
		curicon = deficon

	if (!curicon)
		noIcon = TRUE // Do not render this object.

	var/curstate = A:icon_state
	if (!curstate)
		curstate = defstate

	if (!noIcon)
		var/list/available_states = icon_states(curicon)
		if (!(curstate in available_states))
			if ("" in available_states)
				curstate = ""
			else
				noIcon = TRUE // Do not render this object.

	var/curdir = A:dir
	if (curdir == SOUTH || always_use_defdir)
		curdir = defdir

	// 1. Process Underlays
	var/list/source_underlays = A:underlays
	if (length(source_underlays))
		var/list/underlays_list = list()
		var/list/underlay_layers = list()
		for (var/I in source_underlays)
			if (!I) continue
			var/currentLayer = I:layer
			if (currentLayer < 0) // Special case for FLY_LAYER
				if (currentLayer <= -1000) return flat
				currentLayer = (A:layer || 4)+currentLayer/1000

			// Compare against the sorted entries' worked-out layers, not their
			// raw ones: a FLOAT_LAYER entry is -1 raw, so everything used to
			// sort after it and a raised overlay could land under a float one.
			var/inserted = FALSE
			for (var/j in 1 to underlays_list.len)
				if (currentLayer < underlay_layers[j])
					underlays_list.Insert(j, I)
					underlay_layers.Insert(j, currentLayer)
					inserted = TRUE
					break
			if (!inserted)
				underlays_list += I
				underlay_layers += currentLayer

		// Render Underlays
		for (var/I in underlays_list)
			if (I:alpha == FALSE) continue
			var/icon/add = getFlatIcon(new/image(I), curdir, curicon, curstate, defblend, always_use_defdir, no_anim)

			// Blend the underlay into the flattened icon
			flat.Blend(add, ICON_OVERLAY, I:pixel_x + 1, I:pixel_y + 1)

	// 2. Render Base Icon
	if (!noIcon)
		var/icon/base = icon(curicon, curstate, curdir)
		flat.Blend(base, ICON_OVERLAY)

	// 3. Process Overlays
	var/list/source_overlays = A:overlays
	if (length(source_overlays))
		var/list/overlays_list = list()
		var/list/overlay_layers = list()
		for (var/I in source_overlays)
			if (!I) continue
			var/currentLayer = I:layer
			if (currentLayer < 0) // Special case for FLY_LAYER
				if (currentLayer <= -1000) return flat
				// FLOAT_LAYER (-1) draws at the owner's own layer, so it must
				// stay under an overlay raised above that layer.
				currentLayer = (A:layer || 4)+(1+currentLayer)/1000

			// Worked-out layers, as for underlays above: a worn backpack
			// (layer + 0.02) must stay over the float-layer hair, as in game.
			var/inserted = FALSE
			for (var/j in 1 to overlays_list.len)
				if (currentLayer < overlay_layers[j])
					overlays_list.Insert(j, I)
					overlay_layers.Insert(j, currentLayer)
					inserted = TRUE
					break
			if (!inserted)
				overlays_list += I
				overlay_layers += currentLayer

		// Render Overlays
		for (var/I in overlays_list)
			if (I:alpha == FALSE) continue
			var/icon/add = getFlatIcon(new/image(I), curdir, curicon, curstate, defblend, always_use_defdir, no_anim)

			var/iconmode
			if (I:blend_mode != BLEND_DEFAULT)
				iconmode = blendMode2iconMode(I:blend_mode)
			else
				iconmode = ICON_OVERLAY

			// Blend the overlay into the flattened icon
			flat.Blend(add, iconmode, I:pixel_x + 1, I:pixel_y + 1)

	var/appearance_color = A:color
	if (appearance_color)
		if (islist(appearance_color))
			flat.MapColors(arglist(appearance_color))
		else
			flat.Blend(appearance_color, ICON_MULTIPLY)
	if (appearance_alpha < 255)
		flat.Blend(rgb(255, 255, 255, appearance_alpha), ICON_MULTIPLY)

	flat.Crop(1, 1, 32, 32)

	if(no_anim)
		//Clean up repeated frames
		var/icon/cleaned = new /icon()
		cleaned.Insert(flat, "", SOUTH, 1, 0)
		return cleaned
	else
		return icon(flat, "", SOUTH)

proc/adjust_brightness(var/color, var/value)
	if (!color) return "#FFFFFF"
	if (!value) return color

	var/list/RGB = ReadRGB(color)
	RGB[1] = Clamp(RGB[1]+value,0,255)
	RGB[2] = Clamp(RGB[2]+value,0,255)
	RGB[3] = Clamp(RGB[3]+value,0,255)
	return rgb(RGB[1],RGB[2],RGB[3])

/// Sort atoms by layer. Pass in_place only when the caller owns the input list.
proc/sort_atoms_by_layer(var/list/atoms, in_place = FALSE)
	// Comb sort icons based on levels
	var/list/result = in_place ? atoms : atoms.Copy()
	var/gap = result.len
	var/swapped = TRUE
	while (gap > 1 || swapped)
		swapped = FALSE
		if (gap > 1)
			gap = round(gap / 1.3) // 1.3 is the emperic comb sort coefficient
		if (gap < 1)
			gap = TRUE
		for (var/i in 1 to (result.len - gap))
			var/atom/l = result[i]		//Fucking hate
			var/atom/r = result[gap+i]	//how lists work here
			if (l.layer > r.layer)		//no "result[i].layer" for me
				result.Swap(i, gap + i)
				swapped = TRUE
	return result
/*
generate_image function generates image of specified range and location
arguments tx, ty, tz are target coordinates (required), range defines render distance to opposite corner (required)
cap_mode is capturing mode (optional), user is capturing mob (required only when cap_mode = CAPTURE_MODE_REGULAR),
lighting determines lighting capturing (optional), suppress_errors suppresses errors and continues to capture (optional).
*/


/// Adds image to this atom's overlays, replacing any existing copy of it.
/atom/proc/add_overlay(image)
	var/list/new_overlays = overlays.Copy()
	new_overlays -= image
	new_overlays += image
	overlays = new_overlays