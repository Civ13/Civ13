#define SCRAMBLE_CACHE_LEN 20

/*
	Datum based languages. Easily editable and modular.
*/

/datum/language
	var/name = "an unknown language"	// Fluff name of language if any.
	var/desc = "A language."			// Short description for 'Check Languages'.
	var/difficulty = 175				// Difficulty of a language. If you wanted Japanese to be harder than English, for example
	var/speech_verb = "says"			// 'says', 'hisses', 'farts'.
	var/ask_verb = "asks"				// Used when sentence ends in a ?
	var/exclaim_verb = "exclaims"		// Used when sentence ends in a !
	var/whisper_verb = "whispers"		// Optional. When not specified speech_verb + quietly/softly is used instead.
	var/signlang_verb = list("signs")	// list of emotes that might be displayed if this language has NONVERBAL or SIGNLANG flags
	var/colour = "body"					// CSS style to use for strings in this language.
	var/key = "x"						// Character used to speak in language eg. :o for Unathi.
	var/flags = 0						// Various language flags.
	var/native							// If set, non-native speakers will have trouble speaking.
	var/list/syllables					// Used when scrambling text for a non-speaker.
	var/list/mutual_intelligibility = list()

/// Returns a random full name for this language's default naming tradition, picked by gender.
/datum/language/proc/get_random_name(var/gender, name_count=2, syllable_count=4, syllable_divisor=2)
	if (!syllables || !syllables.len)
		if (gender==FEMALE)
			return capitalize(pick(first_names_female)) + " " + capitalize(pick(last_names))
		else
			return capitalize(pick(first_names_male)) + " " + capitalize(pick(last_names))

	var/full_name = "John Doe"
	return full_name

/// Returns a random english style name, drawn from the english name tables by gender.
/datum/language/proc/get_random_english_name(var/gender, name_count=2, syllable_count=4, syllable_divisor=2)
	if (!syllables || !syllables.len)
		if (gender==FEMALE)
			return capitalize(pick(first_names_female_english)) + " " + capitalize(pick(last_names_english))
		else
			return capitalize(pick(first_names_male_english)) + " " + capitalize(pick(last_names_english))

	var/full_name = "John Adams"
	return full_name

/// Returns a random portuguese style name, drawn from the portuguese name tables by gender.
/datum/language/proc/get_random_portuguese_name(var/gender, name_count=2, syllable_count=4, syllable_divisor=2)
	if (!syllables || !syllables.len)
		if (gender==FEMALE)
			return capitalize(pick(first_names_female_portuguese)) + " " + capitalize(pick(last_names_portuguese))
		else
			return capitalize(pick(first_names_male_portuguese)) + " " + capitalize(pick(last_names_portuguese))

	var/full_name = "Pedro Alves"
	return full_name

/// Returns a random spanish style name, drawn from the spanish name tables by gender.
/datum/language/proc/get_random_spanish_name(var/gender, name_count=2, syllable_count=4, syllable_divisor=2)
	if (!syllables || !syllables.len)
		if (gender==FEMALE)
			return capitalize(pick(first_names_female_spanish)) + " " + capitalize(pick(last_names_spanish))
		else
			return capitalize(pick(first_names_male_spanish)) + " " + capitalize(pick(last_names_spanish))

	var/full_name = "Juan Garcia"
	return full_name

/// Returns a random french style name, drawn from the french name tables by gender.
/datum/language/proc/get_random_french_name(var/gender, name_count=2, syllable_count=4, syllable_divisor=2)
	if (!syllables || !syllables.len)
		if (gender==FEMALE)
			return capitalize(pick(first_names_female_french)) + " " + capitalize(pick(last_names_french))
		else
			return capitalize(pick(first_names_male_french)) + " " + capitalize(pick(last_names_french))

	var/full_name = "Mathieu Bertrand"
	return full_name



/// Returns a random dutch style name, drawn from the dutch name tables by gender.
/datum/language/proc/get_random_dutch_name(var/gender, name_count=2, syllable_count=4, syllable_divisor=2)
	if (!syllables || !syllables.len)
		if (gender==FEMALE)
			return capitalize(pick(first_names_female_dutch)) + " " + capitalize(pick(last_names_dutch))
		else
			return capitalize(pick(first_names_male_dutch)) + " " + capitalize(pick(last_names_dutch))

	var/full_name = "Daan Visser"
	return full_name

/// Returns a random afrikaans style name, drawn from the afrikaans name tables by gender.
/datum/language/proc/get_random_afrikaans_name(var/gender, name_count=2, syllable_count=4, syllable_divisor=2)
	if (!syllables || !syllables.len)
		if (gender==FEMALE)
			return capitalize(pick(first_names_female_afrikaans) + " " + capitalize(pick(last_names_afrikaans)))
		else
			return capitalize(pick(first_names_male_afrikaans) + " " + capitalize(pick(last_names_afrikaans)))
	
	var/full_name = "Jan Botha"
	return full_name

/// Returns a random japanese style name, drawn from the japanese name tables by gender.
/datum/language/proc/get_random_japanese_name(var/gender, name_count=2, syllable_count=4, syllable_divisor=2)
	if (!syllables || !syllables.len)
		if (gender==FEMALE)
			return capitalize(pick(first_names_female_japanese)) + " " + capitalize(pick(last_names_japanese))
		else
			return capitalize(pick(first_names_male_japanese)) + " " + capitalize(pick(last_names_japanese))

	var/full_name = "Hideki Tojo"
	return full_name

/// Returns a random chinese style name, drawn from the chinese name tables by gender.
/datum/language/proc/get_random_chinese_name(var/gender, name_count=2, syllable_count=4, syllable_divisor=2)
	if (!syllables || !syllables.len)
		if (gender==FEMALE)
			return capitalize(pick(first_names_female_chinese)) + " " + capitalize(pick(last_names_chinese))
		else
			return capitalize(pick(first_names_male_chinese)) + " " + capitalize(pick(last_names_chinese))

	var/full_name = "Sun Tzu"
	return full_name

