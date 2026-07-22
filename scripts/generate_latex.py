#!/usr/bin/env python3
"""
Generate LaTeX recipe and chapter files from YAML source data.

Expected project layout, run from repo root:

  recipes-data/*.yaml
  chapters-data/chapters.yaml
  latex/generated/
  latex/generated/chapters/

Each recipe should include:

  id: gazpacho
  type: food
  chapter_id: soups
  # Optional: chapter_order: 10
  title:
    en: Gazpacho
    fr: Gaspacho

Each chapter is defined in chapters-data/chapters.yaml:

  chapters:
    - id: soups
      sort_order: 20
      title:
        en: Soups
        fr: Soupes
      intro:
        en: >
          Chapter introduction.
      quote:
        text:
          en: "Good soup rewards patience."
        attribution:
          en: "Kitchen note"
      highlight:
        title:
          en: Seasonal Thought
        text:
          en: >
            Cook with what is best now.
      image:
        path: images/chapters/soups.jpg
        caption:
          en: Seasonal soups.
        alt:
          en: Bowls of soup on a table.
"""

from __future__ import annotations

import argparse
import re
import sys
from collections import defaultdict
from pathlib import Path
from typing import Any

import yaml

ROOT = Path(__file__).resolve().parents[1]
RECIPES_DIR = ROOT / "recipes-data"
CHAPTERS_FILE = ROOT / "chapters-data" / "chapters.yaml"
LATEX_DIR = ROOT / "latex"
GENERATED_DIR = LATEX_DIR / "generated"
GENERATED_CHAPTERS_DIR = GENERATED_DIR / "chapters"

LANG = "en"


def localized(value: Any, lang: str | None = None, fallback: str = "en") -> str:
    """Return localized text from either a string or {en, fr} mapping.

    Important: the default language must be read at call time, not function
    definition time. This lets --lang fr actually affect all later rendering.
    """
    active_lang = LANG if lang is None else lang
    if value is None:
        return ""
    if isinstance(value, str):
        return value
    if isinstance(value, dict):
        selected = value.get(active_lang) or value.get(fallback)
        if selected is None:
            for v in value.values():
                if isinstance(v, str) and v.strip():
                    return v
            return ""
        return str(selected)
    return str(value)




def _coerce_sort_value(value: Any) -> tuple[int, float, str] | None:
    """Coerce optional sort fields into a stable comparable value.

    Missing/blank/None means "not explicitly ordered".
    Numeric orders sort numerically. Non-numeric values are supported as a
    fallback so a typo does not crash generation.
    """
    if value is None:
        return None
    if isinstance(value, str) and not value.strip():
        return None
    try:
        return (0, float(value), "")
    except (TypeError, ValueError):
        return (1, 0.0, str(value).casefold())


def recipe_sort_key(recipe: dict[str, Any]) -> tuple[Any, ...]:
    """Sort recipes within a chapter.

    Rule:
      - recipes with chapter_order come first, sorted by chapter_order;
      - recipes without chapter_order come after, sorted alphabetically.

    Therefore a chapter with no chapter_order fields is simply alphabetical.
    """
    title = localized(recipe.get("title")).casefold()
    rid = str(recipe.get("id", "")).casefold()
    order = _coerce_sort_value(recipe.get("chapter_order"))
    if order is None:
        return (1, 0, 0.0, "", title, rid)
    kind, number, text = order
    return (0, kind, number, text, title, rid)


def chapter_sort_key(chapter: dict[str, Any]) -> tuple[Any, ...]:
    """Sort chapters using sort_order, or order as a friendly alias.

    Missing/blank order values fall back to alphabetical title sorting.
    """
    title = localized(chapter.get("title")).casefold()
    cid = str(chapter.get("id", "")).casefold()
    order = _coerce_sort_value(chapter.get("sort_order", chapter.get("order")))
    if order is None:
        return (1, 0, 0.0, "", title, cid)
    kind, number, text = order
    return (0, kind, number, text, title, cid)

def tex_escape(text: Any) -> str:
    """Escape common LaTeX special characters while preserving paragraph breaks."""
    s = localized(text) if isinstance(text, dict) else ("" if text is None else str(text))
    replacements = {
        "\\": r"\textbackslash{}",
        "&": r"\&",
        "%": r"\%",
        "$": r"\$",
        "#": r"\#",
        "_": r"\_",
        "{": r"\{",
        "}": r"\}",
        "~": r"\textasciitilde{}",
        "^": r"\textasciicircum{}",
    }
    return "".join(replacements.get(ch, ch) for ch in s)


def latex_label_id(recipe_id: Any) -> str:
    """Return a safe hyperref target name for a recipe id."""
    return "recipe:" + re.sub(r"[^A-Za-z0-9:-]+", "-", str(recipe_id)).strip("-")


