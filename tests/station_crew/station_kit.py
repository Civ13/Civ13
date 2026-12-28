"""Station Crew draft map kit: asset palette, room templates and the level builder.

Rooms are small hand-composed ASCII templates (rows top to bottom, walls
included) whose characters map through a legend to palette entries. Templates
are packed in strips along the hallways and share single walls. Only existing
Civ13 types are used; a stand-in gets a clearer name through a name override.
Standard library only.
"""
from __future__ import annotations

from collections import deque

W, H = 144, 100
S = "/obj/structure/"
D = "/obj/effect/floor_decal/"
I = "/obj/item/"

SPACE = "/turf/floor/space/orbit"
SHAFT = "/turf/floor/broken_floor"  # an open lift shaft on the levels over Deck 1
SPACE_AREA = "/area/caribbean/nomads/orbit"
ROOM_AREA = "/area/caribbean/roofed"
HULL = "/turf/wall/sub_bulkhead/hull/reinforced"
BULK = "/turf/wall/sub_bulkhead/hull"
SHIELD = "/turf/wall/sub_bulkhead/sub_shielding"
SHUTTLE_HULL = SHIELD  # the station shuttle's own plating, lighter than the station's shell

# ---------------------------------------------------------------- palette: floors
FLOORS = {
    "steel": "/turf/floor/plating/steel",  # hallway and general deck tile
    "dark": "/turf/floor/plating/dark",  # security, engineering control
    "white": "/turf/floor/plating/white",  # medical
    "hab": "/turf/floor/habitat",  # science and technical grid
    "plate": "/turf/floor/plating",  # maintenance and shafts
    "concrete": "/turf/floor/plating/concrete",  # cargo and workshops
    "wood": "/turf/floor/wood",
    "fwood": "/turf/floor/wood/fancywood",
    "parquet": "/turf/floor/wood/alt/five",
    "marble": "/turf/floor/plating/marble/tile",  # kitchens, washrooms
    "mblack": "/turf/floor/plating/marble/black",
    "mgrid": "/turf/floor/plating/marble/grid",
    "deco": "/turf/floor/plating/marble/decorative_tile",
    "tdark": "/turf/floor/plating/tiled/dark",
    "tdarker": "/turf/floor/plating/tiled/darker",
    "grass": "/turf/floor/grass",
    "red": "/turf/floor/carpet",  # carpets join into one bordered rug
    "blue": "/turf/floor/carpet/bluecarpet",
    "black": "/turf/floor/carpet/blackcarpet",
    "teal": "/turf/floor/carpet/tealcarpet",
    "green": "/turf/floor/carpet/greencarpet",
    "purple": "/turf/floor/carpet/purplecarpet",
    "orange": "/turf/floor/carpet/orangecarpet",
    "pink": "/turf/floor/carpet/pinkcarpet",
    "wcarpet": "/turf/floor/carpet/whitecarpet",
    "delivery": "/turf/floor/delivery",
    "weave": "/turf/floor/wood/alt/two",  # the walks beside the bar
    "chevron": "/turf/floor/wood/alt/four",  # crew hall
    "ornate": "/turf/floor/plating/marble/ornate",
}


HULL_TOP = FLOORS["plate"]  # the outside of a deck's roof


def _n(path, name):
    return f'{path}{{name = "{name}"}}'


