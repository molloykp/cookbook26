#!/usr/bin/env python3
"""
Generate JSON data for the iPhone app from shared YAML source files.

Reads:
  recipes-data/*.yaml
  chapters-data/chapters.yaml

Writes, by default:
  app/CookbookApp/CookbookApp/Resources/recipes.json
  app/CookbookApp/CookbookApp/Resources/chapters.json

Run from project root:
  python3 scripts/generate_app_data.py --pretty
"""

from __future__ import annotations

import argparse
import json
import re
from pathlib import Path
from typing import Any

import yaml

ROOT = Path(__file__).resolve().parents[1]
RECIPES_DIR = ROOT / "recipes-data"
CHAPTERS_FILE = ROOT / "chapters-data" / "chapters.yaml"
DEFAULT_RESOURCES_DIR = ROOT / "app" / "CookbookApp" / "CookbookApp" / "Resources"


def localized(value: Any, lang: str = "en") -> str:
    if value is None:
        return ""
    if isinstance(value, str):
        return value
    if isinstance(value, dict):
        return str(value.get(lang) or value.get("en") or value.get("fr") or "")
    return str(value)


def slugify(text: str) -> str:
    text = text.lower().strip()
    text = re.sub(r"[^a-z0-9]+", "-", text)
    text = re.sub(r"-+", "-", text).strip("-")
    return text or "recipe"