/// Returns a random russian style name, drawn from the russian name tables by gender.
/datum/language/proc/get_random_russian_name(var/gender, name_count=2, syllable_count=4, syllable_divisor=2)
	if (!syllables || !syllables.len)
		if (gender==FEMALE)
			return capitalize(pick(first_names_female_russian)) + " " + capitalize(pick(last_names_russian) + "a")
		else
			return capitalize(pick(first_names_male_russian)) + " " + capitalize(pick(last_names_russian))

	var/full_name = "Victor Reznof"
	return full_name

/// Returns a random polish style name, drawn from the polish name tables by gender.
/datum/language/proc/get_random_polish_name(var/gender, name_count=2, syllable_count=4, syllable_divisor=2)
	if (!syllables || !syllables.len)
		if (gender==FEMALE)
			return capitalize(pick(first_names_female_polish)) + " " + capitalize(pick(last_names_polish))
		else
			return capitalize(pick(first_names_male_polish)) + " " + capitalize(pick(last_names_polish))

	var/full_name = "Mikolaj Gudowicz"
	return full_name

/// Returns a random ukrainian style name, drawn from the ukrainian name tables by gender.
/datum/language/proc/get_random_ukrainian_name(var/gender, name_count=2, syllable_count=4, syllable_divisor=2)
	if (!syllables || !syllables.len)
		if (gender==FEMALE)
			return capitalize(pick(first_names_female_ukrainian)) + " " + capitalize(pick(last_names_ukrainian))
		else
			return capitalize(pick(first_names_male_ukrainian)) + " " + capitalize(pick(last_names_ukrainian))

	var/full_name = "Yuri Davidenko"
	return full_name

/// Returns a random gaelic style name, drawn from the gaelic name tables by gender.
/datum/language/proc/get_random_gaelic_name(var/gender, name_count=2, syllable_count=4, syllable_divisor=2)
	if (!syllables || !syllables.len)
		if (gender==FEMALE)
			return capitalize(pick(first_names_female_gaelic)) + " " + capitalize(pick(last_names_gaelic))
		else
			return capitalize(pick(first_names_male_gaelic)) + " " + capitalize(pick(last_names_gaelic))

	var/full_name = "Sean Mcloughlin"
	return full_name

/// Returns a random irish style name, drawn from the irish name tables by gender.
/datum/language/proc/get_random_irish_name(var/gender, name_count=2, syllable_count=4, syllable_divisor=2)
	if (!syllables || !syllables.len)
		if (gender==FEMALE)
			return capitalize(pick(first_names_female_irish)) + " " + capitalize(pick(last_names_irish))
		else
			return capitalize(pick(first_names_male_irish)) + " " + capitalize(pick(last_names_irish))

	var/full_name = "Patrick McKellen"
	return full_name

/// Returns a random italian style name, drawn from the italian name tables by gender.
/datum/language/proc/get_random_italian_name(var/gender, name_count=2, syllable_count=4, syllable_divisor=2)
	if (!syllables || !syllables.len)
		if (gender==FEMALE)
			return capitalize(pick(first_names_female_italian)) + " " + capitalize(pick(last_names_italian))
		else
			return capitalize(pick(first_names_male_italian)) + " " + capitalize(pick(last_names_italian))

	var/full_name = "Giovanni Basso"
	return full_name


/// Returns a random oldnorse style name, drawn from the oldnorse name tables by gender.
/datum/language/proc/get_random_oldnorse_name(var/gender, name_count=2, syllable_count=4, syllable_divisor=2)
	if (!syllables || !syllables.len)
		if (gender==FEMALE)
			return capitalize(pick(first_names_female_oldnorse)) + " " + capitalize(pick(last_names_oldnorse))
		else
			return capitalize(pick(first_names_male_oldnorse)) + " " + capitalize(pick(last_names_oldnorse))

	var/full_name = "Dovahkiin"
	return full_name

/// Returns a random finnish style name, drawn from the finnish name tables by gender.
/datum/language/proc/get_random_finnish_name(var/gender, name_count=2, syllable_count=4, syllable_divisor=2)
	if (!syllables || !syllables.len)
		if (gender==FEMALE)
			return capitalize(pick(first_names_female_finnish)) + " " + capitalize(pick(last_names_finnish))
		else
			return capitalize(pick(first_names_male_finnish)) + " " + capitalize(pick(last_names_finnish))

	var/full_name = "Nokia Kuoma"
	return full_name

/// Returns a random norwegian style name, drawn from the norwegian name tables by gender.
/datum/language/proc/get_random_norwegian_name(var/gender, name_count=2, syllable_count=4, syllable_divisor=2)
	if (!syllables || !syllables.len)
		if (gender==FEMALE)
			return capitalize(pick(first_names_female_oldnorse)) + " " + capitalize(pick(last_names_oldnorse))//To do: implement proper Norwegian names
		else
			return capitalize(pick(first_names_male_oldnorse)) + " " + capitalize(pick(last_names_oldnorse))//To do: implement proper Norwegian names

	var/full_name = "Bjorn Hansen"
	return full_name

/// Returns a random swedish style name, drawn from the swedish name tables by gender.
/datum/language/proc/get_random_swedish_name(var/gender, name_count=2, syllable_count=4, syllable_divisor=2)
	if (!syllables || !syllables.len)
		if (gender==FEMALE)
			return capitalize(pick(first_names_female_oldnorse)) + " " + capitalize(pick(last_names_oldnorse))//To do: implement proper Swedish names
		else
			return capitalize(pick(first_names_male_oldnorse)) + " " + capitalize(pick(last_names_oldnorse))//To do: implement proper Swedish names

	var/full_name = "Lars Andersson"
	return full_name

/// Returns a random danish style name, drawn from the danish name tables by gender.
/datum/language/proc/get_random_danish_name(var/gender, name_count=2, syllable_count=4, syllable_divisor=2)
	if (!syllables || !syllables.len)
		if (gender==FEMALE)
			return capitalize(pick(first_names_female_oldnorse)) + " " + capitalize(pick(last_names_oldnorse))//To do: implement proper Danish names
		else
			return capitalize(pick(first_names_male_oldnorse)) + " " + capitalize(pick(last_names_oldnorse))//To do: implement proper Danish names

	var/full_name = "Karl Jensen"
	return full_name