# ---------------------------------------------------------------- palette: objects
P = {
    # tables and counters
    "table": S + "table/modern", "wtable": S + "table/wood", "gtable": S + "table/glass",
    "mtable": S + "table/marble", "rtable": S + "table/modern/retable", "ptable": S + "table/modern/table",
    "poker": S + "table/wood/poker", "mtg": S + "mtg_table", "billiard": S + "table/modern/billiard", "nightstand": S + "table/nightstand/alt",
    "wnight": S + "table/nightstand", "rack": S + "table/rack", "shelf": S + "table/rack/shelf",
    "wshelf": S + "table/rack/shelf/wooden", "store": S + "table/rack/shelf/store", "coat": S + "table/rack/coatrack",
    # seating
    "chair": S + "bed/chair/steel/alt", "bchair": S + "bed/chair/steel/alt/blue", "rchair": S + "bed/chair/steel/alt/red",
    "ochair": S + "bed/chair/office/dark", "lchair": S + "bed/chair/office/light", "exec": S + "bed/chair/executive",
    "comfy": S + "bed/chair/comfy", "wchair": S + "bed/chair/wood", "booth_l": S + "bed/chair/comfy/diner_booth/l",
    "booth_r": S + "bed/chair/comfy/diner_booth/r", "bench": S + "bed/chair/steel/alt",
    "sofa": S + "bed/sofa", "sofa_l": S + "bed/sofa/left", "sofa_r": S + "bed/sofa/right",
    "fsofa": S + "bed/chair/comfy/fancy_sofa", "fsofa_l": S + "bed/chair/comfy/fancy_sofa/l",
    "fsofa_r": S + "bed/chair/comfy/fancy_sofa/r", "csofa": S + "bed/custsofa", "csofa_c": S + "bed/custsofa/corner",
    "cmd": S + "bed/chair/commander", "wheelchair": S + "bed/chair/wheelchair", "barber": S + "bed/chair/barber",
    "pew_l": _n(S + "bed/chair/wood/bleacher/l", "pew"), "pew_r": _n(S + "bed/chair/wood/bleacher/r", "pew"),
    # beds
    "bed": S + "bed", "bunk": S + "bed/bunk", "lbunk": S + "bed/lander_bunk", "padded": S + "bed/padded",
    "psych": S + "bed/psych", "roller": S + "bed/roller", "fieldbed": S + "bed/fieldbed",
    # storage
    "locker": S + "closet", "wardrobe": S + "closet/wardrobe", "cabinet": S + "closet/cabinet",
    "decklocker": _n(S + "closet/deck_locker", "equipment locker"), "suitlocker": _n(S + "closet/dive_locker", "pressure suit locker"),
    "chem": S + "closet/chemical", "fridge": S + "closet/fridge", "icebox": S + "closet/fridge/icebox",
    "cooler": S + "closet/fridge/icecreamcooler", "coldlocker": S + "closet/ice_house/cold_locker",
    "reefer": S + "closet/ice_house/reefer", "csafe": S + "closet/safe", "safe": S + "safe", "fsafe": S + "safe/floor",
    "filing": S + "filingcabinet", "tallfile": S + "filingcabinet/filingcabinet", "drawers": S + "filingcabinet/chestdrawer",
    "bookcase": S + "bookcase/filled_magic{name = \"bookcase\"}", "display": S + "display_case",
    "cargopad": S + "cargo_pad", "orderc": S + "cargo_console", "budget": S + "budget_display",
    "crate": S + "closet/crate", "scrate": S + "closet/crate/steel", "icrate": S + "closet/crate/iron",
    "lcrate": S + "closet/crate/large", "leadcrate": S + "closet/crate/lead", "cask": S + "closet/crate/lead/dry_cask",
    "bin": _n(S + "closet/crate/bin", "waste bin"), "fbin": S + "closet/crate/factory_bin", "dumpster": S + "closet/crate/dumpster",
    "laundry": S + "closet/crate/chute_bin/laundry", "footlocker": S + "closet/crate/footlocker",
    "freezer": S + "closet/crate/freezer", "register": S + "closet/crate/cash_register", "bigcrate": S + "largecrate",
    "pallet": S + "shelf/palette", "parts": S + "storage_container/parts_cabinet",
    "toolrack": S + "storage_container/rack/tool_rack", "gunrack": S + "storage_container/rack/weapon_rack",
    "clothes": S + "storage_container/rack/clothes_rail", "container": S + "cargo_container",
    "medcrate": S + "closet/crate/airdrops/medicine", "supply": S + "closet/crate/airdrops",
    "barrel": S + "props/barrel", "linen": S + "bedsheetbin",
    # decoration
    "plant": S + "potted_plant", "bigplant": _n(S + "wild/largejungle", "planter palm"), "fern": _n(S + "wild/fern", "fern"),
    "bush": S + "topiary", "tree": _n(S + "wild/tree/live_tree", "atrium tree"), "cherry": _n(S + "wild/jungle/cherry", "cherry tree"),
    "flowers": S + "wild/flowers", "flowerbed": S + "flower_bed", "fountain": S + "fountain",
    "statue": S + "religious/statue", "angel": S + "religious/angel", "venus": S + "religious/monument/venus",
    "obelisk": S + "religious/monument/obelisk", "gclock": S + "wallclock", "tv": S + "TV/active",
    "jukebox": S + "postwar_appliance/music_player/jukebox", "record": S + "postwar_appliance/music_player/record_player",
    "piano": S + "piano", "roulette": S + "roulette", "slots": "/obj/machinery/slotmachine",
    "arcade": _n(S + "props/slot_machine", "arcade cabinet"), "dj": S + "props/dj", "mic": S + "props/micstand",
    "amp": S + "postwar_appliance/guitar_amp", "screen": S + "cinema_screen", "projector": S + "postwar_appliance/film_projector",
    "easel": S + "easel", "rug": S + "sign/wide/carpet", "rug2": S + "sign/wide/carpet/red", "pelt": S + "pelt_rug",
    "mat": S + "martial_gear/wrestling_mat", "weights": S + "fitness/weightlifter", "punchbag": S + "fitness/punchingbag",
    "treadmill": S + "treadwheel/treadmill", "heavybag": S + "martial_gear/heavy_bag", "wooddummy": S + "martial_gear/wooden_dummy",
    "rope": S + "barricade/velvet_rope", "altar": S + "altar/marble",
    "crowd": S + "barricade/steel_crowd", "barrier": S + "barricade/steel",
    # wall-mounted
    "light": S + "lamp/lamp_big/alwayson", "bulb": S + "lamp/lamp_small/alwayson", "redbulb": S + "lamp/lamp_small/alwayson/red",
    "ext": S + "closet/cabinet/extinguisher_cabinet", "aid": S + "closet/cabinet/first_aid",
    "defib": S + "closet/cabinet/defibrillator", "notice": S + "noticeboard", "wclock": S + "sign/clock",
    "speaker": _n(S + "radio/receiver/loudspeaker", "intercom"), "vent": S + "hvac_vent",
    "airalarm": S + "air_alarm", "mapdisp": S + "station_prop/map_display",
    "info": _n(S + "props/computerprops/info_panel", "status display"), "liquor": S + "closet/cabinet/ceiling/liquer",
    "wallcab": S + "closet/cabinet/ceiling", "mirror": S + "mirror",
    "s_sec": S + "sign/securearea", "s_armory": S + "sign/armory", "s_med": S + "sign/redcross", "s_green": S + "sign/greencross",
    "s_rad": S + "sign/radiation2", "s_shock": S + "sign/electricity", "s_nosmoke": S + "sign/nosmoking",
    "s_bar": S + "sign/bar", "s_exit": S + "sign/exit", "s_wc": S + "sign/restroom", "s_wcm": S + "sign/restroom/male",
    "s_wcf": S + "sign/restroom/female", "s_court": S + "sign/justice", "s_map": S + "sign/map",
    "s_periodic": S + "sign/periodic", "s_anatomy": S + "sign/anatomy", "s_xray": S + "sign/xray",
    "s_plaque": _n(S + "sign/goldenplaque", "commendation plaque"), "s_n1": S + "sign/n1", "s_n2": S + "sign/n2",
    "s_n3": S + "sign/n3", "s_medal": S + "sign/medal", "s_mug": S + "sign/mugshot", "s_open": S + "sign/open",
    "s_casino": S + "sign/casino", "s_sale": S + "sign/sale", "s_barber": S + "sign/barbershop",
    "s_tools": _n(S + "sign/crossroads/hardware", "tool storage sign"), "s_escape": _n(S + "sign/crossroads/extract", "escape route sign"),
    "paint1": S + "sign/painting1", "paint2": S + "sign/painting2", "paint3": S + "sign/painting3",
    "paint5": S + "sign/painting5", "paint8": S + "sign/painting8", "poster1": S + "sign/galacticbattles/care",
    "poster2": S + "sign/galacticbattles/repair", "poster3": S + "sign/galacticbattles/unite",
    "flag_b": S + "sign/flag/blue", "flag_r": S + "sign/flag/red", "flag_un": S + "sign/flag/un", "flag_med": S + "sign/flag/medical",
    "logo_b": S + "sign/logo/blue", "logo_y": S + "sign/logo/yellow", "menu": S + "vending/sales/menu",
    # computers and electronics
    "pc": S + "modular_computer/desktop/workstation", "gridc": S + "station_console/grid",
    "helm": S + "station_prop/attitude", "radar": S + "station_prop/radar",
    "radioc": S + "station_prop/radio", "reactorc": S + "station_console/reactor",
    "sonar": _n(S + "station_prop/scope", "traffic scope"), "weapons": _n(S + "station_prop/defence", "point-defence console"),
    "compc": S + "station_console/rooms", "miscc": S + "station_prop/auxiliary",
    "orbitc": S + "orbit_console", "survey": S + "survey_console", "habcore": S + "habitat_core",
    "lab": _n(S + "props/computerprops/lab", "lab terminal"), "lunar": _n(S + "props/computerprops/lunar", "analysis rack"),
    "lunar2": _n(S + "props/computerprops/lunar2", "data rack"), "panel": _n(S + "props/computerprops/machine", "control panel"),
    "mainframe": _n(S + "props/computerprops/modern", "mainframe"), "a10": _n(S + "props/computerprops/modern/a10", "relay cabinet"),
    "a11": _n(S + "props/computerprops/modern/a11", "breaker panel"), "a9": _n(S + "props/computerprops/modern/a9", "switchgear"),
    "coil": _n(S + "props/computerprops/modern/obj34", "induction coil"), "synth": _n(S + "props/computerprops/modern/synth2", "synthesiser"),
    "rescomp": _n(S + "props/computerprops/research", "research console"), "terminal": _n(S + "props/computerprops/terminal", "terminal"),
    "tracking": _n(S + "props/computerprops/tracking", "tracking display"), "retro": S + "computer/nopower",
    "desktop": S + "modular_computer/desktop", "laptop": S + "modular_computer/laptop",
    "server": S + "props/server", "server2": S + "props/server/comm", "server3": S + "props/server/controller",
    "server4": S + "props/server/processor", "router": S + "data_router", "backbone": S + "data_router/backbone",
    "switch": S + "data_switch", "uplink": S + "data_uplink", "modem": S + "data_modem", "fax": S + "fax_machine",
    "telex": S + "telex", "radio": S + "radio/transmitter", "deskmic": S + "radio/transmitter/nopower/microphone/desk",
    "twoway": S + "radio/transmitter_receiver", "dish": S + "data_dish",
    # medical
    "optable": S + "optable", "medbed": S + "medicalbed", "iv": S + "iv_drip", "divider": S + "medical_divider",
    "dividerf": S + "medical_divider/full", "morgue": S + "morgue", "autopsy": S + "autopsy_table",
    "monitor": S + "patient_monitor", "chemo": S + "late_medicine/bedside/chemo_pump",
    "dialysis": S + "late_medicine/bedside/dialysis", "ventilator": S + "late_medicine/bedside/ventilator",
    "xray": S + "late_medicine/xray", "genelab": S + "gene_lab", "curtain_m": S + "curtain/medical",
    "curtain": S + "curtain/open/privacy", "curtain_s": S + "curtain/open/shower", "curtain_b": S + "curtain/closed/blue",
    "cryo": _n(S + "saturation_chamber", "cryo pod"), "scanner": _n(S + "recompression_chamber", "body scanner"),
    "anatomy": S + "table/wood/anatomy",
    # plumbing
    "toilet": S + "toilet", "sink": S + "sink", "ksink": S + "sink/kitchen", "shower": S + "shower",
    "urinal": S + "urinal", "bathtub": S + "shower/bathtub/steel", "wcooler": _n(S + "reagent_dispensers/fountain", "water cooler"),
    "washer": "/obj/machinery/washing_machine",
    # kitchen and bar
    "oven": S + "oven", "stove": S + "oven/stove", "griddle": S + "oven/griddle", "fryer": S + "oven/fryer",
    "grill": S + "oven/grill/gas", "microwave": S + "oven/microwave", "spike": S + "kitchenspike",
    "board": S + "cutting_board", "grinder": S + "meat_grinder", "dishwasher": S + "postwar_appliance/dishwasher",
    "galley": S + "station_prop/galley", "v_drinks": S + "vending/sales/drinks", "v_cola": S + "vending/sales/drinks/cola",
    "v_hot": S + "vending/sales/drinks/hot", "v_food": S + "vending/sales/food", "v_meal": S + "vending/sales/food/hot",
    "v_snack": S + "vending/sales/food/snacks", "v_cig": S + "vending/sales/cigarettes", "v_cards": S + "vending/sales/cards",
    "v_gen": S + "vending/sales/vending", "v_emerg": S + "vending/submarine_emergency",
    "booze": S + "chemical_dispenser/alcohol", "coffee": S + "chemical_dispenser/coffee", "soda": S + "chemical_dispenser/soda",
    "juice": S + "chemical_dispenser/juice", "keg": S + "reagent_dispensers/largebarrel/beer",
    # science
    "chemdisp": S + "chemical_dispenser", "chemmaster": S + "chem_master", "centrifuge": S + "centrifuge",
    "distill": S + "lab_distillery", "rbench": S + "reaction_bench", "rdesk": S + "researchdesk",
    "zerog": S + "zero_g_lab", "analyser": S + "research_analyser", "terrarium": _n(S + "frog_terrarium", "specimen terrarium"), "specimen": _n(S + "snake_box", "specimen box"),
    "printer3d": S + "factory_fabricator/printer", "resin": S + "factory_fabricator/printer/resin",
    "fabricator": S + "factory_fabricator/computerized", "micro": "/obj/machinery/microscope",
    "dna": "/obj/machinery/dnaforensics", "tray": S + "hydroponics_tray", "growlight": S + "lamp/grow_light",
    "charger": "/obj/machinery/cell_charger",
    # power and reactor
    "smes": S + "battery/lithium_ion", "lifesup": S + "life_support", "electro": S + "life_support/electrolyser",
    "scrubber": S + "life_support/scrubber", "recycler": S + "life_support/water_recycler",
    "reclaim": S + "life_support/oxygen_reclaimer", "heatex": _n(S + "life_support/radiator", "salt-to-salt heat exchanger"),
    "heater": S + "life_support/heater", "fuelcell": S + "civ_generator/fuel_cell", "isotope": S + "civ_generator/isotope",
    "turbine": S + "civ_generator/steam_turbine", "bigturbine": _n(S + "station_prop/turbine", "turbine generator set"),
    "converter": S + "civ_generator/power_converter", "xfmr": S + "civ_generator/power_converter/transformer",
    "substation": S + "civ_generator/power_converter/transformer/substation", "inverter": S + "civ_generator/power_converter/inverter",
    "hvdc": S + "civ_generator/power_converter/hvdc_station", "alternator": S + "civ_generator/dynamo/alternator",
    "genset": S + "civ_generator/portable_petrol", "solar": S + "civ_generator/solar/panel", "solarwing": S + "civ_generator/solar/wing",
    "ctl": S + "transformer", "gridpanel": S + "grid_panel", "synchro": S + "synchroscope", "meter": S + "power_meter",
    "boiler": _n(S + "steam_boiler/supercritical", "steam generator"), "condenser": S + "steam_condenser",
    "vessel": S + "reactor_core/molten_salt{prefuel = 6}",
    # The live plant (wiring.py): steam generators full of water, turbines and converters switched on, charged batteries.
    "steamgen": S + "steam_boiler/steam_generator{water = 1500}", "turbine_on": S + "civ_generator/steam_turbine{enabled = 1}",
    "sealcond": S + "steam_condenser/sealed", "steampipe": S + "fluid_pipe", "steamdrum": _n(S + "station_prop/tank", "steam drum"),
    "smes_full": S + "battery/lithium_ion{anchored = 1; stored_energy = 48000}", "smes_live": S + 'battery/lithium_ion{anchored = 1; stored_energy = 48000; starts_live = 1}', "inverter_on": S + "civ_generator/power_converter/inverter{enabled = 1}",
    "xfmr_on": S + "civ_generator/power_converter/transformer{enabled = 1}", "solarctl": S + "civ_generator/solar{enabled = 1}",
    "solarprop": S + "station_prop/solar_panel", "dpanel": S + "power_point/outlet/panel/secured",
    "riser": I + "connector/riser/secured", "riser_h": I + "connector/riser/secured{alpha = 0; mouse_opacity = 0}",
    "rcore": _n(S + "reactor_core/research", "reactor head"), "pool": S + "spent_fuel_pool",
    "cascade": S + "centrifuge_cascade", "fuelproc": S + "reactor_fuel_processor", "fuelbench": S + "fuel_fabrication_bench",
    "hwplant": _n(S + "heavy_water_plant", "salt purification column"), "convplant": _n(S + "conversion_plant", "fluorination plant"),
    "umill": _n(S + "uranium_mill", "thorium mill"), "coolpump": S + "station_prop/pump",
    "salttank": _n(S + "station_prop/tank", "coolant salt tank"),
    "draintank": _n(S + "station_prop/tank", "fuel salt drain tank"),
    "o2tank": _n(S + "fluid_tank", "oxygen tank"), "n2tank": _n(S + "fluid_tank/plain", "nitrogen tank"),
    "watertank": _n(S + "fluid_tank/plain", "water tank"), "airtank": _n(S + "fluid_tank", "air mix tank"),
    "waterpump": S + 'props/engineprops/waterpump{name = "coolant pump skid"; bound_x = 0}', "fueltank": _n(S + "props/fueltank", "bulk tank"),
    "pump": S + "fluid_pump", "fan": S + "coolingfan", "airfilter": S + "air_filter", "duct": S + "hvac_duct",
    "ahu": S + "hvac_unit/air_handler", "furnace": S + "hvac_unit/furnace", "splitac": _n(S + "split_outdoor_unit", "chiller unit"),
    "ventduct": S + "station_prop/vent_duct", "ballast": _n(S + "station_prop/valve", "manifold valve"),
    "bilge": _n(S + "station_prop/sump_pump", "sump pump"), "sealant": S + "station_prop/sealant",
    "diesel": S + "station_prop/diesel", "bigxfmr": S + "props/power_transformer",
    # workshop and cargo
    "lathe": S + "workshop_machine/lathe/engine", "drillpress": S + "workshop_machine/fitting/drill_press",
    "press": S + "workshop_machine/fitting/hydraulic_press", "rollmill": S + "workshop_machine/rolling_mill",
    "wirebench": S + "workshop_machine/wire_bench", "workbench": S + "component_workbench",
    "toolbench": S + "component_workbench/toolsmith", "repair": S + "repair/workbench", "gunbench": S + "gunbench",
    "assembler": S + "assembler", "loader": S + "assembler/loader", "arm": S + "factory_arm", "fmon": S + "factory_monitor",
    "carshop": _n(S + "car_workshop", "fabrication bay"), "anvil": S + "anvil/steel", "forklift": S + "machinery/forklift",
    "hydrant": S + "fire_hydrant", "reel": S + "fire_pump/reel", "gasblend": S + "gas_blending_panel",
    "detector": S + "metal_detector", "drill": S + "drill", "conveyor": "/obj/machinery/conveyor",
    "recycle": _n(S + "factory_fabricator", "recycler"),
    # orbital
    "gyro": S + "orbit_gyroscope", "rcs": S + "orbit_rcs_jets", "truss": S + "orbit_truss", "pod": S + "orbit_pod",
    "sat": S + "orbit_satellite", "dock": S + "docking_port",
    "radpanel": _n(S + "props/radiator", "radiator panel"),
    "roddrive": _n(S + "station_prop/pump", "control rod drive"),
    "lift": S + "lift_platform/iron", "liftcall": S + "lift_call/button",
    "stair_up": S + "multiz/ladder/ww2/stairsup", "stair_down": S + "multiz/ladder/ww2/stairsdown",
    "ladder_up": S + "multiz/ladder/ww2/up", "ladder_down": S + "multiz/ladder/ww2",
    # pipes and cables
    "bpipe": S + "props/piping/pipe", "spipe": S + "props/piping/small/pipe", "spipel": S + "props/piping/small/pipel",
    "spipet": S + "props/piping/small/pipet", "spipex": S + "props/piping/small/pipex", "pipeup": S + "props/piping/pipe_up",
    "dp": "/obj/effect/decal/piping", "dp_blue": "/obj/effect/decal/piping/blue", "dp_red": "/obj/effect/decal/piping/red",
    "dp_yellow": "/obj/effect/decal/piping/yellow", "dp_green": "/obj/effect/decal/piping/green",
    "dp_man": "/obj/effect/decal/piping/manifold", "dp_bman": "/obj/effect/decal/piping/blue/manifold",
    "dp_meter": "/obj/effect/decal/piping/meter", "cable": S + "cable/yellow", "cable_v": S + 'cable/yellow{icon_state = "vertical"}',
    "hvcable": S + "cable/high_voltage",
    # floor markings
    "warn": D + "industrial/warning", "warnc": D + "industrial/warning/corner", "warnfull": D + "industrial/warning/full",
    "danger": D + "industrial/danger", "hatch": D + "industrial/hatch/yellow", "hatchw": D + "industrial/hatch",
    "outline": D + "industrial/outline/yellow", "outline_b": D + "industrial/outline/blue", "loading": D + "industrial/loading",
    "grid": D + "corner_steel_grid/diagonal", "tech": D + "techfloor", "tech_o": D + "techfloor/orange",
    "techgrid": D + "corner_techfloor_grid/full", "plaque": D + "plaque", "full_red": D + "corner/red/full",
    "full_yellow": D + "corner/yellow/full", "kafel_b": D + "corner_kafel/blue/full", "kafel_g": D + "corner_kafel/green/full",
    "kafel_r": D + "corner_kafel/red/full", "kafel_y": D + "corner_kafel/yellow/full", "kafel_p": D + "corner_kafel/purple/full",
    "kafel_w": D + "corner_kafel/white/full",
    "edge_blue": D + "corner/blue/border", "edge_red": D + "corner/red/border", "edge_green": D + "corner/green/border",
    "edge_yellow": D + "corner/yellow/border", "edge_purple": D + "corner/purple/border", "edge_white": D + "corner/white/border",
    "edge_orange": D + "corner/orange/border", "edge_pale": D + "corner/paleblue/border", "edge_brown": D + "corner/brown/border",
    "dirt": "/obj/effect/decal/cleanable/dirt", "cobweb": "/obj/effect/decal/cleanable/cobweb",
    "cobweb2": "/obj/effect/decal/cleanable/cobweb2", "oil": "/obj/effect/decal/cleanable/blood/oil", "rubbish": "/obj/effect/decal/rubbish",
    "junk": S + "props/junk",
    # doors, windows, railings
    "door": S + "simple_door/key_door/anyone/singledoor", "pdoor": S + "simple_door/key_door/anyone/singledoor/privacy",
    "gdoor": S + "simple_door/key_door/anyone/doubledoor/steel/store_door", "ddoor": S + "simple_door/key_door/anyone/doubledoor/steel",
    "fdoor": S + "simple_door/key_door/anyone/fire_door/steel", "sdoor": S + "simple_door/key_door/anyone/high_sec",
    "bdoor": S + "simple_door/key_door/anyone/blast_door", "hdoor": S + "simple_door/habitat_hatch",
    "cdoor": S + "simple_door/cell",
    "cell1": S + "simple_door/cell{brig_cell = \"cell1\"}", "cell2": S + "simple_door/cell{brig_cell = \"cell2\"}",
    "cell3": S + "simple_door/cell{brig_cell = \"cell3\"}",
    **{f"cell{n}": S + f"simple_door/cell{{brig_cell = \"cell{n}\"}}" for n in (4, 5, 6, 7)},
    # The prison wing's cells: two open downwards (timer on the wall above it), two upwards (on the wall below).
    **{f"timer{n}": S + f"brig_timer{{cell_id = \"cell{n}\"; name = \"cell {n} timer\"; pixel_y = {y}}}" for n, y in ((4, 32), (5, 32), (6, -32), (7, -32))},
    "timer1": S + "brig_timer{cell_id = \"cell1\"; name = \"cell 1 timer\"; pixel_y = 32}",
    "timer2": S + "brig_timer{cell_id = \"cell2\"; name = \"cell 2 timer\"; pixel_y = 32}",
    "timer3": S + "brig_timer{cell_id = \"cell3\"; name = \"cell 3 timer\"; pixel_y = 32}",
    "camera": S + "security_camera{pixel_y = 24}", "seccams": S + "camera_console", "secrecords": S + "security_records",
    "stunbaton": "/obj/item/weapon/melee/stunbaton",
    "edoor": S + "simple_door/key_door/anyone/doubledoor/steel/store_door{escape_dock = 1}",
    "escdock": "/obj/structure/escape_dock{width = 11; height = 10}",
        # The station shuttle (deck3.SHUTTLE): her cabin box, her hull box (the whole
    # craft, engines and jets included) and the fittings only she carries.
    "shuttlebox": "/obj/structure/escape_dock{width = 7; height = 8}",
    "shuttlehull": "/obj/structure/station_shuttle_hull{west = 1; south = 4; width = 9; height = 16}",
    "flightc": _n(S + "station_prop/attitude", "flight console"), "navc": _n(S + "station_prop/radar", "approach radar"),
    "engine": S + 'rocket_section{piece = "V"; icon_state = "section_v"; anchored = 1}',
    "briefcase": I + "weapon/storage/briefcase", "satchel": I + "weapon/storage/backpack/satchel", "backpack": I + "weapon/storage/backpack",
    "commsc": S + "comms_console",
    # Traffic control (code/modules/station_traffic/station_traffic.dm).
    "trafficc": S + "traffic_console", "beacon": S + "approach_beacon",
    "jl": "/obj/effect/landmark{name = \"JoinLateStation\"}", "meta": "/obj/map_metadata/station_crew", "wdoor": S + "simple_door/key_door/anyone/fire_door/steel/watertight",
    "window": S + "window/clean/reinforced/metal{dir = 5}", "bankglass": S + "window/clean/reinforced/bank_glass",
    "rail": S + "railing/built/steel_pipe", "grail": S + "railing/built/glass", "grille": S + "grille",
    "bars": "/obj/covers/jail/steeljail",
    # small items for table tops
    "desklamp": I + "flashlight/lamp/littlelamp/desklamp", "lamp": I + "flashlight/lamp", "toolbox": I + "weapon/storage/toolbox/mechanical",
    "etoolbox": I + "weapon/storage/toolbox/electrical", "rtoolbox": I + "weapon/storage/toolbox/emergency",
    "firstaid": I + "weapon/storage/firstaid/adv", "surgkit": I + "weapon/storage/firstaid/surgery", "paperbin": I + "weapon/paper_bin",
    "clipboard": I + "weapon/clipboard", "folder_b": I + "weapon/folder/blue", "folder_r": I + "weapon/folder/red",
    "folder_y": I + "weapon/folder/yellow", "book": I + "weapon/book",
    "whiskey": I + "weapon/reagent_containers/food/drinks/bottle/whiskey", "wine": I + "weapon/reagent_containers/food/drinks/bottle/wine",
    "gin": I + "weapon/reagent_containers/food/drinks/bottle/gin", "vodka": I + "weapon/reagent_containers/food/drinks/bottle/vodka",
    "rum": I + "weapon/reagent_containers/food/drinks/bottle/rum", "cognac": I + "weapon/reagent_containers/food/drinks/bottle/cognac",
    "glass": I + "weapon/reagent_containers/food/drinks/drinkingglass", "mug": I + "weapon/reagent_containers/food/drinks/drinkingglass/mug",
    "beermug": I + "weapon/reagent_containers/food/drinks/drinkingglass/beermug", "shaker": I + "weapon/reagent_containers/food/drinks/shaker",
    "teapot": I + "weapon/reagent_containers/food/drinks/teapot", "beaker": I + "weapon/reagent_containers/glass/beaker",
    "lbeaker": I + "weapon/reagent_containers/glass/beaker/large", "bucket": I + "weapon/reagent_containers/glass/bucket/steel",
    "fireext": I + "weapon/reagent_containers/glass/fire_extinguisher", "box": I + "weapon/storage/box",
    "donuts": I + "weapon/storage/fancy/donut_box", "plate": I + "kitchen/plate", "bowl": I + "kitchen/snack_bowl", "tray_i": I + "trash/tray",
}
# When the grid is short, the air plant is the last to be cut (a power meter's priority setting).
for _key, _path in P.items():
    if _path.startswith(S + "life_support"):
        P[_key] = _path[:-1] + "; grid_power_priority = 1}" if _path.endswith("}") else _path + "{grid_power_priority = 1}"

