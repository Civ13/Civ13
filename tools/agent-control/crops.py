"""Wild crops that keep scurvy off (code/modules/ecology/flora_regrowth.dm).

Every land grows ripe crops of its own, a few to a thousand tiles, in the seasons and the country each of them likes. A knife, a hatchet
or a scythe cuts one at once, and what it bears falls where it stood. A crop somebody sowed has no "wild" in its name and is theirs.
No other script is needed here, so that all of them may ask it.
"""
PLANT = "/obj/structure/farming/plant/"
# What is worth a walk, by its kind: (what its food is called, the bites that takes, the vitamins in it: a body holds 100).
GREENS = {
    "apricot": ("apricot", 8, 150), "orange": ("orange", 11, 105), "lemon": ("lemon", 11, 85), "lime": ("lime", 11, 85),
    "dandelion": ("dandelion greens", 1, 60), "apple": ("apple", 8, 57), "watermelon": ("watermelon", 8, 52), "turnip": ("turnip", 1, 42),
    "sapodilla": ("sapodilla", 3, 31), "cabbage": ("head of cabbage", 1, 30), "tomato": ("tomato", 1, 30), "zucchini": ("zucchini gourd", 3, 29),
    "sapote": ("sapote fruit", 2, 25), "carrot": ("carrot", 1, 24), "cherry": ("cherry", 6, 21), "grapes": ("bunch of grapes", 1, 21),
    "pumpkin": ("pumpkin", 1, 21), "celery": ("celery", 5, 21), "parsley": ("parsley", 8, 21), "parsnip": ("parsnip root", 2, 21),
    "papaya": ("papaya", 1, 21), "mushroom": ("bunch of mushrooms", 1, 15), "banana": ("banana", 6, 12)}
BITES = {name: bites for name, bites, _ in GREENS.values()}


def kind(row):
    """Which of these a thing in view is, standing wild and ripe, or ""."""
    which = str(row.get("type", "")).removeprefix(PLANT)
    return which if which in GREENS and str(row.get("name", "")).lower().startswith("wild ") else ""


def vitamins(row):
    """What one piece of a wild crop gives a body, which can't keep more than 100."""
    return min(GREENS[kind(row)][2], 100) if kind(row) else 0