/// Returns a random inuit style name, drawn from the inuit name tables by gender.
/datum/language/proc/get_random_inuit_name(var/gender, name_count=2, syllable_count=4, syllable_divisor=2)
	if (!syllables || !syllables.len)
		if (gender==FEMALE)
			return capitalize(pick(first_names_female_inuit))
		else
			return capitalize(pick(first_names_male_inuit))

	var/full_name = "Epawig"
	return full_name

/// Returns a random cherokee style name, drawn from the cherokee name tables by gender.
/datum/language/proc/get_random_cherokee_name(var/gender, name_count=2, syllable_count=4, syllable_divisor=2)
	if (!syllables || !syllables.len)
		if (gender==FEMALE)
			return capitalize(pick(first_names_female_cherokee))
		else
			return capitalize(pick(first_names_male_cherokee))

	var/full_name = "Tatanka"
	return full_name

/// Returns a random carib style name, drawn from the carib name tables by gender.
/datum/language/proc/get_random_carib_name(var/gender, name_count=1, syllable_count=4, syllable_divisor=2)
	if (!syllables || !syllables.len)
		if (gender==FEMALE)
			return capitalize(pick(first_names_female_carib))
		else
			return capitalize(pick(first_names_male_carib))

	var/full_name = "Mojowai"
	return full_name

/// Returns a random greek style name, drawn from the greek name tables by gender.
/datum/language/proc/get_random_greek_name(name_count=1, syllable_count=4, syllable_divisor=2)//removed var/gender
	if (!syllables || !syllables.len)
		return capitalize(pick(first_names_male_greek)) + " " + capitalize(pick(last_names_greek))

	var/full_name = "Philokrates"
	return full_name

/// Returns a random orc style name, drawn from the orc name tables by gender.
/datum/language/proc/get_random_orc_name(name_count=1, syllable_count=4, syllable_divisor=2)//removed var/gender
	if (!syllables || !syllables.len)
		return capitalize(pick(first_names_orc))

	var/full_name = "Morgoth"
	return full_name

/// Returns a random ant style name, drawn from the ant name tables by gender.
/datum/language/proc/get_random_ant_name(name_count=1, syllable_count=4, syllable_divisor=2)//removed var/gender
	if (!syllables || !syllables.len)
		return capitalize(pick(first_names_ant))

	var/full_name = "Kch-ak"
	return full_name

/// Returns a random gorilla style name, drawn from the gorilla name tables by gender.
/datum/language/proc/get_random_gorilla_name(name_count=1, syllable_count=4, syllable_divisor=2)//removed var/gender
	if (!syllables || !syllables.len)
		return capitalize(pick(first_names_gorilla))

	var/full_name = "Oog"
	return full_name
/// Returns a random wolf style name, drawn from the wolf name tables by gender.
/datum/language/proc/get_random_wolf_name(name_count=1, syllable_count=4, syllable_divisor=2)//removed var/gender
	if (!syllables || !syllables.len)
		return capitalize(pick(first_names_wolf)) + " " + capitalize(pick(last_names_wolf))

	var/full_name = "Wooowa"
	return full_name

/// Returns a random crab style name, drawn from the crab name tables by gender.
/datum/language/proc/get_random_crab_name(name_count=1, syllable_count=4, syllable_divisor=2)//removed var/gender
	if (!syllables || !syllables.len)
		return capitalize(pick(first_names_crab)) + " " + capitalize(pick(last_names_crab))

	var/full_name = "Mr. Krabs"
	return full_name
/// Returns a random lizard style name, drawn from the lizard name tables by gender.
/datum/language/proc/get_random_lizard_name(name_count=1, syllable_count=4, syllable_divisor=2)//removed var/gender
	if (!syllables || !syllables.len)
		return capitalize(pick(first_names_lizard))

	var/full_name = "Hass"
	return full_name
/// Returns a random roman style name, drawn from the roman name tables.
/datum/language/proc/get_random_roman_name(name_count=2, syllable_count=4, syllable_divisor=2)
	if (!syllables || !syllables.len)
		return capitalize(pick(first_names_male_roman)) + " " + capitalize(pick(middle_names_roman)) + " " + capitalize(pick(last_names_roman))

	var/full_name = "Decius Salvius Primulus"
	return full_name

/// Returns a random arab style name, drawn from the arab name tables by gender.
/datum/language/proc/get_random_arab_name(name_count=1, syllable_count=4, syllable_divisor=2)//removed var/gender
	if (!syllables || !syllables.len)
		return capitalize(pick(first_names_male_arab)) + " ibn " + capitalize(pick(first_names_male_arab))

	var/full_name = "Ibrahim Ibn Osama"
	return full_name

/// Returns a random chechen style name, drawn from the chechen name tables by gender.
/datum/language/proc/get_random_chechen_name(var/gender, name_count=2, syllable_count=4, syllable_divisor=2)
	if (!syllables || !syllables.len)
		if (gender==FEMALE)
			return capitalize(pick(first_names_male_chechen)) + " " + capitalize(pick(last_names_chechen) + "a")
		else
			return capitalize(pick(first_names_male_chechen)) + " " + capitalize(pick(last_names_chechen))

	var/full_name = "Dzokhar Kadyrov"
	return full_name


/// Returns a random egyptian style name, drawn from the egyptian name tables by gender.
/datum/language/proc/get_random_egyptian_name(var/gender, name_count=2, syllable_count=4, syllable_divisor=2)
	if (!syllables || !syllables.len)
		if (gender==FEMALE)
			return capitalize(pick(first_names_female_egyptian)) + " " + capitalize(pick(last_names_egyptian))
		else
			return capitalize(pick(first_names_male_egyptian)) + " " + capitalize(pick(last_names_egyptian))

	var/full_name = "Isis"
	return full_name

/// Returns a random mongolian style name, drawn from the mongolian name tables by gender.
/datum/language/proc/get_random_mongolian_name(var/gender, name_count=1, syllable_count=4, syllable_divisor=2)
	if (!syllables || !syllables.len)
		if (gender==FEMALE)
			return capitalize(pick(names_mongolian_female))
		else
			return capitalize(pick(names_mongolian_male))

	var/full_name = "Chinggis"
	return full_name