# Palette entries a person can walk through (everything else blocks a tile in the reachability check).
WALKABLE = {
    "chair", "bchair", "rchair", "ochair", "lchair", "exec", "comfy", "wchair", "booth_l", "booth_r", "bench", "sofa",
    "sofa_l", "sofa_r", "fsofa", "fsofa_l", "fsofa_r", "csofa", "csofa_c", "cmd", "wheelchair", "barber", "pew_l", "pew_r", "bed", "bunk",
    "lbunk", "padded", "psych", "roller", "fieldbed", "rug", "rug2", "pelt", "mat", "light", "bulb", "redbulb", "ext",
    "aid", "defib", "notice", "wclock", "speaker", "vent", "airalarm", "mapdisp", "info", "liquor", "wallcab", "mirror",
    "curtain", "curtain_s", "curtain_m", "curtain_b", "conveyor", "truss", "dock", "lift", "liftcall", "stair_up",
    "stair_down", "ladder_up", "ladder_down", "dp", "dp_blue", "dp_red", "dp_yellow", "dp_green", "dp_man", "dp_bman",
    "dp_meter", "cable", "cable_v", "hvcable", "warn", "warnc", "warnfull", "danger", "hatch", "hatchw", "outline",
    "outline_b", "loading", "grid", "tech", "tech_o", "techgrid", "plaque", "full_red", "full_yellow", "kafel_b",
    "kafel_g", "kafel_r", "kafel_y", "kafel_p", "kafel_w", "dirt", "cobweb", "cobweb2", "oil", "rubbish", "shower",
    "toilet", "urinal", "sink", "ksink", "rail", "grail", "growlight", "duct", "flowers", "rope", "iv", "tray",
    "desklamp", "lamp", "toolbox", "etoolbox", "rtoolbox", "firstaid", "surgkit", "paperbin", "clipboard", "folder_b",
    "folder_r", "folder_y", "book", "whiskey", "wine", "gin", "vodka", "rum", "cognac", "glass", "mug", "beermug",
    "shaker", "teapot", "beaker", "lbeaker", "bucket", "fireext", "box", "donuts", "plate", "bowl", "tray_i",
}
WALKABLE |= {f"timer{n}" for n in range(1, 8)} | {"camera", "medbed", "jl", "escdock", "shuttlebox", "shuttlehull", "briefcase", "satchel", "backpack"} | {k for k in P if k.startswith(("s_", "paint", "poster", "flag_", "logo_", "edge_"))} | {"menu"}
# Markings that do not count as furnishing in the bare-floor figure.
MARKS_ONLY = {"light", "bulb", "redbulb", "cable", "cable_v", "hvcable", "dirt", "cobweb", "cobweb2", "jl", "escdock", "shuttlebox", "shuttlehull"} | {k for k in P if k.startswith("edge_")}