def _coerce_sort_value(value: Any) -> tuple[int, float, str] | None:
    """Coerce optional sort fields into a stable comparable value."""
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

    Recipes with chapter_order come first, sorted by chapter_order. Recipes
    without chapter_order come after, sorted alphabetically. If no recipes in a
    chapter have chapter_order, the whole chapter is alphabetical.
    """
    title = localized(recipe.get("title")).casefold()
    rid = str(recipe.get("id", "")).casefold()
    order = _coerce_sort_value(recipe.get("chapter_order"))
    if order is None:
        return (1, 0, 0.0, "", title, rid)
    kind, number, text = order
    return (0, kind, number, text, title, rid)


def chapter_sort_key(chapter: dict[str, Any]) -> tuple[Any, ...]:
    """Sort chapters using sort_order, or order as a friendly alias."""
    title = localized(chapter.get("title")).casefold()
    cid = str(chapter.get("id", "")).casefold()
    order = _coerce_sort_value(chapter.get("sort_order", chapter.get("order")))
    if order is None:
        return (1, 0, 0.0, "", title, cid)
    kind, number, text = order
    return (0, kind, number, text, title, cid)


def month_range_label(best_months: Any) -> str:
    """Return a compact label for best_months, such as Apr-Jun."""
    if not isinstance(best_months, list):
        return ""
    month_names = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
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

def load_yaml_file(path: Path) -> Any:
    with path.open("r", encoding="utf-8") as f:
        return yaml.safe_load(f)


def load_recipes() -> list[dict[str, Any]]:
    recipes: list[dict[str, Any]] = []
    for path in sorted(RECIPES_DIR.glob("*.yaml")):
        data = load_yaml_file(path)
        if data is None:
            print(f"Skipping empty YAML file: {path}")
            continue
        if not isinstance(data, dict):
            raise ValueError(f"Recipe file {path} did not parse as a YAML mapping.")
        if not data.get("id"):
            data["id"] = data.get("slug") or slugify(localized(data.get("title", path.stem)))
        if not data.get("chapter_id"):
            if data.get("chapter"):
                data["chapter_id"] = slugify(str(data["chapter"]))
            elif str(data.get("type", "food")).lower() == "drink":
                data["chapter_id"] = "drinks"
            else:
                data["chapter_id"] = "recipes"
        normalize_recipe_links(data)
        badge = seasonality_badge(data, "en")
        if badge:
            data["seasonality_badge"] = badge
        data["search_text"] = build_search_text(data)
        recipes.append(data)
    recipes.sort(key=lambda r: (str(r.get("chapter_id", "")).casefold(),) + recipe_sort_key(r))
    return recipes


def load_chapters() -> list[dict[str, Any]]:
    defaults = [
        {"id": "recipes", "sort_order": 10, "title": {"en": "Recipes", "fr": "Recettes"}},
        {"id": "drinks", "sort_order": 90, "title": {"en": "Drinks", "fr": "Boissons"}},
    ]
    if not CHAPTERS_FILE.exists():
        print(f"No {CHAPTERS_FILE} found; using default chapters.")
        return defaults

    data = load_yaml_file(CHAPTERS_FILE)
    if data is None:
        return defaults
    if isinstance(data, dict):
        chapters = data.get("chapters", [])
    elif isinstance(data, list):
        chapters = data
    else:
        raise ValueError(f"{CHAPTERS_FILE} must be a mapping with 'chapters:' or a list.")

    for ch in chapters:
        if not isinstance(ch, dict) or not ch.get("id"):
            raise ValueError(f"Bad chapter entry in {CHAPTERS_FILE}: {ch!r}")
    chapters.sort(key=chapter_sort_key)
    return chapters


def collect_strings(value: Any) -> list[str]:
    parts: list[str] = []
    if value is None:
        return parts
    if isinstance(value, str):
        parts.append(value)
    elif isinstance(value, dict):
        for v in value.values():
            parts.extend(collect_strings(v))
    elif isinstance(value, list):
        for v in value:
            parts.extend(collect_strings(v))
    elif isinstance(value, (int, float)):
        parts.append(str(value))
    return parts


def normalize_recipe_links(recipe: dict[str, Any]) -> None:
    """Create a normalized `recipe_links` list for the app while preserving original fields."""
    links: list[dict[str, Any]] = []
    for key in ("recipe_links", "related_recipes", "component_recipes"):
        value = recipe.get(key) or []
        if not isinstance(value, list):
            continue
        for entry in value:
            if isinstance(entry, str):
                links.append({"id": entry, "label": {"en": entry.replace("-", " ").title()}, "relation": key})
            elif isinstance(entry, dict):
                rid = entry.get("id") or entry.get("recipe_id") or entry.get("target")
                if not rid:
                    continue
                label = entry.get("label") or entry.get("title") or {"en": str(rid).replace("-", " ").title()}
                relation = entry.get("relation") or entry.get("type") or key
                links.append({"id": rid, "label": label, "relation": relation})
    if links:
        recipe["recipe_links"] = links


def build_search_text(recipe: dict[str, Any]) -> str:
    keys = [
        "title", "intro", "yield", "dietary", "seasonality", "storage", "ingredients", "steps",
        "notes", "story", "chef_note", "wine_pairings", "recipe_links", "related_recipes", "component_recipes", "type", "chapter_id"
    ]
    parts: list[str] = []
    for key in keys:
        parts.extend(collect_strings(recipe.get(key)))
    return " ".join(p.strip() for p in parts if p and p.strip())


def seasonality_badge(recipe: dict[str, Any], lang: str = "en") -> str:
    """Return the concise seasonality badge the app can display.

    This preserves the full `seasonality` object, but also adds a simple
    generated `seasonality_badge` string for early SwiftUI views.
    """
    seasonality = recipe.get("seasonality") or {}
    if not isinstance(seasonality, dict):
        return ""

    availability = str(seasonality.get("availability", "")).strip().lower().replace("-", "_")
    labels = {
        "en": {"seasonal": "Seasonal", "year_round": "Year-round", "holiday": "Holiday", "pantry": "Pantry"},
        "fr": {"seasonal": "Saisonnier", "year_round": "Toute l’année", "holiday": "Fête", "pantry": "Placard"},
    }

    badge_parts: list[str] = []
    if availability in labels.get(lang, labels["en"]):
        badge_parts.append(labels.get(lang, labels["en"])[availability])

    months = month_range_label(seasonality.get("best_months"))
    if months:
        badge_parts.append(f"Best {months}")

    if badge_parts:
        return " · ".join(badge_parts)

    seasons = seasonality.get("best_seasons") or []
    if seasons:
        return str(seasons[0]).capitalize()
    return ""


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--out-dir", type=Path, default=DEFAULT_RESOURCES_DIR, help="Xcode Resources output directory")
    parser.add_argument("--pretty", action="store_true", help="Pretty-print JSON")
    args = parser.parse_args()

    recipes = load_recipes()
    chapters = load_chapters()

    args.out_dir.mkdir(parents=True, exist_ok=True)
    indent = 2 if args.pretty else None

    recipes_path = args.out_dir / "recipes.json"
    chapters_path = args.out_dir / "chapters.json"

    recipes_path.write_text(json.dumps(recipes, ensure_ascii=False, indent=indent) + "\n", encoding="utf-8")
    chapters_path.write_text(json.dumps(chapters, ensure_ascii=False, indent=indent) + "\n", encoding="utf-8")

    print(f"Wrote {recipes_path}")
    print(f"Wrote {chapters_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