/// Returns a random korean style name, drawn from the korean name tables by gender.
/datum/language/proc/get_random_korean_name(var/gender, name_count=2, syllable_count=4, syllable_divisor=2)
	if (!syllables || !syllables.len)
		if (gender==FEMALE)
			return capitalize(pick(first_names_female_korean)) + " " + capitalize(pick(last_names_korean))
		else
			return capitalize(pick(first_names_male_korean)) + " " + capitalize(pick(last_names_korean))

	var/full_name = "Hyung Do Seong"
	return full_name

/// Returns a random iroquois style name, drawn from the iroquois name tables by gender.
/datum/language/proc/get_random_iroquois_name(var/gender, name_count=1, syllable_count=4, syllable_divisor=2)
	if (!syllables || !syllables.len)
		if (gender==FEMALE)
			return capitalize(pick(first_names_female_iroquois))
		else
			return capitalize(pick(first_names_male_iroquois))

	var/full_name = "At'tawig"
	return full_name

/// Returns a random sioux style name, drawn from the sioux name tables by gender.
/datum/language/proc/get_random_sioux_name(var/gender, name_count=1, syllable_count=4, syllable_divisor=2)
	if (!syllables || !syllables.len)
		if (gender == FEMALE)
			return capitalize(pick(first_names_female_sioux))
		else
			return capitalize(pick(first_names_male_sioux))

	var/full_name = "Tatanka"
	return full_name

/// Returns a random apache style name, drawn from the apache name tables by gender.
/datum/language/proc/get_random_apache_name(var/gender, name_count=1, syllable_count=4, syllable_divisor=2)
	if (!syllables || !syllables.len)
		return capitalize(pick(first_names_male_apache))

	var/full_name = "Cochise"
	return full_name

/// Returns a random navajo style name, drawn from the navajo name tables by gender.
/datum/language/proc/get_random_navajo_name(var/gender, name_count=1, syllable_count=4, syllable_divisor=2)
	if (!syllables || !syllables.len)
		if (gender == FEMALE)
			return capitalize(pick(first_names_female_navajo))
		else
			return capitalize(pick(first_names_male_navajo))

	var/full_name = "Ashkii"
	return full_name

/// Returns a random chinook style name, drawn from the chinook name tables by gender.
/datum/language/proc/get_random_chinook_name(var/gender, name_count=1, syllable_count=4, syllable_divisor=2)
	if (!syllables || !syllables.len)
		if (gender == FEMALE)
			return capitalize(pick(first_names_female_chinook))
		else
			return capitalize(pick(first_names_male_chinook))

	var/full_name = "Chikamin"
	return full_name

/// Returns a random comanche style name, drawn from the comanche name tables by gender.
/datum/language/proc/get_random_comanche_name(var/gender, name_count=1, syllable_count=4, syllable_divisor=2)
	if (!syllables || !syllables.len)
		if (gender == FEMALE)
			return capitalize(pick(first_names_female_comanche))
		else
			return capitalize(pick(first_names_male_comanche))

	var/full_name = "Quanah"
	return full_name

/// Returns a random mayan style name, drawn from the mayan name tables by gender.
/datum/language/proc/get_random_mayan_name(var/gender, name_count=1, syllable_count=4, syllable_divisor=2)
	if (!syllables || !syllables.len)
		if (gender == FEMALE)
			return capitalize(pick(first_names_female_mayan))
		else
			return capitalize(pick(first_names_male_mayan))

	var/full_name = "Balam"
	return full_name

/// Returns a random aztec style name, drawn from the aztec name tables by gender.
/datum/language/proc/get_random_aztec_name(var/gender, name_count=1, syllable_count=4, syllable_divisor=2)
	if (!syllables || !syllables.len)
		if (gender == FEMALE)
			return capitalize(pick(first_names_female_aztec))
		else
			return capitalize(pick(first_names_male_aztec))

	var/full_name = "Cuauhtemoc"
	return full_name

/// Returns a random hawaiian style name, drawn from the hawaiian name tables by gender.
/datum/language/proc/get_random_hawaiian_name(var/gender, name_count=1, syllable_count=4, syllable_divisor=2)
	if (!syllables || !syllables.len)
		return capitalize(pick(first_names_male_hawaiian))

	var/full_name = "Kamehameha"
	return full_name

/// Returns a random filipino style name, drawn from the filipino name tables by gender.
/datum/language/proc/get_random_filipino_name(var/gender, name_count=2, syllable_count=4, syllable_divisor=2)
	if (!syllables || !syllables.len)
		if (gender==FEMALE)
			return capitalize(pick(first_names_female_filipino)) + " " + capitalize(pick(last_names_filipino))
		else
			return capitalize(pick(first_names_male_filipino)) + " " + capitalize(pick(last_names_filipino))

	var/full_name = "Hyung Do Seong"
	return full_name

/// Returns a random afro american style name, drawn from the afro american name tables by gender.
/datum/language/proc/get_random_afro_american_name(var/gender, name_count=2, syllable_count=4, syllable_divisor=2)
	if (!syllables || !syllables.len)
		if (gender==FEMALE)
			return capitalize(pick(first_names_female_english)) + " " + capitalize(pick(last_names_afro_american))
		else
			return capitalize(pick(first_names_male_afro_american)) + " " + capitalize(pick(last_names_afro_american))

	var/full_name = "Tyrone Jenkins"
	return full_name

/// Returns a random scottishgaelic style name, drawn from the scottishgaelic name tables by gender.
/datum/language/proc/get_random_scottishgaelic_name(var/gender, name_count=2, syllable_count=4, syllable_divisor=2)
	if (!syllables || !syllables.len)
		if (gender==FEMALE)
			return capitalize(pick(first_names_female_scottishgaelic)) + " " + capitalize(pick(last_names_scottishgaelic))
		else
			return capitalize(pick(first_names_male_scottishgaelic)) + " " + capitalize(pick(last_names_scottishgaelic))

	var/full_name = "Ruariadh Stuibhart"
	return full_name