DOORS = {"+": None, "G": "gdoor", "K": "sdoor", "B": "bdoor", "H": "hdoor", "F": "fdoor", "J": "cdoor", "Q": "ddoor"}

# The steel grid decal only comes as corner pieces (one to three quarters of a
# tile), so a grating band lays both diagonals: a whole grid on every tile.
# Legend shared by every template. A value is a comma list of palette keys,
# each with an optional :dir; "@" hangs the objects on a wall tile, "~key"
# sets the floor, "_" marks a tile covered by a larger neighbour sprite.
BASE = {
    "p": "plant", "P": "bigplant", "l": "locker", "c": "crate", "r": "rack", "s": "shelf", "f": "filing",
    "k": "bookcase", "w": "wcooler", "i": "bin", "n": "nightstand", "e": "bench", "j": "bigcrate",
    "L": "@,light", "E": "@,ext", "N": "@,notice", "V": "@,vent", "A": "@,airalarm", "I": "@,speaker",
    "!": "hatch", ",": "grid:2,grid:4", "*": "outline", "\"": "loading", "`": "tech", "'": "dirt",
    "_": "_",
}
CHAIR_DIRS = {"^": 1, "v": 2, ">": 4, "<": 8}
VENDING = ["v_drinks", "v_snack", "v_hot", "v_cola", "v_food", "v_cig", "v_meal"]
DESK_ITEMS = ["paperbin", "folder_b", "clipboard", "mug", "folder_y", "book", "folder_r", "desklamp"]