def tex_escape_with_links(text: Any) -> str:
    """
    Escape text for LaTeX while preserving recipe cross-reference markup.

    Supported inline markup in YAML text:
      [[recipe:simple-syrup|simple syrup]]
      [[simple-syrup|simple syrup]]

    This becomes:
      \recipelink{simple-syrup}{simple syrup}
    """
    raw = localized(text) if isinstance(text, dict) else ("" if text is None else str(text))
    pattern = re.compile(r"\[\[(?:recipe:)?([A-Za-z0-9_.:-]+)\|([^\]]+)\]\]")
    out: list[str] = []
    last = 0
    for m in pattern.finditer(raw):
        out.append(tex_escape(raw[last:m.start()]))
        rid = m.group(1)
        label = m.group(2)
        out.append(rf"\recipelink{{{tex_escape(rid)}}}{{{tex_escape(label)}}}")
        last = m.end()
    out.append(tex_escape(raw[last:]))
    return "".join(out)


def slugify(text: str) -> str:
    text = text.lower().strip()
    text = re.sub(r"[^a-z0-9]+", "-", text)
    text = re.sub(r"-+", "-", text).strip("-")
    return text or "recipe"


def load_yaml_file(path: Path) -> Any:
    with path.open("r", encoding="utf-8") as f:
        return yaml.safe_load(f)


def load_recipes() -> list[dict[str, Any]]:
    recipes: list[dict[str, Any]] = []
    if not RECIPES_DIR.exists():
        raise FileNotFoundError(f"Missing recipes directory: {RECIPES_DIR}")

    for path in sorted(RECIPES_DIR.glob("*.yaml")):
        data = load_yaml_file(path)
        if data is None:
            print(f"Skipping empty YAML file: {path}")
            continue
        if not isinstance(data, dict):
            raise ValueError(f"Recipe file {path} did not parse as a YAML mapping.")
        if not data.get("id"):
            # Keep slug fallback for older files, but id is canonical.
            data["id"] = data.get("slug") or slugify(localized(data.get("title", path.stem)))
        data["_source_path"] = str(path)
        recipes.append(data)
    return recipes


def default_chapters() -> dict[str, dict[str, Any]]:
    return {
        "recipes": {
            "id": "recipes",
            "sort_order": 10,
            "title": {"en": "Recipes", "fr": "Recettes"},
        },
        "drinks": {
            "id": "drinks",
            "sort_order": 90,
            "title": {"en": "Drinks", "fr": "Boissons"},
        },
    }


def load_chapters() -> dict[str, dict[str, Any]]:
    chapters = default_chapters()
    if not CHAPTERS_FILE.exists():
        print(f"No {CHAPTERS_FILE} found; using default Recipes/Drinks chapters.")
        return chapters

    data = load_yaml_file(CHAPTERS_FILE)
    if data is None:
        return chapters
    if isinstance(data, dict):
        chapter_list = data.get("chapters", [])
    elif isinstance(data, list):
        chapter_list = data
    else:
        raise ValueError(f"{CHAPTERS_FILE} must be a mapping with 'chapters:' or a list.")

    for ch in chapter_list:
        if not isinstance(ch, dict):
            raise ValueError(f"Bad chapter entry in {CHAPTERS_FILE}: {ch!r}")
        cid = ch.get("id")
        if not cid:
            raise ValueError(f"Chapter entry missing id in {CHAPTERS_FILE}: {ch!r}")
        chapters[str(cid)] = ch
    return chapters


def recipe_chapter_id(recipe: dict[str, Any]) -> str:
    if recipe.get("chapter_id"):
        return str(recipe["chapter_id"])
    # Backward compatibility with older prototype field `chapter: Soups`.
    if recipe.get("chapter"):
        return slugify(str(recipe["chapter"]))
    if str(recipe.get("type", "food")).lower() == "drink":
        return "drinks"
    return "recipes"


def format_quantity(q: Any) -> str:
    if q is None:
        return ""
    if isinstance(q, int):
        return str(q)
    if isinstance(q, float):
        if q.is_integer():
            return str(int(q))
        return (f"{q:.2f}").rstrip("0").rstrip(".")
    return str(q)


G_PER_OZ = 28.349523125
G_PER_LB = 453.59237
ML_PER_FL_OZ = 29.5735295625
ML_PER_CUP = 236.5882365


def _clean_number(value: float, max_decimals: int = 2) -> str:
    """Format a number without unnecessary trailing zeroes."""
    if abs(value - round(value)) < 1e-9:
        return str(int(round(value)))
    return f"{value:.{max_decimals}f}".rstrip("0").rstrip(".")


def _mixed_fraction(value: float, denominator: int = 4) -> str:
    """Return a practical mixed fraction such as 1 1/2 or 3/4."""
    from fractions import Fraction

    whole = int(value)
    frac = value - whole
    n = round(frac * denominator)

    if n == 0:
        return str(whole)
    if n == denominator:
        return str(whole + 1)

    f = Fraction(n, denominator)
    if whole == 0:
        return f"{f.numerator}/{f.denominator}"
    return f"{whole} {f.numerator}/{f.denominator}"