/// Returns a random welsh style name, drawn from the welsh name tables by gender.
/datum/language/proc/random_welsh_name(var/gender, name_count=2, syllable_count=4, syllable_divisor=2)
	if (!syllables || !syllables.len)
		if (gender==FEMALE)
			return capitalize(pick(first_names_female_welsh)) + " " + capitalize(pick(last_names_welsh))
		else
			return capitalize(pick(first_names_male_welsh)) + " " + capitalize(pick(last_names_welsh))

	var/full_name = "Rhys Griffiths"
	return full_name


/// Returns a random scots style name, drawn from the scots name tables by gender.
/datum/language/proc/random_scots_name(var/gender, name_count=2, syllable_count=4, syllable_divisor=2)
	if (!syllables || !syllables.len)
		if (gender==FEMALE)
			return capitalize(pick(first_names_female_scots)) + " " + capitalize(pick(last_names_scots))
		else
			return capitalize(pick(first_names_male_scots)) + " " + capitalize(pick(last_names_scots))

	var/full_name = "David Stewart"
	return full_name

/// Returns a random bluefaction style name, drawn from the bluefaction name tables by gender.
/datum/language/proc/get_random_bluefaction_name(var/gender, name_count=2, syllable_count=4, syllable_divisor=2)
	if (!syllables || !syllables.len)
		if (gender==FEMALE)
			return capitalize(pick(first_names_female_english)) + " " + capitalize(pick(last_names_english))
		else
			return capitalize(pick(first_names_male_english)) + " " + capitalize(pick(last_names_english))

	var/full_name = "John Adams"
	return full_name

/// Returns a random redfaction style name, drawn from the redfaction name tables by gender.
/datum/language/proc/get_random_redfaction_name(var/gender, name_count=2, syllable_count=4, syllable_divisor=2)
	if (!syllables || !syllables.len)
		if (gender==FEMALE)
			return capitalize(pick(first_names_female_english)) + " " + capitalize(pick(last_names_english))
		else
			return capitalize(pick(first_names_male_english)) + " " + capitalize(pick(last_names_english))

	var/full_name = "John Adams"
	return full_name

/datum/language
	var/list/scramble_cache = list()

// hearer only needs to be specified for mutual intelligibility code to work - Kachnov
/// Returns input scrambled into this language's syllables, as heard by hearer. Results are cached.
/datum/language/proc/scramble(var/input, var/mob/hearer = null)

	if (!syllables || !syllables.len)
		return stars(input)

	var/mob/living/human/H = ishuman(hearer) ? hearer : null
	var/has_partial = H && difficulty > 0 && H.partial_languages[name] > 0

	// Reuse the cache for zero-proficiency listeners (and null hearers); partial listeners vary per hearer.
	if (!has_partial && (input in scramble_cache))
		var/n = scramble_cache[input]
		scramble_cache -= input
		scramble_cache[input] = n
		return n

	var/scrambled_text = ""
	var/list/original_words = splittext(input, " ")

	var/capitalize = TRUE
	var/capitalize_next = TRUE
	if (original_words.len)
		var/next = ""
		for (var/v in 1 to original_words.len)
			if (original_words[v] == null)
				break
			next = original_words[v]
			// Save the ending character in case it's punctuation
			var/ending = copytext(next, length(next))
			var/add_ending = FALSE
			// Check if the beginning of the word is capitalized
			var/beginning = (copytext(next, 1, 2))
			var/beginning_cap = (beginning == uppertext(beginning))
			// Check if the word is in all caps
			var/allcaps = (next == uppertext(next))
			capitalize_next = FALSE
			if (length(next) >= 3 && findtext(next, "...", max(1, length(next) - 2)))
				// It's an ellipsis ...
				ending = "..."
			// Partial language skill / language difficulty * 100
			if (has_partial && prob(H.partial_languages[name] / difficulty * 100))
				// Make the word appear slightly weird: "hello" = "hsllo"
				next = replacetext(next, pick(alphabet_lowercase), pick(alphabet_lowercase))
			else
				// Produce a foreign word of sufficient length
				var/foreign_word = ""
				while (length(foreign_word) < length(next))
					foreign_word += pick(syllables)
				// Strip leading single quotes
				if (copytext(foreign_word, 1, 2) == "'")
					foreign_word = copytext(foreign_word, 2)
				next = foreign_word
				// Preserve punctuation
				if (ending in list("!","?",".",",","..."))
					add_ending = TRUE
					// Capitalize the next word, unless it's a comma or ellipsis
					if (ending in list(",","..."))
						capitalize_next = FALSE
					else
						capitalize_next = TRUE
				else
					capitalize_next = FALSE
			if (allcaps)
				next = uppertext(next)
			else if (capitalize || beginning_cap)
				next = capitalize(next)
			if (add_ending)
				next += ending
			if (next)
				scrambled_text += "[next] "
			capitalize = capitalize_next
			original_words[v] = null

	// Clean up whitespace
	scrambled_text = trim(scrambled_text)

	// Add zero-proficiency scrambles to cache, cutting old entries if the list is too long
	if (!has_partial)
		scramble_cache[input] = scrambled_text
		if (scramble_cache.len > SCRAMBLE_CACHE_LEN)
			scramble_cache.Cut(1, scramble_cache.len-SCRAMBLE_CACHE_LEN+1)

	return scrambled_text

/// Formats a spoken message with its verb and the language colour.
/datum/language/proc/format_message(message, verb)
	return "[verb], <span class='[colour]'>\"[capitalize(message)]\"</span>"

/// Formats a spoken message with its verb as plain text, without colour markup.
/datum/language/proc/format_message_plain(message, verb)
	return "[verb], \"[capitalize(message)]\""

/// Formats a message for display in a speech overlay.
/datum/language/proc/format_message_overlay(message)
	return "[capitalize(message)]"


/// Formats a radio message with its verb and the language colour.
/datum/language/proc/format_message_radio(message, verb)
	return "[verb], <span class='[colour]'>\"[capitalize(message)]\"</span>"

/// Returns how far a message carries when spoken into something: 2 if it ends in an exclamation mark, otherwise 1.
/datum/language/proc/get_talkinto_msg_range(message)
	// if you yell, you'll be heard from two tiles over instead of one
	return (copytext(message, length(message)) == "!") ? 2 : TRUE