class Tmpl:
    """One room: ASCII rows (top to bottom, walls included) plus its legend and floors."""

    def __init__(self, name, art, floor="steel", f2=None, f3=None, L=None, chair="ochair", table="table",
                 door="door", sign=None, rugs=(), names=None, label=True, top="pc", wall=None, hall=False, shell=None):
        rows = art.split("\n")
        if rows and rows[0] == "":
            rows = rows[1:]
        if rows and rows[-1] == "":
            rows = rows[:-1]
        width = max(len(r) for r in rows)
        # a row may stop early where the room steps in (trailing blanks are outside the room)
        bad = [i for i, r in enumerate(rows) if len(r) != width and not r.rstrip().endswith(("#", "=", "X"))]
        if bad:
            raise SystemExit(f"template {name!r}: rows {bad} are not {width} wide: {[len(r) for r in rows]}")
        rows = [r.ljust(width) for r in rows]
        self.name, self.rows, self.w, self.h = name, rows, width, len(rows)
        self.floor, self.f2, self.f3 = floor, f2, f3
        self.legend = dict(BASE)
        self.legend.update(L or {})
        self.chair, self.table, self.door, self.sign, self.top = chair, table, door, sign, top
        self.rugs, self.names, self.label, self.wall, self.hall = rugs, names or {}, label, wall, hall
        self.shell = shell  # a wall type for the whole outline, outer walls too (a craft with a hull of its own)


class Placed:
    def __init__(self, t, x, ytop):
        self.t, self.x, self.ytop = t, x, ytop
        self.x2, self.ybot = x + t.w - 1, ytop - t.h + 1