def format_amount_for_book(quantity: Any, unit: Any) -> str:
    """Format an ingredient amount for the printed book.

    YAML stays canonical and machine-readable. The printed book changes display
    by language:

      - English: metric weights/volumes render as US first with metric in parens.
        Example: 900 g -> 2 lb (900 g)
      - French: metric weights/volumes render as metric only.
        Example: 900 g -> 900 g

    This function only formats the amount. The ingredient name is appended later.
    """
    if quantity is None:
        return ""

    unit_s = "" if unit is None else str(unit).strip()
    unit_l = unit_s.lower()

    if unit_l in {"to_taste", "to taste"}:
        return ""

    try:
        q = float(quantity)
        numeric = True
    except (TypeError, ValueError):
        numeric = False

    if not numeric:
        return f"{quantity} {unit_s}".strip()

    # Metric weights.
    if unit_l in {"g", "gram", "grams", "gramme", "grammes", "kg", "kilogram", "kilograms", "kilogramme", "kilogrammes"}:
        grams = q * 1000 if unit_l in {"kg", "kilogram", "kilograms", "kilogramme", "kilogrammes"} else q

        if LANG == "fr":
            # French book: metric only. Keep grams unless clean kilograms.
            if grams >= 1000 and abs((grams / 1000) - round(grams / 1000)) < 1e-9:
                return f"{_clean_number(grams / 1000)} kg"
            return f"{_clean_number(grams)} g"

        # English book: US first, metric in parentheses.
        lb = grams / G_PER_LB
        oz = grams / G_PER_OZ

        if lb >= 0.75:
            nearest_int = round(lb)
            # Snap very-close values, e.g. 900 g -> 1.98 lb -> 2 lb.
            if abs(lb - nearest_int) <= 0.06:
                us = f"{nearest_int} lb"
            else:
                us = f"{_mixed_fraction(lb, denominator=4)} lb"
            return f"{us} ({_clean_number(grams)} g)"

        nearest_oz = round(oz)
        if abs(oz - nearest_oz) <= 0.08:
            us = f"{nearest_oz} oz"
        else:
            us = f"{_clean_number(oz, 1)} oz"
        return f"{us} ({_clean_number(grams)} g)"

    # Metric volumes.
    if unit_l in {"ml", "milliliter", "milliliters", "millilitre", "millilitres", "l", "liter", "liters", "litre", "litres"}:
        ml = q * 1000 if unit_l in {"l", "liter", "liters", "litre", "litres"} else q

        if LANG == "fr":
            if ml >= 1000 and abs((ml / 1000) - round(ml / 1000)) < 1e-9:
                return f"{_clean_number(ml / 1000)} l"
            return f"{_clean_number(ml)} ml"

        cups = ml / ML_PER_CUP
        fl_oz = ml / ML_PER_FL_OZ

        if cups >= 0.25:
            # Readable cookbook rounding for larger liquid amounts.
            return f"{_mixed_fraction(cups, denominator=4)} cup ({_clean_number(ml)} ml)"

        # Cocktail/small liquid amounts.
        return f"{_clean_number(fl_oz, 2)} oz ({_clean_number(ml)} ml)"

    # Countable items.
    if unit_l == "each":
        return format_quantity(quantity)

    # Existing US/customary/kitchen units stay as written.
    if unit_s:
        return f"{format_quantity(quantity)} {unit_s}"
    return format_quantity(quantity)


def ingredient_line(item: dict[str, Any]) -> str:
    r"""Return the rendered LaTeX text for one ingredient row.

    If the ingredient has `recipe_id`, the ingredient name is turned into an
    inline recipe hyperlink. This is intended for components such as simple
    syrup, strawberry shrub, stock, pastry dough, sauces, etc.

    YAML example:

      - quantity: 0.25
        unit: oz
        item:
          en: strawberry shrub
          fr: shrub de fraise
        recipe_id: strawberry-shrub

    This renders inside the existing \ingredient{...} command, so no new
    ingredient macro is required in cookbook.sty as long as \recipelink is
    already defined.
    """
    qty = format_quantity(item.get("quantity"))
    unit = item.get("unit", "") or ""
    raw_name = localized(item.get("item"))
    preparation = localized(item.get("preparation")).strip()

    recipe_id = item.get("recipe_id") or item.get("recipe_link")
    if recipe_id:
        name = rf"\recipelink{{{tex_escape(str(recipe_id))}}}{{{tex_escape(raw_name)}}}"
    else:
        name = tex_escape(raw_name)

    # Keep the canonical ingredient name separate in YAML so the app can match
    # pantry and shopping-list entries reliably, but render the preparation as
    # normal cookbook prose (for example, "1 shallot, chopped").
    if preparation:
        name = f"{name}, {tex_escape(preparation)}"

    amount = format_amount_for_book(item.get("quantity"), item.get("unit"))
    if amount:
        return f"{tex_escape(amount)} {name}"
    return name