/// Sends message from speaker to every mob that understands this language, logging it first.
/datum/language/proc/broadcast(var/mob/living/speaker,var/message,var/speaker_mask)
	log_say("[key_name(speaker)] : ([name]) [message]")

	if (!speaker_mask) speaker_mask = speaker.name
	message = format_message(message, get_spoken_verb(message))

	for (var/mob/player in player_list)
		player.hear_broadcast(src, speaker, speaker_mask, message)

/// Shows a broadcast message to this mob when it knows the language and meets its special condition.
/mob/proc/hear_broadcast(var/datum/language/language, var/mob/speaker, var/speaker_name, var/message)
	if ((language in languages) && language.check_special_condition(src))
		var/msg = "<i><span class='game say'>[language.name], <span class='name'>[speaker_name]</span> [message]</span></i>"
		to_chat(src, msg)

/mob/new_player/hear_broadcast(var/datum/language/language, var/mob/speaker, var/speaker_name, var/message)
	return

/mob/observer/ghost/hear_broadcast(var/datum/language/language, var/mob/speaker, var/speaker_name, var/message)
	if (speaker.name == speaker_name)
		to_chat(src, "<i><span class='game say'>[language.name], <span class='name'>[speaker_name]</span> ([ghost_follow_link(speaker, src)]) [message]</span></i>")
	else
		to_chat(src, "<i><span class='game say'>[language.name], <span class='name'>[speaker_name]</span> [message]</span></i>")

/// Returns TRUE when other may hear this language. Subtypes override to add conditions.
/datum/language/proc/check_special_condition(var/mob/other)
	return TRUE

/// Returns the speech verb for a message ending, such as exclaims, asks or says.
/datum/language/proc/get_spoken_verb(var/msg_end)
	switch(msg_end)
		if ("!")
			return pick("exclaims", "shouts", "yells")//exclaim_verb
		if ("?")
			return ask_verb
	return speech_verb