class Level:
    def __init__(self, z, short, title, slug, deck=True):
        self.z, self.short, self.title, self.slug, self.deck = z, short, title, slug, deck
        self.kind, self.turf, self.area, self.objs = {}, {}, {}, {}
        self.bare_ok, self.walltype, self.exterior = {}, {}, set()
        self.shell, self.mounts, self.roofs = {}, {}, set()
        self.rooms, self.notes, self.airlocks, self.warnings = [], [], [], []
        self.halls, self.seeds, self.out, self.soft = [], [], {}, set()
        self.cable_run = set()
        self.vend_i = self.item_i = 0
        self.structure = f"{short} - Hull and structure"

    # -- drawing
    def _set_floor(self, x, y, floor, area, default):
        self.kind[x, y] = "floor"
        self.turf[x, y] = FLOORS[floor]
        self.area[x, y] = area
        self.objs.setdefault((x, y), [])
        self.bare_ok[x, y] = default

    def _set_wall(self, x, y, objs=(), walltype=None):
        self.kind[x, y] = "wall"
        self.objs[x, y] = list(objs)
        if walltype:
            self.walltype[x, y] = walltype

    def hall(self, name, x1, y1, x2, y2, floor="steel", label=None):
        """A hallway rectangle; its border walls give way to any room stamped later."""
        area = f"{self.short} - {name}"
        for y in range(y1, y2 + 1):
            for x in range(x1, x2 + 1):
                if self.kind.get((x, y)) == "floor":
                    continue
                self._set_floor(x, y, floor, area, True)
        for y in range(y1 - 1, y2 + 2):
            for x in range(x1 - 1, x2 + 2):
                if self.kind.get((x, y)) is None:
                    self._set_wall(x, y)
                    self.soft.add((x, y))
        self.halls.append((name, x1, y1, x2, y2))
        if label:
            self.rooms.append((name, *label))

    def stamp(self, t, x, ytop):
        area = f"{self.short} - {t.name}"
        rug = {}
        for (floor, c1, r1, c2, r2) in t.rugs:
            for r in range(r1, r2 + 1):
                for c in range(c1, c2 + 1):
                    rug[c, r] = floor
        cells = []
        for r, row in enumerate(t.rows):
            for c, ch in enumerate(row):
                if ch == " ":
                    continue
                X, Y = x + c, ytop - r
                if not (2 <= X <= W - 1 and 2 <= Y <= H - 1):
                    raise SystemExit(f"z{self.z} {t.name!r}: tile {X},{Y} is off the map")
                old = self.kind.get((X, Y))
                spec = self._spec(t, ch, rug.get((c, r)))
                kind = spec[0]
                if t.shell and kind in ("wall", "window"):
                    self.shell[X, Y] = t.shell
                if kind == "wall":
                    if old in ("door", "window"):
                        continue
                    if old == "floor":
                        raise SystemExit(f"z{self.z} {t.name!r}: wall at {X},{Y} lands on floor of {self.area[X, Y]!r}")
                    prev = self.objs.get((X, Y), []) if old == "wall" else []
                    self._set_wall(X, Y, prev + [o for o in spec[2] if o not in prev], spec[3] or self.walltype.get((X, Y)))
                    self.soft.discard((X, Y))
                    continue
                if old == "wall" and kind == "floor" and (X, Y) not in self.soft:
                    raise SystemExit(f"z{self.z} {t.name!r}: floor at {X},{Y} lands on a wall of another room")
                if old == "floor" or (old in ("door", "window") and kind == "floor"):
                    raise SystemExit(f"z{self.z} {t.name!r}: {kind} at {X},{Y} overlaps {self.area.get((X, Y))!r}")
                if old in ("door", "window"):
                    continue
                if kind in ("door", "window"):
                    self.kind[X, Y] = kind
                    self.turf[X, Y] = FLOORS[spec[1] or t.floor]
                    self.area[X, Y] = area
                    self.objs[X, Y] = list(spec[2])
                    self.bare_ok[X, Y] = False
                    if spec[4]:
                        self.exterior.add((X, Y))
                        self.airlocks.append((X, Y, spec[4]))
                    continue
                self._set_floor(X, Y, spec[1] or t.floor, area, spec[1] is None)
                self.objs[X, Y] = list(spec[2])
                cells.append((X, Y))
                if ch in t.names:
                    self.seeds.append((X, Y, f"{self.short} - {t.names[ch]}", t.names[ch]))
        p = Placed(t, x, ytop)
        if t.label and not t.names:
            xs = [c[0] for c in cells] or [x]
            ys = [c[1] for c in cells] or [ytop]
            self.rooms.append((t.name, min(xs), min(ys), max(xs), max(ys)))
        return p

    def _obj(self, key, d=None):
        if key not in P:
            raise SystemExit(f"unknown palette key {key!r}")
        return (key, d)

    def _spec(self, t, ch, rugfloor):
        """-> (kind, floor or None, [(key, dir)], walltype, airlock name)"""
        if ch == "#":
            return ("wall", None, [], t.wall, None)
        if ch == "%":
            return ("wall", None, [], SHIELD, None)
        if ch == "S" and t.sign:
            return ("wall", None, [self._obj(t.sign)], t.wall, None)
        if ch in DOORS and ch not in t.legend:
            return ("door", rugfloor, [self._obj(DOORS[ch] or t.door)], None, None)
        if ch == "=":
            return ("window", rugfloor, [self._obj("window")], None, None)
        floor = rugfloor
        if ch == ".":
            return ("floor", floor, [], None, None)
        if ch == ":":
            return ("floor", t.f2, [], None, None)
        if ch == ";":
            return ("floor", t.f3, [], None, None)
        if ch.isdigit():
            return ("floor", floor, [], None, None)
        if ch in CHAIR_DIRS and ch not in t.legend:
            return ("floor", floor, [self._obj(t.chair, CHAIR_DIRS[ch])], None, None)
        if ch == "t" and ch not in t.legend:
            return ("floor", floor, [self._obj(t.table)], None, None)
        if ch == "C" and ch not in t.legend:
            return ("floor", floor, [self._obj(t.table), self._obj(t.top)], None, None)
        if ch == "a" and ch not in t.legend:
            self.item_i += 1
            return ("floor", floor, [self._obj(t.table), self._obj(DESK_ITEMS[self.item_i % len(DESK_ITEMS)])], None, None)
        if ch == "m" and ch not in t.legend:
            self.vend_i += 1
            return ("floor", floor, [self._obj(VENDING[self.vend_i % len(VENDING)])], None, None)
        if ch not in t.legend:
            raise SystemExit(f"template {t.name!r}: no legend for {ch!r}")
        kind, objs, airlock = "floor", [], None
        for atom in t.legend[ch].split(","):
            atom = atom.strip()
            if atom == "@":
                kind = "wall"
            elif atom == "_":
                objs.append(("_", None))
            elif atom.startswith("~"):
                floor = atom[1:]
                if floor not in FLOORS:
                    raise SystemExit(f"template {t.name!r}: unknown floor {floor!r}")
            elif atom.startswith("airlock="):
                kind, airlock = "door", atom.split("=", 1)[1]
            elif atom.startswith("door="):
                kind = "door"
                objs.append(self._obj(atom.split("=", 1)[1]))
            elif atom == "T":
                objs.append(self._obj(t.table))
            elif atom:
                key, _, d = atom.partition(":")
                objs.append(self._obj(key, int(d) if d else None))
        if kind == "wall":
            return ("wall", None, objs, t.wall, None)
        if kind == "door":
            return ("door", floor, objs or [self._obj("hdoor")], None, airlock)
        return ("floor", floor, objs, None, None)

    def strip(self, x, y, anchor, templates, end=None):
        """Pack templates sharing walls. anchor S: bottoms on row y, going east. anchor N: tops on row y.
        anchor E: right edges on column x, going down from y. anchor W: left edges on column x."""
        placed = []
        for t in templates:
            if anchor == "S":
                placed.append(self.stamp(t, x, y + t.h - 1))
                x += t.w - 1
            elif anchor == "N":
                placed.append(self.stamp(t, x, y))
                x += t.w - 1
            elif anchor == "E":
                placed.append(self.stamp(t, x - t.w + 1, y))
                y -= t.h - 1
            else:
                placed.append(self.stamp(t, x, y))
                y -= t.h - 1
        got = x if anchor in "SN" else y
        if end is not None and got != end:
            sizes = [(t.name, t.w if anchor in "SN" else t.h) for t in templates]
            raise SystemExit(f"z{self.z} strip ends at {got}, expected {end}: {sizes}")
        return placed

    def put(self, x, y, key, d=None):
        if self.kind.get((x, y)) != "floor":
            raise SystemExit(f"z{self.z} put {key} at {x},{y}: not floor")
        self.objs[x, y].append(self._obj(key, d))

    def outside(self, x, y, key, d=None, mount=None):
        """An object out in vacuum. mount names a floor for it to stand on (an open
        grating frame off the hull); folded, that floor is the look of its rooftop piece."""
        if self.kind.get((x, y)) is not None:
            raise SystemExit(f"z{self.z} outside object {key} at {x},{y} is not in vacuum")
        self.out.setdefault((x, y), []).append(self._obj(key, d))
        if mount:
            self.mounts[x, y] = FLOORS[mount]

    def roof_over(self, below):
        """Lays the hull top of the level below wherever this level has nothing over it. Folded, it
        is an open rooftop: it keeps that level's air in and gives a spacewalk something to stand on."""
        self.roofs = {c for c in below.kind if self.kind.get(c) is None and not below.area[c].endswith(" shaft")}

    # -- queries
    def blocked(self, x, y):
        return any(k == "_" or k not in WALKABLE for (k, _d) in self.objs.get((x, y), []))

    def walkable(self, x, y):
        k = self.kind.get((x, y))
        return k == "door" or (k == "floor" and not self.blocked(x, y))

    def plain_wall(self, x, y):
        return self.kind.get((x, y)) == "wall" and not self.objs.get((x, y))

    def in_easement(self, x, y):
        """True on the two tiles straight out from either side of a door: the clear
        space someone needs to step through it and on past."""
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            for k in (1, 2):
                if self.kind.get((x - dx * k, y - dy * k)) == "door":
                    return all(self.kind.get((x - dx * j, y - dy * j)) == "floor" for j in range(1, k))
        return False

    def closet(self, x, y, limit=4):
        """True when the floor behind a door at this tile is a walk-in cupboard of at most limit tiles."""
        seen, queue = {(x, y)}, deque([(x, y)])
        while queue:
            cx, cy = queue.popleft()
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                c = (cx + dx, cy + dy)
                if c not in seen and self.kind.get(c) == "floor":
                    seen.add(c)
                    if len(seen) > limit:
                        return False
                    queue.append(c)
        return True

    def easement_faults(self):
        """Doors and halls without room to pass: a door whose landing is boxed in
        (the tile beyond blocked and fewer than two ways on), a hall tile beyond
        a door that is blocked, or a hall cross-section with under two clear tiles."""
        faults = []
        hall_areas = {f"{self.short} - {h[0]}" for h in self.halls}
        for (x, y), k in sorted(self.kind.items()):
            if k != "door":
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                a, b = (x + dx, y + dy), (x + 2 * dx, y + 2 * dy)
                if self.kind.get(a) != "floor" or self.closet(*a):
                    continue
                beyond = self.kind.get(b) != "floor" or self.walkable(*b)
                if self.area.get(a) in hall_areas:
                    if not beyond:
                        faults.append(f"hall tile {b} beyond the door at {x},{y} is blocked ({self.area[a]})")
                    continue
                sides = [(a[0] + dy, a[1] + dx), (a[0] - dy, a[1] - dx)]
                if not beyond and sum(1 for c in sides if self.walkable(*c)) < 2:
                    faults.append(f"door at {x},{y} opens onto a boxed-in tile {a} ({self.area[a]})")
        for (name, x1, y1, x2, y2) in self.halls:
            horizontal = (x2 - x1) > (y2 - y1)
            for pos in (range(x1, x2 + 1) if horizontal else range(y1, y2 + 1)):
                cells = [(pos, y) for y in range(y1, y2 + 1)] if horizontal else [(x, pos) for x in range(x1, x2 + 1)]
                cells = [c for c in cells if self.kind.get(c) == "floor" and self.area.get(c) == f"{self.short} - {name}"]
                if len(cells) >= 2 and sum(1 for c in cells if self.walkable(*c)) < 2:
                    faults.append(f"{name} narrows to one clear tile at {cells[0]}")
        return faults

    # -- finishing
    def finish(self, links, start):
        n4 = ((1, 0), (-1, 0), (0, 1), (0, -1))
        # 1. enclosed voids become structure
        seen, queue = {(1, 1)}, deque([(1, 1)])
        while queue:
            x, y = queue.popleft()
            for dx, dy in n4:
                c = (x + dx, y + dy)
                if 1 <= c[0] <= W and 1 <= c[1] <= H and c not in seen and self.kind.get(c) is None:
                    seen.add(c)
                    queue.append(c)
        for y in range(1, H + 1):
            for x in range(1, W + 1):
                if self.kind.get((x, y)) is None and (x, y) not in seen:
                    self._set_wall(x, y)
        vac = lambda x, y: self.kind.get((x, y)) is None
        # 2. windows on the outside become sealed viewports in the shell
        for (x, y), k in list(self.kind.items()):
            if k == "window" and any(vac(x + dx, y + dy) for dx, dy in n4):
                self.kind[x, y] = "wall"
        # 3. airlocks and the hull check
        for (x, y), k in self.kind.items():
            if k not in ("floor", "door"):
                continue
            for dx, dy in n4:
                if vac(x + dx, y + dy):
                    if (x, y) in self.exterior:
                        self.out.setdefault((x + dx, y + dy), []).append(("dock", None))
                    else:
                        raise SystemExit(f"z{self.z}: hull hole at {x},{y} ({self.area.get((x, y))})")
        for (x, y) in self.exterior:
            if not any(vac(x + dx, y + dy) for dx, dy in n4):
                raise SystemExit(f"z{self.z}: airlock at {x},{y} does not face vacuum")
        # 4. wall types
        for (x, y), k in self.kind.items():
            if k != "wall":
                continue
            outer = any(vac(x + dx, y + dy) for dx in (-1, 0, 1) for dy in (-1, 0, 1))
            self.turf[x, y] = self.shell.get((x, y)) or (HULL if outer else (self.walltype.get((x, y)) or BULK))
            self.area[x, y] = self.structure
        # 5. named sub-areas
        for (sx, sy, area, name) in self.seeds:
            cells, queue = {(sx, sy)}, deque([(sx, sy)])
            while queue:
                x, y = queue.popleft()
                for dx, dy in n4:
                    c = (x + dx, y + dy)
                    if c not in cells and self.kind.get(c) == "floor":
                        cells.add(c)
                        queue.append(c)
            for c in cells:
                self.area[c] = area
            xs, ys = [c[0] for c in cells], [c[1] for c in cells]
            self.rooms.append((name, min(xs), min(ys), max(xs), max(ys)))
        for (x, y), k in self.kind.items():
            if k in ("door", "window"):
                for dx, dy in n4:
                    if self.kind.get((x + dx, y + dy)) == "floor":
                        self.area[x, y] = self.area[x + dx, y + dy]
                        break
        # 6. vertical links
        for key, (label, kind, (x1, y1, x2, y2)) in links.items():
            cells = [(x, y) for y in range(y1, y2 + 1) for x in range(x1, x2 + 1)]
            for c in cells:
                if self.kind.get(c) != "floor":
                    raise SystemExit(f"z{self.z}: {key} shaft cell {c} is {self.kind.get(c)}, expected floor")
                self.objs[c] = []
                self.turf[c] = FLOORS["plate"]
                self.area[c] = f"{self.short} - {label} shaft"
                self.bare_ok[c] = False
            if kind == "lift":
                # Folded onto storeys (storeys.json), a lift is a car on Deck 1 riding
                # an open one-tile shaft over it; the rest of the cab is landing floor
                # on every level, with the call button beside the shaft.
                if self.z == 1:
                    self.objs[x1, y1].append(("lift", None))
                else:
                    self.turf[x1, y1] = SHAFT
                self.objs[x2, y1].append(("liftcall", None))
            else:
                up, down = ("stair_up", "stair_down") if kind == "stairs" else ("ladder_up", "ladder_down")
                if self.z < 5:
                    self.objs[cells[0]].append((up, None))
                if self.z > 1:
                    self.objs[cells[-1]].append((down, None))
        # 7. wall fittings face the room they hang in; lights go up along every wall
        def facing(x, y):
            for d, (dx, dy) in ((2, (0, -1)), (1, (0, 1)), (4, (1, 0)), (8, (-1, 0))):
                if self.kind.get((x + dx, y + dy)) == "floor":
                    return d
            return None
        lights = []
        for (x, y), k in sorted(self.kind.items()):
            if k != "wall":
                continue
            d = facing(x, y)
            objs = self.objs[x, y]
            if objs and d:
                self.objs[x, y] = [(key, d if (key in ("light", "bulb", "redbulb", "airalarm") and dd is None) else dd) for key, dd in objs]
                if any(key in ("light", "bulb", "redbulb") for key, _ in objs):
                    lights.append((x, y))
        gap = 5 if self.deck else 6
        for (x, y), k in sorted(self.kind.items()):
            if k != "wall" or self.objs[x, y]:
                continue
            d = facing(x, y)
            if d is None or any(abs(x - lx) + abs(y - ly) < gap for lx, ly in lights):
                continue
            self.objs[x, y] = [("light" if self.deck else "bulb", d)]
            lights.append((x, y))
        # 7b. every room gets an air alarm, an extinguisher cabinet and an intercom on spare wall; halls a run of them
        by_area, shielded = {}, {}
        for (x, y), k in sorted(self.kind.items()):
            if k != "wall" or self.objs[x, y]:
                continue
            d = facing(x, y)
            if d is None:
                continue
            dx, dy = {2: (0, -1), 1: (0, 1), 4: (1, 0), 8: (-1, 0)}[d]
            walls = shielded if self.turf.get((x, y)) == SHIELD else by_area
            walls.setdefault(self.area[x + dx, y + dy], []).append((x, y))
        hall_areas = {f"{self.short} - {h[0]}" for h in self.halls}
        hall_run = ["ext", "notice", "speaker", "airalarm", "aid", "speaker"] if self.deck else ["ext", "airalarm", "speaker"]
        for area, spots in sorted(by_area.items()):
            if area.endswith(" shaft"):
                continue
            if area in hall_areas:
                run = spots[2::7 if self.deck else 11]
                for i, c in enumerate(run):
                    # A hall too short for the whole run ends it with its air alarm.
                    key = "airalarm" if i == len(run) - 1 < hall_run.index("airalarm") else hall_run[i % len(hall_run)]
                    self.objs[c] = [(key, facing(*c) if key == "airalarm" else None)]
                continue
            want = ["airalarm"] + (["ext"] if len(spots) >= 6 else []) + (["speaker"] if len(spots) >= 10 and self.deck else [])
            for i, key in enumerate(want):
                c = spots[(i * len(spots)) // len(want) + len(spots) // (2 * len(want))]
                self.objs[c] = [(key, facing(*c) if key == "airalarm" else None)]
        # A room with nothing but shield walls around it gets the alarm alone.
        for area, spots in shielded.items():
            if area not in by_area and not area.endswith(" shaft"):
                c = spots[len(spots) // 2]
                self.objs[c] = [("airalarm", facing(*c))]
        # 8. nothing dense stands in a doorway
        for (x, y), k in self.kind.items():
            if k != "door":
                continue
            for dx, dy in n4:
                c = (x + dx, y + dy)
                if self.kind.get(c) == "floor" and self.blocked(*c):
                    self.warnings.append(f"cleared furniture in front of the door at {x},{y} ({self.area[c]})")
                    self.objs[c] = [o for o in self.objs[c] if o[0] in WALKABLE]
        # 8b. easements: room to step through every door and to pass in every hall
        faults = self.easement_faults()
        if faults:
            raise SystemExit(f"z{self.z}: {len(faults)} easement fault(s):\n  " + "\n  ".join(faults))
        # 8c. a room name for Look Around on every storey (room_descriptions.dm): the folded
        # map keeps Deck 1's areas under every storey, so upper rooms carry their name here.
        self.room_marks = {}
        done = set()
        for c, k in sorted(self.kind.items()):
            if k != "floor" or c in done or self.area[c].endswith(" shaft"):
                continue
            part, queue = {c}, deque([c])
            while queue:
                x, y = queue.popleft()
                for dx, dy in n4:
                    o = (x + dx, y + dy)
                    if o not in part and self.kind.get(o) == "floor" and self.area.get(o) == self.area[c]:
                        part.add(o)
                        queue.append(o)
            done |= part
            # Not under a machine wider than its tile: a solid one leaves no room air there to name.
            clear = [t for t in part if all(k != "_" for k, _d in self.objs.get(t, []))]
            self.room_marks[min(clear or part, key=lambda t: (-t[1], t[0]))] = self.area[c]
        # 9. every room is reachable on foot
        seen, queue = {start}, deque([start])
        if not self.walkable(*start):
            raise SystemExit(f"z{self.z}: start {start} is not walkable")
        while queue:
            x, y = queue.popleft()
            for dx, dy in n4:
                c = (x + dx, y + dy)
                if c not in seen and self.walkable(*c):
                    seen.add(c)
                    queue.append(c)
        areas = {a for c, a in self.area.items() if self.kind[c] == "floor"}
        reached = {self.area[c] for c in seen}
        if areas - reached:
            raise SystemExit(f"z{self.z}: unreachable rooms: {sorted(areas - reached)}")
        stranded = {}
        for c, k in sorted(self.kind.items()):
            if k == "floor" and self.walkable(*c) and c not in seen:
                stranded.setdefault(self.area[c], []).append(c)
        for a, cells in sorted(stranded.items()):
            self.warnings.append(f"{len(cells)} walkable tile(s) cut off inside {a}, first at {cells[0]}")

    def metrics(self):
        """Per room: floor tiles, bare tiles (default floor, no furnishing or marking) and open tiles (walkable)."""
        rooms = {}
        halls = {f"{self.short} - {h[0]}" for h in self.halls}
        for c, k in self.kind.items():
            if k != "floor":
                continue
            a = self.area[c]
            tot, bare, free = rooms.get(a, (0, 0, 0))
            furnished = any(key not in MARKS_ONLY for key, _ in self.objs[c])
            rooms[a] = (tot + 1, bare + (1 if (self.bare_ok.get(c) and not furnished) else 0),
                        free + (0 if self.blocked(*c) else 1))
        return rooms, halls

    def tile_text(self, x, y):
        k = self.kind.get((x, y))
        if k is None:
            objs = self.out.get((x, y), [])
            return ",".join([_fmt(o) for o in objs] + [self.mounts.get((x, y), HULL_TOP if (x, y) in self.roofs else SPACE), SPACE_AREA])
        objs = [_fmt(o, self.z - 1) for o in self.objs.get((x, y), []) if o[0] != "_"]
        if (x, y) in self.room_marks:
            objs.append(f'{ROOM_MARK}{{room_name = "{self.room_marks[x, y]}"; room_storey = {self.z - 1}}}')
        return ",".join(objs + [self.turf[x, y], f'{ROOM_AREA}{{name = "{self.area[x, y]}"}}'])


# Marks the storey map converter brings down to the surface tile: they keep
# their storey in storey_fitting (code/modules/multiz/storey_spawns.dm).
STOREY_MARKS = {"jl"}
# Wild plants need the ground and cannot be storey fittings: over Deck 1 the
# greenery is potted plants and flower beds.
STOREY_SWAPS = {"bigplant": "plant", "fern": "plant", "tree": "plant", "cherry": "plant", "flowers": "flowerbed"}


# A room's name for Look Around, one per room on each level (room_descriptions.dm).
ROOM_MARK = "/obj/structure/room_description"


def _fmt(o, storey=0):
    key, d = o
    if storey:
        key = STOREY_SWAPS.get(key, key)
    path = P[key]
    if storey and key in STOREY_MARKS:
        path = path[:-1] + f"; storey_fitting = {storey}}}"
    if d is None:
        return path
    if path.endswith("}"):
        return path[:-1] + f"; dir = {d}}}"
    return f"{path}{{dir = {d}}}"


# ---------------------------------------------------------------- shared skeleton
# Every level uses one hallway skeleton, so lifts, stairs and tubes line up:
# a ring (x 21-107, y 38-60) with two cross halls. Shaft cells x1,y1,x2,y2.
LINKS = {
    "TL-A": ("Turbolift A", "lift", (47, 53, 48, 54)),
    "TL-B": ("Turbolift B", "lift", (80, 53, 81, 54)),
    "ST-W": ("Stairwell West", "stairs", (47, 44, 48, 45)),
    "ST-E": ("Stairwell East", "stairs", (80, 44, 81, 45)),
    "JT-1": ("Jefferies tube 1", "tube", (47, 56, 48, 56)),
    "JT-2": ("Jefferies tube 2", "tube", (80, 56, 81, 56)),
    "JT-3": ("Jefferies tube 3", "tube", (18, 49, 19, 49)),
    "JT-4": ("Jefferies tube 4", "tube", (109, 49, 110, 49)),
    "JT-5": ("Jefferies tube 5", "tube", (34, 36, 35, 36)),
    "JT-6": ("Jefferies tube 6", "tube", (93, 62, 94, 62)),
}
START = (50, 50)


def flip(t, name=None):
    """The same room mirrored top to bottom (for the other side of a hallway)."""
    swap = {"^": "v", "v": "^"}
    art = "\n".join("".join(swap.get(ch, ch) for ch in row) for row in reversed(t.rows))
    f = Tmpl(name or t.name, art, t.floor, t.f2, t.f3, None, t.chair, t.table, t.door, t.sign,
             [(fl, c1, t.h - 1 - r2, c2, t.h - 1 - r1) for (fl, c1, r1, c2, r2) in t.rugs], t.names, t.label, t.top, t.wall)
    f.legend = t.legend
    return f


def mirror(t, name=None):
    """The same room mirrored left to right."""
    swap = {"<": ">", ">": "<", "[": "]", "]": "["}
    art = "\n".join("".join(swap.get(ch, ch) for ch in reversed(row)) for row in t.rows)
    f = Tmpl(name or t.name, art, t.floor, t.f2, t.f3, None, t.chair, t.table, t.door, t.sign,
             [(fl, t.w - 1 - c2, r1, t.w - 1 - c1, r2) for (fl, c1, r1, c2, r2) in t.rugs], t.names, t.label, t.top, t.wall)
    f.legend = t.legend
    return f


CORE_W_N = Tmpl("Service core", """
####
#..H
####
#..+
#..+
####
#r.+
#ic#
####
""", floor="plate", door="ddoor", label=False, names={}, L={"r": "rack,toolbox", "c": "scrate", "i": "bin"})
CORE_W_S = Tmpl("Service core", """
####
#sc#
#d.+
####
#..+
#..+
####
#R.+
####
""", floor="plate", door="ddoor", label=False, L={"s": "shelf,fireext", "c": "crate", "d": "decklocker", "R": "reel", "x": "v_emerg"})
CORE_E_N = mirror(CORE_W_N)
CORE_E_S = mirror(CORE_W_S)
TUBE_N = "####\n#..#\n#H##"  # shaft row above a hallway
TUBE_S = "#H##\n#..#\n####"  # shaft row below a hallway


def tube(rows_above=0, south=False):
    pad = ["####"] * rows_above
    rows = (TUBE_S.split("\n") + pad) if south else (pad + TUBE_N.split("\n"))
    return Tmpl("Jefferies tube closet", "\n".join(rows), floor="plate", label=False)


TUBE_W = Tmpl("Jefferies tube closet", "############\n#########..H\n############", floor="plate", label=False)
TUBE_E = Tmpl("Jefferies tube closet", "############\nH..#########\n############", floor="plate", label=False)


def deck_skeleton(L, north, south, west, east, crossw, crosse, floor="steel", floors=None, south_from=21):
    """The halls of one level. west or east None leaves that side of the ring out: a
    department takes the strip over (a room stamped at x 20-24 or 104-108). floors gives
    a hall a floor of its own by name."""
    f = lambda name: (floors or {}).get(name, floor)
    L.hall(north, 21, 58, 107, 60, f(north), label=(30, 58, 44, 60))
    L.hall(south, south_from, 38, 107, 40, f(south), label=(84, 38, 98, 40))
    if west:
        L.hall(west, 21, 41, 23, 57, f(west), label=(21, 44, 23, 54))
    if east:
        L.hall(east, 105, 41, 107, 57, f(east), label=(105, 44, 107, 54))
    L.hall(crossw, 50, 41, 51, 57, f(crossw), label=(50, 46, 51, 52))
    L.hall(crosse, 77, 41, 78, 57, f(crosse), label=(77, 46, 78, 52))
    L.stamp(CORE_W_N, 46, 57)
    L.stamp(CORE_W_S, 46, 49)
    L.stamp(CORE_E_N, 79, 57)
    L.stamp(CORE_E_S, 79, 49)


def dress_halls(L, colour="blue", sections=None, mids=None, plain=(), cycle=("plant", "v", "bin", "plant", "wcooler", "v")):
    """Centre stripe, coloured edge lines and hallway furniture along blank walls.

    sections maps a palette colour to the rooms whose frontage wears it, so a hall's
    edge lines show which department is behind the wall. mids gives a hall's centre
    stripe a floor of its own; halls in plain have no edge lines (wood and carpet)."""
    front = {f"{L.short} - {room}": c for c, rooms in (sections or {}).items() for room in rooms}
    n4 = {1: (0, 1), 2: (0, -1), 4: (1, 0), 8: (-1, 0)}
    hall_areas = {f"{L.short} - {h[0]}" for h in L.halls}
    is_hall = lambda c: L.kind.get(c) == "floor" and L.area.get(c) in hall_areas
    n = 0
    for (name, x1, y1, x2, y2) in L.halls:
        wide = min(x2 - x1, y2 - y1) + 1
        horizontal = (x2 - x1) > (y2 - y1)
        for y in range(y1, y2 + 1):
            for x in range(x1, x2 + 1):
                c = (x, y)
                if not is_hall(c) or L.objs[c]:
                    continue
                walls = [d for d, (dx, dy) in n4.items() if L.kind.get((x + dx, y + dy)) in ("wall", "window")]
                doors = [d for d, (dx, dy) in n4.items() if L.kind.get((x + dx, y + dy)) == "door"]
                if wide >= 3 and not walls and not doors and all(is_hall((x + dx, y + dy)) for dx, dy in n4.values()):
                    mid = (y == (y1 + y2) // 2) if horizontal else (x == (x1 + x2) // 2)
                    if mid:
                        L.turf[c] = FLOORS[(mids or {}).get(name, "dark")]
                    continue
                if len(walls) != 1 or doors:
                    continue
                d = walls[0]
                dx, dy = n4[d]
                if name not in plain:
                    # past a dividing wall, the room on one side of it
                    look = [(x + dx * k + dy * s, y + dy * k + dx * s) for s in (0, 1, -1) for k in (1, 2)]
                    behind = next((front[L.area[c2]] for c2 in look if L.area.get(c2) in front), colour)
                    L.objs[c].append((f"edge_{behind}", d))
                if wide < 3 or L.in_easement(x, y):
                    continue
                along = (1, 0) if dy else (0, 1)
                clear = all(L.kind.get((x + dx + along[0] * k, y + dy + along[1] * k)) in ("wall", "window") and
                            is_hall((x + along[0] * k, y + along[1] * k)) for k in (-1, 0, 1))
                pos = x if dy else y
                if clear and pos % 4 == (0 if d in (1, 4) else 2):
                    key = cycle[n % len(cycle)]
                    n += 1
                    if key == "v":
                        L.vend_i += 1
                        key = VENDING[L.vend_i % len(VENDING)]
                    L.objs[c].append((key, 2 if d == 1 else (1 if d == 2 else (8 if d == 4 else 4))))


def dress_tunnels(L):
    """Maintenance tunnels: pipe runs on one wall, cable on the other, stored junk and dirt in between."""
    n4 = {1: (0, 1), 2: (0, -1), 4: (1, 0), 8: (-1, 0)}
    hall_areas = {f"{L.short} - {h[0]}" for h in L.halls}
    is_hall = lambda c: L.kind.get(c) == "floor" and L.area.get(c) in hall_areas
    junk = ["crate", "barrel", "rack", "scrate", "junk", "bin", "pallet", "bigcrate", "o2tank", "fbin"]
    pipes = ["dp_blue", "dp_red", "dp", "dp_green"]
    n = 0
    for hi, (name, x1, y1, x2, y2) in enumerate(L.halls):
        horizontal = (x2 - x1) > (y2 - y1)
        for y in range(y1, y2 + 1):
            for x in range(x1, x2 + 1):
                c = (x, y)
                if not is_hall(c) or L.objs[c]:
                    continue
                h = (x * 73 + y * 151 + L.z * 37) % 29
                walls = [d for d, (dx, dy) in n4.items() if L.kind.get((x + dx, y + dy)) == "wall"]
                door_near = any(L.kind.get((x + dx, y + dy)) == "door" for dx in (-1, 0, 1) for dy in (-1, 0, 1))
                if len(walls) == 1 and not door_near:
                    d = walls[0]
                    along = 4 if d in (1, 2) else 1
                    if d in (1, 8):
                        L.objs[c].append((pipes[hi % len(pipes)], along))
                    else:
                        L.cable_run.add(c)  # wiring.py lays the station's trunk line along this wall
                    dx, dy = n4[d]
                    across = (x - dx, y - dy)
                    pos = x if along == 4 else y
                    if d in (1, 4) and pos % 3 == 0 and is_hall(across) and not L.blocked(*across) and \
                            min(x2 - x1, y2 - y1) >= 2 and not L.in_easement(x, y):
                        L.objs[c].append((junk[n % len(junk)], None))
                        n += 1
                        continue
                if h == 0:
                    L.objs[c].append(("dirt", None))
                elif h == 7:
                    L.objs[c].append(("oil", None))
                elif h == 13 and walls:
                    L.objs[c].append(("cobweb", None))


def outrigger(L, x, up=True, length=8, wing="solarprop", span=3):
    """A truss mast off the hull at column x, carrying panels on both sides (solar arrays, radiators)."""
    ys = [y for y in range(1, H + 1) if L.kind.get((x, y)) is not None]
    y0, step = (max(ys), 1) if up else (min(ys), -1)
    for i in range(1, length + 1):
        y = y0 + step * i
        L.outside(x, y, "truss")
        if i >= 3 and wing:
            for dx in range(1, span + 1):
                L.outside(x - dx, y, wing)
                L.outside(x + dx, y, wing)
    return y0 + step * (length + 1)

