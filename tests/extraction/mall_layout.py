"""Interchange Mall floor plan: every room, road and marker as plain data.

Coordinates are one-based BYOND tiles, (1, 1) bottom left. A room box includes
its walls, and neighbours share a wall. mall_ground.py, mall_retail.py and
mall_gallery.py furnish the rooms and build_mall.py writes the map. This is an
original layout: it borrows the idea of a mall at a motorway junction, not any
other game's plan or names.
"""

W, H = 192, 160
BUILDING = (24, 26, 166, 124)  # outer walls, the same on every raid level

# Stair cores: (x, y) leads parking <-> retail, (x + 2, y) retail <-> gallery.
STAIRS = {
    'south': (89, 33), 'centre': (94, 71), 'west': (36, 71),
    'east': (153, 71), 'north-west': (44, 116), 'north-east': (146, 116),
}

ROAD_ENTRIES = ((80, 14), (182, 84))
FOOT_ENTRIES = ((14, 60), (20, 134), (128, 134), (171, 40))
HIGHWAY_EXITS = ((9, 8, 'West highway'), (182, 150, 'North highway'))
FOOT_EXITS = ((78, 151, 'Rail embankment'), (171, 112, 'Service footgate'))
DRAIN_EXIT = (6, 98)
# Ways out that want money, a gift or a partner (exits.dm).
CONDITIONAL_EXITS = {'hired_driver{price = 120; currency = "USD"}': (112, 8), 'gate_guard': (110, 151), 'truce': (172, 132)}
# Where a contractor leader and their guards may be found (bosses.dm).
BOSSES = ((1, 144, 113, 'Dispatcher Hale'), (4, 150, 51, 'Foreman Rusk'), (5, 160, 102, 'Captain Voss'))
# Roads on foot to the other raid maps (travel.dm).
MAP_ROADS = {'MODERN_CITY_EXTRACTION': (4, 155), 'INDUSTRIAL_DISTRICT': (182, 8)}
DROP_BOX = (98, 22)

# Outside, on the parking level.
ROADS = {
    'South highway': (2, 5, 175, 17),
    'East highway': (176, 5, 188, 158),
    'Service road': (10, 18, 17, 134),
    'West ramp': (46, 18, 53, 41),
    'East ramp': (124, 18, 131, 41),
    'East way out': (158, 60, 175, 65),
}
OUTSIDE = {
    'Delivery yard': (10, 125, 118, 139),
    'Railway': (2, 142, 175, 157),
    'Main entrance plaza': (80, 18, 107, 25),
    'Aid checkpoint': (119, 125, 175, 139),
    'Storm drain': (2, 90, 9, 104),
}