// Language handling.
// fluent = FALSE is for a language being learned (proficiency.dm): it joins the
// list at the score already earned instead of being known outright.
/// Teaches this mob a language, given as a name or datum. Optionally allows name changing and fluent knowledge.
/mob/proc/add_language(var/language, var/allow_name_changing = FALSE, var/fluent = TRUE)
	if (istext(language) && language == uppertext(language))
		language = capitalize(lowertext(language))

	var/datum/language/new_language = null
	if (isdatum(language))
		new_language = language
	else
		new_language = all_languages[language]
	var/cname_check = TRUE

	for (var/v in 1 to languages.len)
		var/datum/language/l = languages[v]
		if (l)
			if (istype(l, /datum/language/english))
				cname_check = FALSE
			else if (istype(l, /datum/language/carib))
				cname_check = FALSE
			else if (istype(l, /datum/language/spanish))
				cname_check = FALSE
			else if (istype(l, /datum/language/portuguese))
				cname_check = FALSE
			else if (istype(l, /datum/language/french))
				cname_check = FALSE
			else if (istype(l, /datum/language/dutch))
				cname_check = FALSE
			else if (istype(l, /datum/language/arab))
				cname_check = FALSE
			else if (istype(l, /datum/language/latin))
				cname_check = FALSE
			else if (istype(l, /datum/language/greek))
				cname_check = FALSE
			else if (istype(l, /datum/language/russian))
				cname_check = FALSE
			else if (istype(l, /datum/language/japanese))
				cname_check = FALSE
			else if (istype(l, /datum/language/chinese))
				cname_check = FALSE
			else if (istype(l, /datum/language/polish))
				cname_check = FALSE
			else if (istype(l, /datum/language/ukrainian))
				cname_check = FALSE
			else if (istype(l, /datum/language/gaelic))
				cname_check = FALSE
			else if (istype(l, /datum/language/oldnorse))
				cname_check = FALSE
			else if (istype(l, /datum/language/inuit))
				cname_check = FALSE
			else if (istype(l, /datum/language/cherokee))
				cname_check = FALSE
			else if (istype(l, /datum/language/redmenian))
				cname_check = FALSE
			else if (istype(l, /datum/language/blugoslavian))
				cname_check = FALSE
	if (cname_check && allow_name_changing)
		if (istype(new_language, /datum/language/english))
			if (ishuman(src))
				var/mob/living/human/H = src
				if (H.species && H.client)
					H.real_name = H.species.get_random_english_name(H.gender, FALSE)
					H.name = H.real_name
					H.gender = H.client.prefs.gender
		if (istype(new_language, /datum/language/spanish))
			if (ishuman(src))
				var/mob/living/human/H = src
				if (H.species && H.client)
					H.real_name = H.species.get_random_spanish_name(H.gender, FALSE)
					H.name = H.real_name
					H.gender = H.client.prefs.gender

		if (istype(new_language, /datum/language/portuguese))
			if (ishuman(src))
				var/mob/living/human/H = src
				if (H.species && H.client)
					H.real_name = H.species.get_random_portuguese_name(H.gender, FALSE)
					H.name = H.real_name
					H.gender = H.client.prefs.gender

		if (istype(new_language, /datum/language/french))
			if (ishuman(src))
				var/mob/living/human/H = src
				if (H.species && H.client)
					H.real_name = H.species.get_random_french_name(H.gender, FALSE)
					H.name = H.real_name
					H.gender = H.client.prefs.gender

		if (istype(new_language, /datum/language/dutch))
			if (ishuman(src))
				var/mob/living/human/H = src
				if (H.species && H.client)
					H.real_name = H.species.get_random_dutch_name(H.gender, FALSE)
					H.name = H.real_name
					H.gender = H.client.prefs.gender

		if (istype(new_language, /datum/language/japanese))
			if (ishuman(src))
				var/mob/living/human/H = src
				if (H.species && H.client)
					H.real_name = H.species.get_random_japanese_name(H.gender, FALSE)
					H.name = H.real_name
					H.gender = H.client.prefs.gender

		if (istype(new_language, /datum/language/chinese))
			if (ishuman(src))
				var/mob/living/human/H = src
				if (H.species && H.client)
					H.real_name = H.species.get_random_chinese_name(H.gender, FALSE)
					H.name = H.real_name
					H.gender = H.client.prefs.gender

		if (istype(new_language, /datum/language/russian))
			if (ishuman(src))
				var/mob/living/human/H = src
				if (H.species && H.client)
					H.real_name = H.species.get_random_russian_name(H.gender, FALSE)
					H.name = H.real_name
					H.gender = H.client.prefs.gender

		if (istype(new_language, /datum/language/carib))
			if (ishuman(src))
				var/mob/living/human/H = src
				if (H.species && H.client)
					H.real_name = H.species.get_random_carib_name(H.gender, FALSE)
					H.name = H.real_name
					H.gender = H.client.prefs.gender

		if (istype(new_language, /datum/language/latin))
			if (ishuman(src))
				var/mob/living/human/H = src
				if (H.species && H.client)
					H.real_name = H.species.get_random_roman_name(H.gender, FALSE)
					H.name = H.real_name
					H.gender = H.client.prefs.gender

		if (istype(new_language, /datum/language/greek))
			if (ishuman(src))
				var/mob/living/human/H = src
				if (H.species && H.client)
					H.real_name = H.species.get_random_greek_name(H.gender, FALSE)
					H.name = H.real_name
					H.gender = H.client.prefs.gender

		if (istype(new_language, /datum/language/arab))
			if (ishuman(src))
				var/mob/living/human/H = src
				if (H.species && H.client)
					H.real_name = H.species.get_random_arab_name(H.gender, FALSE)
					H.name = H.real_name
					H.gender = H.client.prefs.gender

		if (istype(new_language, /datum/language/polish))
			if (ishuman(src))
				var/mob/living/human/H = src
				if (H.species && H.client)
					H.real_name = H.species.get_random_polish_name(H.gender, FALSE)
					H.name = H.real_name
					H.gender = H.client.prefs.gender

		if (istype(new_language, /datum/language/ukrainian))
			if (ishuman(src))
				var/mob/living/human/H = src
				if (H.species && H.client)
					H.real_name = H.species.get_random_ukrainian_name(H.gender, FALSE)
					H.name = H.real_name
					H.gender = H.client.prefs.gender

		if (istype(new_language, /datum/language/gaelic))
			if (ishuman(src))
				var/mob/living/human/H = src
				if (H.species && H.client)
					H.real_name = H.species.get_random_gaelic_name(H.gender, FALSE)
					H.name = H.real_name
					H.gender = H.client.prefs.gender

		if (istype(new_language, /datum/language/oldnorse))
			if (ishuman(src))
				var/mob/living/human/H = src
				if (H.species && H.client)
					H.real_name = H.species.get_random_oldnorse_name(H.gender, FALSE)
					H.name = H.real_name
					H.gender = H.client.prefs.gender

		if (istype(new_language, /datum/language/inuit))
			if (ishuman(src))
				var/mob/living/human/H = src
				if (H.species && H.client)
					H.real_name = H.species.get_random_inuit_name(H.gender, FALSE)
					H.name = H.real_name
					H.gender = H.client.prefs.gender

		if (istype(new_language, /datum/language/cherokee))
			if (ishuman(src))
				var/mob/living/human/H = src
				if (H.species && H.client)
					H.real_name = H.species.get_random_cherokee_name(H.gender, FALSE)
					H.name = H.real_name
					H.gender = H.client.prefs.gender

		if (istype(new_language, /datum/language/mongolian))
			if (ishuman(src))
				var/mob/living/human/H = src
				if (H.species && H.client)
					H.real_name = H.species.get_random_mongolian_name(H.gender, FALSE)
					H.name = H.real_name
					H.gender = H.client.prefs.gender

		if (istype(new_language, /datum/language/scottishgaelic))
			if (ishuman(src))
				var/mob/living/human/H = src
				if (H.species && H.client)
					H.real_name = H.species.get_random_scottishgaelic_name(H.gender, FALSE)
					H.name = H.real_name
					H.gender = H.client.prefs.gender

		if (istype(new_language, /datum/language/scots))
			if (ishuman(src))
				var/mob/living/human/H = src
				if (H.species && H.client)
					H.real_name = H.species.get_random_scots_name(H.gender, FALSE)
					H.name = H.real_name
					H.gender = H.client.prefs.gender

		if (istype(new_language, /datum/language/welsh))
			if (ishuman(src))
				var/mob/living/human/H = src
				if (H.species && H.client)
					H.real_name = H.species.get_random_welsh_name(H.gender, FALSE)
					H.name = H.real_name
					H.gender = H.client.prefs.gender

	new_language = canonical_language(new_language)
	if (!istype(new_language) || knows_language(new_language))
		return FALSE

	// If they don't have a default language, set it
	if (ishuman(src))
		var/mob/living/human/H = src
		if (!H.default_language)
			H.default_language = new_language

	// Set partial_language values to mutual_intelligibility scores for the added language
	// Someone who knows Russian understands N% of Ukrainian
	if (ishuman(src))
		var/mob/living/human/H = src
		var/own_share = 1
		if (fluent)
			H.partial_languages[new_language.name] = new_language.difficulty
		else
			own_share = H.language_score(new_language) / 100
		for (var/lname in all_languages)
			var/datum/language/L = all_languages[lname]
			var/kin = language_kinship(new_language, L)
			if (kin)
				H.partial_languages[lname] = max((H.partial_languages[lname]), kin*L.difficulty/100*own_share)
	languages.Add(new_language)
	return TRUE

/// Removes a language from this mob. Returns TRUE when it was known.
/mob/proc/remove_language(var/rem_language)
	var/datum/language/L = all_languages[rem_language]
	. = (L in languages)
	languages.Remove(L)

/mob/living/remove_language(var/rem_language)
	var/datum/language/L = all_languages[rem_language]
	if (default_language == L)
		default_language = null
	if (ishuman(src))
		var/mob/living/human/H = src
		// Remove partial_language values
		H.partial_languages[rem_language] = 0
		for (var/lname in all_languages)
			var/datum/language/R = all_languages[lname]
			var/kin = language_kinship(L, R)
			if (kin)
				H.partial_languages[lname] = max((H.partial_languages[lname]-kin*R.difficulty/100), 0)
	return ..()

