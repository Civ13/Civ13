"""Bounded self knowledge and checks against the current player observation."""

import math
import re


SKILLS = ("crafting", "farming", "medical", "strength", "dexterity", "swimming")
SCHOLARSHIP = ("mathematics", "engineering", "natural_science", "medicine", "agriculture", "military")
DIET_GROUPS = ("carbohydrate", "protein", "fat", "vitamins")
DIET_LEVELS = ("plenty", "adequate", "low", "depleted")
RESEARCH_LABELS = {"digging_stick": "Basic Toolmaking for a digging stick", "sharpen_flint": "Stone Arms for sharpening flint on a rock"}
TOOL_RECIPE_GATES = {"stone pickaxe head": "pickaxe_head", "bone pickaxe head": "pickaxe_head", "wood handle": "tool_handle"}
PROFILE_BUDGET = 520  # character cap for this added prompt line, independent of Ollama's configured context


def fields(me, name):
    value = me.get(name)
    return value if isinstance(value, dict) else {}


def flag(value):
    if type(value) in (bool, int) and value in (0, 1):
        return bool(value)
    return None


def gate(me, name):
    return flag(fields(me, "recipe_gates").get(name))


def knows(me, chapter):
    """Whether the game lets her use a chapter's recipes: she has learned it, or her land does not ask for it."""
    research = fields(me, "research")
    return not flag(research.get("book_mode")) or flag(research.get("exempt")) is not False or chapter in (research.get("known") or [])


def number(value):
    return type(value) in (int, float) and 0 <= value <= 10000 and math.isfinite(value)


def underground(observation):
    """True in a cellar or in the rock, where a look shows nothing of the land above."""
    storey = fields(observation, "here").get("storey")
    return type(storey) is int and storey < 0


def drowned(row):
    """True for a fire that a river in flood or the tide stands on: it is out, and won't light before the water has gone down."""
    return flag(row.get("flooded")) is True


def describe(me):
    """One prompt line. Whitelist numeric skills, public diet labels and bounded chapter ids."""
    parts = []
    for field, label, names in (("skills", "Skills (× average)", SKILLS), ("scholarship", "Scholarship", SCHOLARSHIP)):
        levels = fields(me, field)
        shown = [f"{name} {levels[name]:g}" for name in names if number(levels.get(name))]
        if shown:
            parts.append(label + " " + ", ".join(shown))
    diet = fields(me, "diet")
    groups = [f"{name} {diet[name]}" for name in DIET_GROUPS if diet.get(name) in DIET_LEVELS]
    if groups:
        parts.append("Diet " + ", ".join(groups))
    calories = me.get("calorie_reserve")
    if calories in ("starving", "nearly spent", "lean", "healthy", "well stocked"):
        parts.append("Calories " + calories)
    current, capacity = me.get("stamina"), me.get("stamina_capacity")
    if number(current) and number(capacity):
        parts.append(f"Stamina {current:g}/{capacity:g}")
    if number(me.get("diet_training_bonus")):
        parts.append(f"training from diet +{me['diet_training_bonus']:g}%")
    research = fields(me, "research")
    ids = research.get("known")
    if isinstance(ids, list):
        shown = [name for name in ids[:12] if isinstance(name, str) and re.fullmatch(r"[a-z0-9_]{1,32}", name)][:3]
        total = research.get("known_total")
        extra = f" +{total - len(shown)}" if type(total) is int and len(shown) < total <= 10000 else ""
        parts.append("Learned " + (", ".join(shown) + extra if shown else "none listed"))
    basic = flag(research.get("basic_tools_known"))
    if basic is not None:
        parts.insert(0, "Basic Toolmaking " + ("learned" if basic else "unlearned"))
    if flag(research.get("exempt")):
        parts.append("faction/era recipe rules")
    blocked = [label for name, label in RESEARCH_LABELS.items() if gate(me, name) is False]
    if blocked:
        parts.insert(0, "Blocked by research: " + ", ".join(blocked))
    wall = fields(me, "log_wall_skill")
    if number(wall.get("need")) and number(wall.get("have")) and flag(wall.get("ok")) is False:
        parts.insert(0, f"Log wall needs Crafting {wall['need']:g} (have {wall['have']:g})")
    if not parts:
        return ""
    line = "Self: " + " | ".join(parts)
    return line if len(line) <= PROFILE_BUDGET else line[:PROFILE_BUDGET - 1] + "…"


def plan_problem(plan, me):
    """Reject a confirmed unmet requirement. Missing data leaves the game authoritative."""
    for step in plan:
        if step.get("do") not in ("craft", "build"):
            continue
        recipe = re.sub(r"\s*\(\d+\)$", "", step.get("recipe", "").split("/")[-1].strip().lower())
        tool_gate = TOOL_RECIPE_GATES.get(recipe)
        if tool_gate and gate(me, tool_gate) is False:
            return f"{recipe} requires Basic Toolmaking here"
        if recipe == "digging stick" and gate(me, "digging_stick") is False:
            return "digging stick requires Basic Toolmaking here; work on research or choose another recipe"
        if recipe == "log wall" and flag(fields(me, "log_wall_skill").get("ok")) is False:
            row = fields(me, "log_wall_skill")
            return (f"log wall needs Crafting {row['need']:g}; you have {row['have']:g}. Make a simpler recipe first"
                    if number(row.get("need")) and number(row.get("have")) else "log wall needs a higher Crafting skill")
    return ""


def basic_toolmaking(sit):
    """A study action only when the current open bench shows a readable chapter."""
    status = fields(sit.me, "research")
    if not flag(status.get("book_mode")) or flag(status.get("exempt")) is not False:
        return None
    if flag(status.get("basic_tools_known")) is not False:
        return None
    light = fields(sit.observation, "here").get("light")
    # The reported reading light is rounded to .01. At the boundary let the game make the check.
    if not number(light) or light < 0.3:
        return None
    benches = {row["ref"] for row in sit.rows() if str(row.get("type", "")).startswith("/obj/structure/research_bench")
               and row.get("ref")}
    for row in sit.observation.get("screens") or []:
        if isinstance(row, dict) and row.get("ref") in benches and row.get("status") == "interactive" and "study" in (row.get("actions") or []):
            progress = fields(row, "basic_toolmaking")
            if flag(progress.get("lit")) and progress.get("chapter") == "study" and type(row.get("screen")) is int:
                return [{"do": "screen", "screen": row["screen"], "act": "study", "value": "basic_tools"}]
    return None