def emit_ingredients(recipe: dict[str, Any]) -> list[str]:
    lines: list[str] = []
    ingredients = recipe.get("ingredients") or []
    if not ingredients:
        return lines

    lines.append(r"\begin{ingredientlist}")
    for ing in ingredients:
        if not isinstance(ing, dict):
            continue
        if "section" in ing:
            heading = tex_escape(localized(ing["section"]))
            lines.append(rf"  \ingredientsection{{{heading}}}")
        else:
            lines.append(rf"  \ingredient{{{ingredient_line(ing)}}}")
    lines.append(r"\end{ingredientlist}")
    return lines


def emit_steps(recipe: dict[str, Any]) -> list[str]:
    steps = recipe.get("steps") or []
    if not steps:
        return []
    lines = [r"\begin{recipesteps}"]
    for step in steps:
        lines.append(rf"  \item {tex_escape_with_links(step)}")
    lines.append(r"\end{recipesteps}")
    return lines


def emit_photos(recipe: dict[str, Any]) -> list[str]:
    lines: list[str] = []

    for p in recipe.get("photos") or []:
        if not isinstance(p, dict):
            continue
        layout = p.get("layout") or p.get("role") or "full"
        normalized_layout = str(layout).strip().lower().replace("-", "_")
        path = p.get("path")
        if not path:
            continue
        # This layout is emitted together with the ingredient list by emit_recipe().
        # Skipping it here prevents the photo from appearing twice.
        if normalized_layout in SIDE_BY_SIDE_INGREDIENT_LAYOUTS:
            continue
        caption = tex_escape(localized(p.get("caption")))
        alt = tex_escape(localized(p.get("alt")))
        lines.append(rf"\recipephoto[{tex_escape(layout)}]{{{tex_escape(path)}}}{{{caption}}}{{{alt}}}")

    for group in recipe.get("photo_groups") or []:
        if not isinstance(group, dict):
            continue
        layout = group.get("layout")
        if layout == "two_up":
            photos = group.get("photos") or []
            if len(photos) >= 2:
                p1, p2 = photos[0], photos[1]
                lines.append(
                    rf"\tworecipephotos"
                    rf"{{{tex_escape(p1.get('path', ''))}}}{{{tex_escape(localized(p1.get('caption')))}}}{{{tex_escape(localized(p1.get('alt')))}}}"
                    rf"{{{tex_escape(p2.get('path', ''))}}}{{{tex_escape(localized(p2.get('caption')))}}}{{{tex_escape(localized(p2.get('alt')))}}}"
                )
        elif layout in {"text_left", "text_right"}:
            photo = group.get("photo") or {}
            side = "left" if layout == "text_left" else "right"
            lines.append(
                rf"\textandrecipephoto[{side}]"
                rf"{{{tex_escape(localized(group.get('text')))}}}"
                rf"{{{tex_escape(photo.get('path', ''))}}}"
                rf"{{{tex_escape(localized(photo.get('caption')))}}}"
                rf"{{{tex_escape(localized(photo.get('alt')))}}}"
            )
    return lines


def _time_number(value: Any) -> float | None:
    """Return a numeric time value, or None if it cannot be interpreted."""
    if isinstance(value, bool) or value is None:
        return None
    if isinstance(value, (int, float)):
        return float(value)
    try:
        return float(str(value).strip())
    except (TypeError, ValueError):
        return None


def _compact_time_number(value: float) -> str:
    """Format time numbers without distracting trailing zeroes."""
    if abs(value - round(value)) < 1e-9:
        return str(int(round(value)))
    return f"{value:.2f}".rstrip("0").rstrip(".")


def _normalize_time_unit(unit: Any, lang: str | None = None) -> str:
    """Return a short display unit for metadata lines."""
    active_lang = LANG if lang is None else lang
    u = str(unit or "").strip().lower()
    if u in {"minute", "minutes", "min", "mins"}:
        return "min"
    if u in {"hour", "hours", "hr", "hrs"}:
        return "h" if active_lang == "fr" else "hr"
    return str(unit or "").strip()


def _format_single_time(quantity: Any, unit: Any) -> str:
    """Format a single time amount for compact recipe metadata."""
    q = _time_number(quantity)
    if q is None:
        return ""
    unit_s = str(unit or "").strip().lower()

    # Turn 195 minutes into 3 hr 15 min so long totals remain readable.
    if unit_s in {"minute", "minutes", "min", "mins"} and q >= 60 and abs(q - round(q)) < 1e-9:
        total = int(round(q))
        hours, minutes = divmod(total, 60)
        hour_unit = "h" if LANG == "fr" else "hr"
        if minutes == 0:
            return f"{hours} {hour_unit}"
        return f"{hours} {hour_unit} {minutes} min"

    return f"{_compact_time_number(q)} {_normalize_time_unit(unit_s)}".strip()


