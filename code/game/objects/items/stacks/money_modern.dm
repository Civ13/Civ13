// Present-day money with a fixed currency and face value, whatever the map or
// era: US dollars, Russian roubles, one-gram gold coins and Bitcoin coins. The
// older /money/dollar and /money/rubles change with the map or are Soviet.
// Currency and face value are listed in extraction_currency_notes(). Sprites:
// tests/sprites/create_modern_money.py.

/obj/item/stack/money/modern
	icon = 'icons/obj/modern_money.dmi'
	amount = 1
	flags = FALSE

/obj/item/stack/money/modern/New()
	update_icon()
	return ..()

/obj/item/stack/money/modern/update_icon()
	icon_state = "[initial(icon_state)][pile_suffix(amount, list(50, 100, 300, 500))]"

// ---------------------------------------------------------------- dollars

/obj/item/stack/money/modern/usd1
	name = "1 US dollar note"
	desc = "A one dollar bill with George Washington on the front."
	singular_name = "1 dollar note"
	icon = 'icons/obj/items.dmi'
	icon_state = "dollar"

/obj/item/stack/money/modern/usd5
	name = "5 US dollar note"
	desc = "A five dollar bill with Abraham Lincoln on the front."
	singular_name = "5 dollar note"
	icon = 'icons/obj/items.dmi'
	icon_state = "5dollar"

/obj/item/stack/money/modern/usd10
	name = "10 US dollar note"
	desc = "A ten dollar bill with Alexander Hamilton on the front."
	singular_name = "10 dollar note"
	icon_state = "10dollar"

/obj/item/stack/money/modern/usd20
	name = "20 US dollar note"
	desc = "A twenty dollar bill with Andrew Jackson on the front."
	singular_name = "20 dollar note"
	icon = 'icons/obj/items.dmi'
	icon_state = "20dollar"

/obj/item/stack/money/modern/usd50
	name = "50 US dollar note"
	desc = "A fifty dollar bill with Ulysses S. Grant on the front."
	singular_name = "50 dollar note"
	icon_state = "50dollar"

/obj/item/stack/money/modern/usd100
	name = "100 US dollar note"
	desc = "A hundred dollar bill with Benjamin Franklin on the front."
	singular_name = "100 dollar note"
	icon_state = "100dollar"

// ---------------------------------------------------------------- roubles

/obj/item/stack/money/modern/rub10
	name = "10 rouble coin"
	desc = "A brass-plated ten rouble coin from the Bank of Russia."
	singular_name = "10 rouble coin"
	icon_state = "10rouble"
	flags = CONDUCT

/obj/item/stack/money/modern/rub50
	name = "50 rouble note"
	desc = "A blue fifty rouble note showing a Rostral Column in Saint Petersburg."
	singular_name = "50 rouble note"
	icon_state = "50rouble"

/obj/item/stack/money/modern/rub100
	name = "100 rouble note"
	desc = "A brown hundred rouble note showing the Bolshoi Theatre in Moscow."
	singular_name = "100 rouble note"
	icon_state = "100rouble"

/obj/item/stack/money/modern/rub500
	name = "500 rouble note"
	desc = "A violet five hundred rouble note showing the Solovetsky Monastery."
	singular_name = "500 rouble note"
	icon_state = "500rouble"

/obj/item/stack/money/modern/rub1000
	name = "1,000 rouble note"
	desc = "A green thousand rouble note showing a chapel in Yaroslavl."
	singular_name = "1,000 rouble note"
	icon_state = "1000rouble"

/obj/item/stack/money/modern/rub5000
	name = "5,000 rouble note"
	desc = "A red five thousand rouble note showing the bridge at Khabarovsk."
	singular_name = "5,000 rouble note"
	icon_state = "5000rouble"

// ---------------------------------------------------------------- gold and Bitcoin

/obj/item/stack/money/modern/gold
	name = "1 gram gold coin"
	desc = "A small bullion coin of one gram of fine gold."
	singular_name = "gold coin"
	icon = 'icons/obj/items.dmi'
	icon_state = "goldcoin_pile"
	flags = CONDUCT

/obj/item/stack/money/modern/bitcoin
	name = "0.01 Bitcoin coin"
	desc = "A brass coin with the key to 0.01 Bitcoin under its hologram. It can be spent or put in the cash box at a safe house."
	singular_name = "Bitcoin coin"
	icon_state = "bitcoin"
	flags = CONDUCT