// Saved mobs decode their language datums as fresh copies, which never match
// the shared all_languages entries by reference. Map any language to its shared
// entry so known-language checks compare like with like.
/// Returns the shared canonical language datum for L, resolving daughter languages by name. Returns null for non-languages.
/proc/canonical_language(datum/language/L)
	if (!istype(L))
		return null
	var/datum/language/shared = all_languages[L.name]
	// Daughter languages (daughter.dm) share one type: only the name tells them apart.
	if (is_daughter_language(L))
		if (!shared)
			ensure_daughter_languages()
			shared = all_languages[L.name]
		return is_daughter_language(shared) ? shared : L
	if (istype(shared, L.type))
		return shared
	for (var/lname in all_languages)
		shared = all_languages[lname]
		if (shared.type == L.type)
			return shared
	return L

/// Returns TRUE when this mob knows language L.
/mob/proc/knows_language(datum/language/L)
	L = canonical_language(L)
	if (!L)
		return FALSE
	for (var/datum/language/known in languages)
		if (language_same(known, L))
			return TRUE
	return FALSE

// Replace restored language copies with shared entries and drop duplicates.
/// Replaces this mob's known languages with their canonical shared datums, removing duplicates.
/mob/proc/canonicalize_languages()
	var/list/fixed = list()
	for (var/datum/language/known in languages)
		var/datum/language/shared = canonical_language(known)
		if (shared && !(shared in fixed))
			fixed += shared
	languages = fixed
	if (isliving(src))
		var/mob/living/living_self = src
		if (living_self.default_language)
			living_self.default_language = canonical_language(living_self.default_language)

/mob/after_load()
	. = ..()
	canonicalize_languages()

// Can we speak this language, as opposed to just understanding it?
/// Returns TRUE when this mob can speak the language: universal speakers, innate languages and known languages.
/mob/proc/can_speak(datum/language/speaking)
	return (universal_speak || (speaking && speaking.flags & INNATE) || knows_language(speaking))

/// Returns the first configured language prefix.
/mob/proc/get_language_prefix()
	return config.language_prefixes[1]

/// Returns TRUE when prefix is one of the configured language prefixes.
/mob/proc/is_language_prefix(var/prefix)
	return prefix in config.language_prefixes

/// Player verb that shows the languages this mob knows.
/mob/verb/check_languages()
	set name = "Check Known Languages"
	set category = "IC"
	set src = usr

	show_known_languages()

/// Builds the data list for the known-languages window, including the current default language.
/mob/proc/known_languages_ui_data()
	var/datum/language/current_default
	if (isliving(src))
		var/mob/living/living_user = src
		current_default = living_user.default_language
	var/list/entries = list()
	for (var/datum/language/L in languages)
		if (L.flags & NONGLOBAL)
			continue
		// The same escaped values are safe in classic templates and React text.
		entries += list(list("name" = html_encode(L.name), "prefix" = html_encode("[get_language_prefix()][L.key]"), "description" = "[language_standing(L)][html_encode(L.desc)]", "is_default" = (L == current_default)))
	entries += languages_being_learned()
	// Families of related languages on this world (daughter.dm), read-only like the rest.
	// The viewer's own people and where it came from (peoples.dm), read-only too.
	return list("languages" = entries, "current_default" = current_default ? html_encode(current_default.name) : "", "families" = language_family_rows(), "people" = people_family_rows())

// "Broken, 31%. " ahead of a language's description; nothing for other mobs.
/// Returns the standing text shown for language L. Empty by default.
/mob/proc/language_standing(datum/language/L)
	return ""

/mob/living/human/language_standing(datum/language/L)
	var/score = language_score(L)
	if (score >= 100)
		return canonical_language(L) == mother_tongue() ? "Mother tongue. " : "Fluent. "
	return "[language_level_name(score)], [round(score)]%. "

// Languages heard or studied but not yet speakable, as extra reader rows.
/// Returns the languages this mob is currently learning. Empty by default.
/mob/proc/languages_being_learned()
	return list()

/mob/living/human/languages_being_learned()
	var/list/rows = list()
	for (var/lname in partial_languages)
		var/datum/language/L = all_languages[lname]
		if (!language_learnable(L) || knows_language(L))
			continue
		var/score = language_score(L)
		if (score < 1)
			continue
		rows += list(list("name" = html_encode(L.name), "prefix" = "not yet speakable", "description" = "[language_level_name(score)], [round(score)]%. Keep listening to people who speak it.", "is_default" = FALSE))
	return rows

/// Opens the known-languages window for this mob if a player or agent controls it.
/mob/proc/show_known_languages()
	if (!nano_viewer_present(src))
		return
	var/mob/user = src
	var/ui_key = "known_languages"
	var/list/data = known_languages_ui_data()
	var/datum/nanoui/ui = GLOB.nanomanager.try_update_ui(user, src, ui_key, null, data, TRUE)
	if (!ui)
		ui = new /datum/nanoui/tgui/known_languages(user, src, ui_key, "known_languages.tmpl", "Known Languages", 600, 480, _state = self_read_only_state)
		// Closing this reader must not unset an unrelated machine interaction.
		ui.use_on_close_logic(FALSE)
		ui.set_initial_data(data)
		ui.open()

// Keep manager-requested refreshes routed to this read-only producer, without
// adding a mob field, automatic polling or a generic mob.ui_interact override.
/datum/nanoui/tgui/known_languages/update(var/force_open = FALSE)
	if (!user || src_object != user || !state)
		close()
		return
	var/list/data = user.known_languages_ui_data()
	if (force_open)
		reinitialise(new_initial_data = data)
	else
		push_data(data)

/mob/living/Topic(href, href_list)
	if (href_list["default_lang"])
		if (usr != src)
			return TRUE
		if (href_list["default_lang"] == "reset")
			set_default_language(null)
		else
			var/datum/language/L = locate(href_list["default_lang"])
			if (L && (L in languages))
				set_default_language(L)
		check_languages()
		return TRUE
	else
		return ..()

#undef SCRAMBLE_CACHE_LEN