def format_time_amount(value: Any) -> str:
    """Format a time object for the PDF.

    Supported schema:

      total:
        quantity: 45
        unit: minutes

      cook:
        min_quantity: 45
        max_quantity: 60
        unit: minutes

    This also tolerates older string forms such as "45 minutes" so the generator
    is forgiving while the YAML is being cleaned up.
    """
    if isinstance(value, str):
        parsed = parse_time_amount(value)
        if parsed:
            return format_time_amount(parsed)
        return value

    if not isinstance(value, dict):
        return ""

    unit = value.get("unit")
    q = value.get("quantity")
    min_q = value.get("min_quantity")
    max_q = value.get("max_quantity")

    if min_q is not None and max_q is not None:
        start = _format_single_time(min_q, unit)
        end = _format_single_time(max_q, unit)
        if start and end:
            # Avoid repeating unit when both endpoints use the same simple unit:
            # 45 min–60 min becomes 45–60 min.
            simple_unit = _normalize_time_unit(unit)
            start_num = _time_number(min_q)
            end_num = _time_number(max_q)
            if start_num is not None and end_num is not None and simple_unit:
                return f"{_compact_time_number(start_num)}–{_compact_time_number(end_num)} {simple_unit}"
            return f"{start}–{end}"

    if q is not None:
        return _format_single_time(q, unit)

    return ""


def parse_time_amount(value: str) -> dict[str, Any] | None:
    """Parse common old YAML time strings into the structured schema."""
    raw = str(value).strip()
    if not raw:
        return None
    x = raw.lower().replace("–", "-").replace("—", "-")
    unit_re = r"(minutes?|mins?|min|hours?|hrs?|hr)"

    m = re.fullmatch(r"\s*([0-9]+(?:\.[0-9]+)?)\s*(?:-|to|à)\s*([0-9]+(?:\.[0-9]+)?)\s*" + unit_re + r"\s*", x)
    if m:
        unit = m.group(3)
        unit = "hours" if unit.startswith(("hour", "hr")) else "minutes"
        return {"min_quantity": float(m.group(1)), "max_quantity": float(m.group(2)), "unit": unit}

    m = re.fullmatch(r"\s*([0-9]+(?:\.[0-9]+)?)\s*" + unit_re + r"\s*", x)
    if m:
        unit = m.group(2)
        unit = "hours" if unit.startswith(("hour", "hr")) else "minutes"
        return {"quantity": float(m.group(1)), "unit": unit}

    m = re.fullmatch(r"\s*([0-9]+(?:\.[0-9]+)?)\s*(hours?|hrs?|hr)\s+([0-9]+(?:\.[0-9]+)?)\s*(minutes?|mins?|min)\s*", x)
    if m:
        total_minutes = float(m.group(1)) * 60 + float(m.group(3))
        return {"quantity": total_minutes, "unit": "minutes"}

    return None


def metadata_time_parts(recipe: dict[str, Any]) -> list[str]:
    """Return compact time metadata pieces for the recipe header line."""
    time = recipe.get("time") or {}
    if not isinstance(time, dict) or not time:
        return []

    if LANG == "fr":
        labels = [("Total", "total"), ("Prépa", "prep"), ("Cuisson", "cook"), ("Repos", "inactive")]
    else:
        labels = [("Total", "total"), ("Prep", "prep"), ("Cook", "cook"), ("Inactive", "inactive")]

    parts: list[str] = []
    for label, key in labels:
        rendered = format_time_amount(time.get(key))
        if rendered:
            parts.append(f"{label} {rendered}")
    return parts


def dietary_warning_parts(recipe: dict[str, Any]) -> list[str]:
    """Return only dietary items that are warnings or useful caveats.

    The PDF should not list every '-free' attribute. That creates visual noise and
    dulls the reader's attention. Instead, preserve all dietary data in the YAML
    and app JSON, but in the PDF top metadata line show only non-free statuses:
      contains  -> Contains gluten
      adaptable -> Gluten adaptable
      unknown   -> Check gluten
    """
    dietary = recipe.get("dietary") or {}
    if not isinstance(dietary, dict):
        return []

    label_en = {
        "dairy": "dairy",
        "gluten": "gluten",
        "peanuts": "peanuts",
        "tree_nuts": "tree nuts",
        "soy": "soy",
        "citrus": "citrus",
    }
    label_fr = {
        "dairy": "produits laitiers",
        "gluten": "gluten",
        "peanuts": "arachides",
        "tree_nuts": "fruits à coque",
        "soy": "soja",
        "citrus": "agrumes",
    }
    labels = label_fr if LANG == "fr" else label_en

    # Put the most common allergy/sensitivity warnings first. Any custom keys
    # still appear after these in alphabetical order.
    preferred = ["gluten", "dairy", "peanuts", "tree_nuts", "soy", "citrus"]
    keys = [k for k in preferred if k in dietary] + sorted(k for k in dietary.keys() if k not in preferred)

    parts: list[str] = []
    for key in keys:
        info = dietary.get(key) or {}
        if not isinstance(info, dict):
            continue
        status = str(info.get("status", "")).strip().lower()
        label = labels.get(key, key.replace("_", " "))
        if status == "contains":
            parts.append(("Contient " if LANG == "fr" else "Contains ") + label)
        elif status == "adaptable":
            parts.append((label.capitalize() + " adaptable") if LANG == "en" else (label.capitalize() + " adaptable"))
        elif status == "unknown":
            parts.append(("Vérifier " if LANG == "fr" else "Check ") + label)
        # Explicitly suppress status == free in the PDF header.
    return parts