# name: (box, kind). `kind` names the function that furnishes the room.
PARKING = {
    'Ticket office and parking security': ((24, 26, 45, 40), 'ticket'),
    'Hand car wash': ((54, 26, 70, 40), 'carwash'),
    'Lower entrance hall': ((70, 26, 108, 40), 'entrance'),
    'Tyre and battery bay': ((108, 26, 123, 40), 'tyres'),
    'Generator and pump room': ((132, 26, 149, 40), 'plant'),
    'Utility store': ((149, 26, 166, 40), 'utility'),
    'West stairs': ((32, 66, 41, 77), 'core'),
    'Lift lobby': ((84, 66, 106, 77), 'lobby'),
    'East stairs': ((149, 66, 158, 77), 'core'),
    'Loading dock and receiving': ((24, 108, 62, 124), 'dock'),
    'Maintenance workshop': ((62, 108, 88, 124), 'maintenance'),
    'Staff canteen and lockers': ((88, 108, 112, 124), 'canteen'),
    'Dispatch warehouse': ((112, 108, 166, 124), 'dispatch'),
}
RETAIL = {
    'Hearth & Home furnishings': ((24, 26, 70, 65), 'furniture'),
    'Thread & Needle clothing': ((70, 42, 85, 65), 'clothes'),
    'Penny Lane sweets and news': ((70, 26, 85, 42), 'sweets'),
    'Wayfarer luggage': ((105, 26, 120, 42), 'luggage'),
    'Radio repair': ((105, 42, 120, 53), 'radio'),
    'Page & Quill books': ((105, 53, 120, 65), 'books'),
    'Foundry hardware and garden': ((120, 26, 166, 65), 'hardware'),
    'Harvest hypermarket': ((24, 80, 86, 108), 'grocery'),
    'Harvest receiving and cold store': ((24, 108, 86, 124), 'groceryback'),
    'Transit security': ((86, 80, 103, 95), 'security'),
    'Security archive and holding cells': ((86, 95, 103, 108), 'cells'),
    'Field clinic': ((103, 80, 118, 95), 'clinic'),
    'Clinic ward': ((103, 95, 118, 108), 'ward'),
    'Mall workshop corridor': ((86, 108, 118, 124), 'backhall'),
    'Fairweather department store': ((118, 80, 166, 108), 'department'),
    'Fairweather stockroom': ((118, 108, 166, 124), 'departmentback'),
}
GALLERY = {
    'Majestic cinema': ((24, 26, 56, 47), 'cinema'),
    'Cinema foyer': ((56, 26, 70, 47), 'foyer'),
    'Mall administration': ((70, 26, 85, 47), 'admin'),
    'Ironside outdoor and surplus': ((24, 50, 41, 65), 'surplus'),
    'Circuit electronics': ((41, 50, 56, 65), 'electronics'),
    'Clearview opticians': ((56, 50, 70, 65), 'optics'),
    'High Note music': ((70, 50, 85, 65), 'music'),
    'Goldleaf jewellers': ((105, 50, 120, 65), 'jeweller'),
    'Tin Soldier toys': ((120, 50, 135, 65), 'toys'),
    'Sprint sports': ((135, 50, 150, 65), 'sports'),
    'Savings bank': ((150, 50, 166, 65), 'bank'),
    'Food hall': ((120, 26, 166, 47), 'foodhall'),
    'Food hall kitchens': ((105, 26, 120, 47), 'kitchens'),
    'Greenleaf pharmacy': ((24, 80, 41, 96), 'pharmacy'),
    'Sharp barbers': ((41, 80, 56, 96), 'barber'),
    'Stride shoes': ((56, 80, 70, 96), 'shoes'),
    'Snapshot photo studio': ((70, 80, 85, 96), 'photo'),
    'Copper Kettle cafe': ((85, 80, 105, 96), 'cafe'),
    'Tailor and dry cleaner': ((105, 80, 120, 96), 'tailor'),
    'Finch pet shop': ((120, 80, 135, 96), 'pets'),
    'Green Baize games': ((135, 80, 150, 96), 'games'),
    'Travel agency': ((150, 80, 166, 96), 'travel'),
    'Washrooms': ((24, 99, 37, 124), 'washrooms'),
    'Staff room': ((37, 99, 62, 124), 'staffroom'),
    'Dental and first aid': ((62, 99, 85, 124), 'dental'),
    'Lucky Strike bowling': ((85, 99, 128, 124), 'bowling'),
    'Server and radio room': ((128, 99, 141, 124), 'servers'),
    'Night shift quarters': ((141, 99, 154, 124), 'quarters'),
    'Security operations': ((154, 99, 166, 124), 'secops'),
}
ROOMS = {1: PARKING, 4: RETAIL, 5: GALLERY}

# Public floor between the shops. On level 5 the voids look down on level 4.
CONCOURSE = {4: ((25, 66, 165, 79), (86, 27, 104, 65)),
             5: ((25, 66, 165, 79), (86, 27, 104, 65), (25, 48, 165, 49), (25, 97, 165, 98))}
VOIDS = ((42, 70, 86, 75), (104, 70, 147, 75), (92, 42, 98, 61))

LANES = ((26, 42, 164, 47), (26, 60, 164, 65), (26, 78, 164, 83), (26, 96, 164, 101),
         (26, 42, 31, 101), (78, 42, 83, 101), (107, 42, 112, 101), (159, 42, 164, 101))

KEYED = {61: (4, 90, 91, 'mall_security'), 62: (4, 160, 32, 'mall_hardware')}
TITLES = {1: 'Ground level: car park, highways, railway', 4: 'Retail floor', 5: 'Upper gallery'}