def month_range_label(best_months: Any) -> str:
    """Return a compact label for best_months, such as Apr-Jun.

    Accepts a YAML list like [4, 5, 6]. Non-consecutive lists are compressed
    into comma-separated ranges, for example [5, 7, 8] -> May, Jul-Aug.
    """
    if not isinstance(best_months, list):
        return ""

    month_names_en = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    month_names_fr = ["janv.", "févr.", "mars", "avr.", "mai", "juin", "juil.", "août", "sept.", "oct.", "nov.", "déc."]
    month_names = month_names_fr if LANG == "fr" else month_names_en

    months: list[int] = []
    for m in best_months:
        try:
            n = int(m)
        except (TypeError, ValueError):
            continue
        if 1 <= n <= 12 and n not in months:
            months.append(n)

    if not months:
        return ""

    months.sort()
    ranges: list[tuple[int, int]] = []
    start = prev = months[0]
    for n in months[1:]:
        if n == prev + 1:
            prev = n
        else:
            ranges.append((start, prev))
            start = prev = n
    ranges.append((start, prev))

    parts: list[str] = []
    for start, end in ranges:
        if start == end:
            parts.append(month_names[start - 1])
        else:
            parts.append(f"{month_names[start - 1]}-{month_names[end - 1]}")
    return ", ".join(parts)


def seasonality_parts(recipe: dict[str, Any]) -> list[str]:
    """Return concise seasonality pieces for the compact metadata line.

    Example:
      availability: year_round
      best_months: [4, 5, 6]

    displays:
      Year-round · Best Apr-Jun
    """
    seasonality = recipe.get("seasonality") or {}
    if not isinstance(seasonality, dict):
        return []

    availability = str(seasonality.get("availability", "")).strip().lower().replace("-", "_")

    labels_en = {
        "seasonal": "Seasonal",
        "year_round": "Year-round",
        "holiday": "Holiday",
        "pantry": "Pantry",
    }
    labels_fr = {
        "seasonal": "Saisonnier",
        "year_round": "Toute l’année",
        "holiday": "Fête",
        "pantry": "Placard",
    }
    best_prefix = "Meilleur" if LANG == "fr" else "Best"
    labels = labels_fr if LANG == "fr" else labels_en

    parts: list[str] = []

    if availability in labels:
        parts.append(labels[availability])

    months = month_range_label(seasonality.get("best_months"))
    if months:
        parts.append(f"{best_prefix} {months}")

    if parts:
        return parts

    # Backward-compatible behavior for older recipes that only had best_seasons.
    for s in seasonality.get("best_seasons") or []:
        return [str(s).capitalize()]

    return []


def emit_compact_metadata(recipe: dict[str, Any]) -> list[str]:
    """Emit one compact practical metadata line.

    This replaces the older pattern of separate lines for yield, time, seasonality,
    and dietary badges. The compact line saves vertical space and makes warnings
    stand out because '-free' dietary badges are suppressed.
    """
    parts: list[str] = []

    yld = localized(recipe.get("yield"))
    base_servings = recipe.get("base_servings")
    if yld:
        parts.append(yld)
    elif base_servings is not None:
        label = "Pour" if LANG == "fr" else "Serves"
        parts.append(f"{label} {format_quantity(base_servings)}")

    parts.extend(metadata_time_parts(recipe))
    parts.extend(seasonality_parts(recipe))
    parts.extend(dietary_warning_parts(recipe))

    if not parts:
        return []
    return [rf"\recipemetadata{{{' · '.join(tex_escape(p) for p in parts)}}}"]


# Backward-compatible names for any local scripts/imports that may call these.
def emit_time(recipe: dict[str, Any]) -> list[str]:
    parts = metadata_time_parts(recipe)
    if not parts:
        return []
    return [rf"\recipemetadata{{{' · '.join(tex_escape(p) for p in parts)}}}"]


def dietary_badges(recipe: dict[str, Any]) -> list[str]:
    return dietary_warning_parts(recipe)


def seasonality_badges(recipe: dict[str, Any]) -> list[str]:
    return seasonality_parts(recipe)


def emit_badges(recipe: dict[str, Any]) -> list[str]:
    # Retained for compatibility, but no longer used by emit_recipe().
    parts = seasonality_parts(recipe) + dietary_warning_parts(recipe)
    if not parts:
        return []
    return [rf"\recipebadges{{{' · '.join(tex_escape(b) for b in parts)}}}"]


def emit_wine_pairings(recipe: dict[str, Any]) -> list[str]:
    pairings = recipe.get("wine_pairings") or []
    if not pairings:
        return []
    lines = [r"\begin{winepairings}"]
    for p in pairings:
        if not isinstance(p, dict):
            continue
        wine = tex_escape(localized(p.get("wine")))
        style_region = ""
        bits = []
        if p.get("style"):
            bits.append(str(p["style"]).capitalize())
        if p.get("region"):
            bits.append(str(p["region"]))
        if bits:
            style_region = tex_escape(" · ".join(bits))
        notes = tex_escape_with_links(p.get("notes"))
        lines.append(rf"  \winepairing{{{wine}}}{{{style_region}}}{{{notes}}}")
    lines.append(r"\end{winepairings}")
    return lines


def link_label(link: dict[str, Any]) -> str:
    return localized(link.get("label") or link.get("title") or link.get("id") or link.get("recipe_id"))


def ingredient_recipe_ids(recipe: dict[str, Any]) -> set[str]:
    """Return recipe ids that are already linked directly from ingredient rows."""
    ids: set[str] = set()
    for ing in recipe.get("ingredients") or []:
        if not isinstance(ing, dict):
            continue
        rid = ing.get("recipe_id") or ing.get("recipe_link")
        if rid:
            ids.add(str(rid))
    return ids


def emit_recipe_links(recipe: dict[str, Any]) -> list[str]:
    """Emit recipe_links as a compact one-line See also list.

    Component recipes that are already linked directly from ingredient rows are
    intentionally skipped here. That keeps drinks/components from gaining a
    separate related-recipes block just to point at an ingredient that is already
    clickable in the ingredient list.

    The app generator still preserves the full recipe_links metadata, including
    notes. The PDF keeps only a compact linked list.
    """
    raw_links = []
    for key in ("recipe_links", "related_recipes", "component_recipes"):
        value = recipe.get(key) or []
        if isinstance(value, list):
            raw_links.extend(value)

    linked_ingredient_ids = ingredient_recipe_ids(recipe)
    seen: set[str] = set()
    links: list[str] = []
    for entry in raw_links:
        if isinstance(entry, str):
            rid = entry
            label = entry.replace("-", " ").title()
        elif isinstance(entry, dict):
            rid = entry.get("id") or entry.get("recipe_id") or entry.get("target")
            if not rid:
                continue
            label = link_label(entry) or str(rid).replace("-", " ").title()
        else:
            continue

        rid_s = str(rid)
        if rid_s in linked_ingredient_ids or rid_s in seen:
            continue
        seen.add(rid_s)
        links.append(rf"\recipelink{{{tex_escape(rid_s)}}}{{{tex_escape(label)}}}")

    if not links:
        return []
    return [rf"\recipeseealso{{{' · '.join(links)}}}"]




SIDE_BY_SIDE_INGREDIENT_LAYOUTS = {
    "side_by_side_with_ingredients",
    "ingredients_side_by_side",
    "ingredients_left_photo_right",
}


def ingredients_side_photo(recipe: dict[str, Any]) -> dict[str, Any] | None:
    """Return the first photo requested next to the ingredient list."""
    for p in recipe.get("photos") or []:
        if not isinstance(p, dict):
            continue
        layout = str(p.get("layout") or "").strip().lower().replace("-", "_")
        if layout in SIDE_BY_SIDE_INGREDIENT_LAYOUTS and p.get("path"):
            return p
    return None


def emit_ingredients_with_photo(recipe: dict[str, Any], photo: dict[str, Any]) -> list[str]:
    """Emit ingredients on the left and a smaller photo on the right."""
    ingredient_lines = emit_ingredients(recipe)
    if not ingredient_lines:
        return []

    path = tex_escape(photo.get("path", ""))
    caption = tex_escape(localized(photo.get("caption")))
    alt = tex_escape(localized(photo.get("alt")))

    lines: list[str] = [rf"\begin{{ingredientswithphoto}}{{{path}}}{{{caption}}}{{{alt}}}"]
    lines.extend(ingredient_lines)
    lines.append(r"\end{ingredientswithphoto}")
    return lines


def emit_recipe(recipe: dict[str, Any]) -> str:
    title = tex_escape(localized(recipe.get("title")))
    recipe_id = str(recipe["id"])

    lines: list[str] = []
    lines.append(rf"\recipe[{tex_escape(recipe_id)}]{{{title}}}")
    lines.append(rf"\index{{{title}}}")

    # One compact practical metadata line: yield/servings, time, seasonality,
    # and dietary warnings/caveats. Dietary "free" statuses are intentionally
    # omitted from the PDF to keep true warnings more visible.
    lines.extend(emit_compact_metadata(recipe))

    # The intro should orient the reader after the quick practical metadata
    # (yield, time, badges), but before storage and ingredients.
    intro = localized(recipe.get("intro"))
    if intro:
        lines.append(rf"\recipeintro{{{tex_escape_with_links(intro)}}}")

    # Keep the personal story near the top, but after the concise intro.
    story = localized(recipe.get("story"))
    if story:
        lines.append(rf"\recipestory{{{tex_escape_with_links(story)}}}")

    side_photo = ingredients_side_photo(recipe)

    # Place ordinary hero photos after title/story but before ingredients. Photos
    # marked layout: side_by_side_with_ingredients are intentionally skipped here
    # and emitted with the ingredient list below.
    lines.extend(emit_photos(recipe))

    # Storage is practical recipe metadata, not an afterthought note. Emit it once
    # near the top of the recipe, before the ingredient list. This expects
    # cookbook.sty to define \recipestorage{...}.
    storage = localized(recipe.get("storage"))
    if storage:
        lines.append(rf"\recipestorage{{{tex_escape_with_links(storage)}}}")

    if side_photo:
        lines.extend(emit_ingredients_with_photo(recipe, side_photo))
    else:
        lines.extend(emit_ingredients(recipe))

    lines.extend(emit_steps(recipe))

    chef_note = localized(recipe.get("chef_note"))
    if chef_note:
        lines.append(rf"\chefsnote{{{tex_escape_with_links(chef_note)}}}")

    notes = localized(recipe.get("notes"))
    if notes:
        lines.append(rf"\recipenote{{{tex_escape_with_links(notes)}}}")

    lines.extend(emit_wine_pairings(recipe))
    lines.extend(emit_recipe_links(recipe))
    lines.append("")
    return "\n\n".join(lines)


def emit_chapter(chapter: dict[str, Any], recipes: list[dict[str, Any]]) -> str:
    title = tex_escape(localized(chapter.get("title"), fallback="en") or chapter.get("id", "Recipes"))
    lines: list[str] = [rf"\chapter{{{title}}}"]

    intro = localized(chapter.get("intro"))
    if intro:
        lines.append(rf"\chapterintro{{{tex_escape_with_links(intro)}}}")

    quote = chapter.get("quote") or {}
    if isinstance(quote, dict):
        qtext = localized(quote.get("text"))
        qattr = localized(quote.get("attribution"))
        if qtext:
            lines.append(rf"\chapterquote{{{tex_escape_with_links(qtext)}}}{{{tex_escape(qattr)}}}")

    highlight = chapter.get("highlight") or {}
    if isinstance(highlight, dict):
        htitle = localized(highlight.get("title"))
        htext = localized(highlight.get("text"))
        if htitle or htext:
            lines.append(rf"\chapterhighlight{{{tex_escape(htitle)}}}{{{tex_escape_with_links(htext)}}}")

    image = chapter.get("image") or {}
    if isinstance(image, dict) and image.get("path"):
        lines.append(
            rf"\chapterphoto{{{tex_escape(image.get('path'))}}}"
            rf"{{{tex_escape(localized(image.get('caption')))}}}"
            rf"{{{tex_escape(localized(image.get('alt')))}}}"
        )

    for recipe in recipes:
        lines.append(rf"\input{{generated/{tex_escape(str(recipe['id']))}}}")

    lines.append("")
    return "\n\n".join(lines)


def write_file(path: Path, content: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(content, encoding="utf-8")
    print(f"Wrote {path.relative_to(ROOT)}")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--lang", default="en", choices=["en", "fr"], help="Language to generate for LaTeX output")
    args = parser.parse_args()
    global LANG
    LANG = args.lang

    recipes = load_recipes()
    chapters = load_chapters()

    GENERATED_DIR.mkdir(parents=True, exist_ok=True)
    GENERATED_CHAPTERS_DIR.mkdir(parents=True, exist_ok=True)

    # Emit each individual recipe file.
    for recipe in recipes:
        recipe_path = GENERATED_DIR / f"{recipe['id']}.tex"
        write_file(recipe_path, emit_recipe(recipe))

    grouped: dict[str, list[dict[str, Any]]] = defaultdict(list)
    for recipe in recipes:
        cid = recipe_chapter_id(recipe)
        if cid not in chapters:
            print(f"Warning: recipe {recipe['id']} references unknown chapter_id '{cid}'. Creating fallback chapter.")
            chapters[cid] = {"id": cid, "sort_order": 999, "title": {"en": cid.replace('-', ' ').title()}}
        grouped[cid].append(recipe)

    for cid in grouped:
        grouped[cid].sort(key=recipe_sort_key)

    ordered_chapters = sorted(
        [chapters[cid] for cid in grouped.keys()],
        key=chapter_sort_key,
    )

    all_lines: list[str] = ["% Auto-generated by scripts/generate_latex.py", ""]
    for chapter in ordered_chapters:
        cid = chapter["id"]
        chapter_file = GENERATED_CHAPTERS_DIR / f"{cid}.tex"
        write_file(chapter_file, emit_chapter(chapter, grouped[cid]))
        all_lines.append(rf"\input{{generated/chapters/{tex_escape(cid)}}}")

    write_file(GENERATED_DIR / "all_recipes.tex", "\n".join(all_lines) + "\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
