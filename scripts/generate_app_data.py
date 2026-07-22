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
import shutil
from pathlib import Path
from pathlib import PurePosixPath
from typing import Any

import yaml

ROOT = Path(__file__).resolve().parents[1]
RECIPES_DIR = ROOT / "recipes-data"
CHAPTERS_FILE = ROOT / "chapters-data" / "chapters.yaml"
DEFAULT_RESOURCES_DIR = ROOT / "app" / "CookbookApp" / "CookbookApp" / "Resources"
SUPPORTED_IMAGE_EXTENSIONS = {
    ".gif",
    ".heic",
    ".heif",
    ".jpeg",
    ".jpg",
    ".png",
    ".webp",
}


FEATURE_LABELS = {
    "slow_cooker": "Slow Cooker",
    "make_ahead": "Make Ahead",
    "weekly_fridge": "Good for the Week",
    "freezer_friendly": "Freezer Friendly",
    "weeknight": "Weeknight",
    "entertaining": "Entertaining",
}

CONTAINS_LABELS = {
    "beef": "Beef",
    "pork": "Pork",
    "poultry": "Poultry",
    "seafood": "Seafood",
    "dairy": "Dairy",
    "gluten": "Gluten",
    "nuts": "Nuts",
    "peanuts": "Peanuts",
    "tree_nuts": "Tree Nuts",
    "alcohol": "Alcohol",
    "egg": "Egg",
}

# Conservative, app-search-oriented inference. These generated flags are useful for
# hiding obvious matches, but they are not a substitute for manually reviewed
# `contains:` or `verified_free:` fields when safety matters.
INFER_CONTAINS_PATTERNS: dict[str, list[str]] = {
    "beef": [
        r"\bbeef\b", r"\bsteak\b", r"\brib\s*eye\b", r"\bstrip\s*steak\b",
        r"\bbeef\s+tenderloin\b", r"\bchateaubriand\b",
        r"\bground\s*beef\b", r"\bshort\s*ribs?\b",
    ],
    "pork": [
        r"\bpork\b", r"\bbacon\b", r"\bham\b", r"\bpancetta\b", r"\bprosciutto\b",
        r"\bchorizo\b", r"\bandouille\b",
    ],
    "poultry": [r"\bchicken\b", r"\bturkey\b", r"\bduck\b", r"\bpoultry\b"],
    "seafood": [
        r"\bshrimp\b", r"\bcrab\b", r"\blobster\b", r"\bscallops?\b", r"\bcod\b",
        r"\bsalmon\b", r"\bfish\b", r"\btuna\b", r"\bcalamari\b", r"\bmussels?\b",
        r"\bclams?\b", r"\bsaint[- ]jacques\b",
    ],
    "dairy": [
        r"\bmilk\b", r"\bcream\b", r"\bbutter\b", r"\bcheese\b", r"\bparmesan\b",
        r"\bricotta\b", r"\byogurt\b", r"\bcream\s*cheese\b", r"\bsour\s*cream\b",
        r"\bcrème\b", r"\bhalf[- ]and[- ]half\b",
    ],
    "gluten": [
        r"\bflour\b", r"\bbread\b", r"\bpasta\b", r"\bpanko\b", r"\bbreadcrumbs?\b",
        r"\btortellini\b", r"\bsoy\s*sauce\b",
    ],
    "nuts": [r"\balmonds?\b", r"\bwalnuts?\b", r"\bpecans?\b", r"\bhazelnuts?\b", r"\bpistachios?\b", r"\bpine\s*nuts?\b"],
    "peanuts": [r"\bpeanuts?\b"],
    "tree_nuts": [r"\balmonds?\b", r"\bwalnuts?\b", r"\bpecans?\b", r"\bhazelnuts?\b", r"\bpistachios?\b", r"\bpine\s*nuts?\b"],
    "alcohol": [
        r"\bwine\b", r"\bbrandy\b", r"\bcognac\b", r"\bbeer\b", r"\bchampagne\b",
        r"\bvodka\b", r"\bgin\b", r"\brum\b", r"\btequila\b", r"\bbourbon\b",
        r"\bliqueur\b", r"\baperol\b", r"\bcardamaro\b", r"\bst[- ]germain\b",
    ],
    "egg": [r"\beggs?\b", r"\byolks?\b", r"\bwhites?\b"],
}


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

def _numeric(value: Any) -> int | float | None:
    """Return a JSON-friendly number if value is numeric, otherwise None."""
    if isinstance(value, bool) or value is None:
        return None
    if isinstance(value, (int, float)):
        return value
    try:
        f = float(str(value).strip())
    except (TypeError, ValueError):
        return None
    return int(f) if abs(f - round(f)) < 1e-9 else f


def parse_time_amount(value: str) -> dict[str, Any] | None:
    """Parse older free-text time strings into the structured time schema."""
    raw = str(value).strip()
    if not raw:
        return None
    x = raw.lower().replace("–", "-").replace("—", "-")
    unit_re = r"(minutes?|mins?|min|hours?|hrs?|hr)"

    m = re.fullmatch(r"\s*([0-9]+(?:\.[0-9]+)?)\s*(?:-|to|à)\s*([0-9]+(?:\.[0-9]+)?)\s*" + unit_re + r"\s*", x)
    if m:
        unit = m.group(3)
        unit = "hours" if unit.startswith(("hour", "hr")) else "minutes"
        return {"min_quantity": _numeric(m.group(1)), "max_quantity": _numeric(m.group(2)), "unit": unit}

    m = re.fullmatch(r"\s*([0-9]+(?:\.[0-9]+)?)\s*" + unit_re + r"\s*", x)
    if m:
        unit = m.group(2)
        unit = "hours" if unit.startswith(("hour", "hr")) else "minutes"
        return {"quantity": _numeric(m.group(1)), "unit": unit}

    m = re.fullmatch(r"\s*([0-9]+(?:\.[0-9]+)?)\s*(hours?|hrs?|hr)\s+([0-9]+(?:\.[0-9]+)?)\s*(minutes?|mins?|min)\s*", x)
    if m:
        total_minutes = float(m.group(1)) * 60 + float(m.group(3))
        return {"quantity": _numeric(total_minutes), "unit": "minutes"}

    return None


def _parse_range_quantity(value: Any, unit: Any) -> dict[str, Any] | None:
    """Parse a string quantity range like '6-8' into min/max quantity."""
    if not isinstance(value, str):
        return None
    x = value.strip().replace("–", "-").replace("—", "-")
    m = re.fullmatch(r"([0-9]+(?:\.[0-9]+)?)\s*(?:-|to|à)\s*([0-9]+(?:\.[0-9]+)?)", x, flags=re.I)
    if not m:
        return None
    result = {"min_quantity": _numeric(m.group(1)), "max_quantity": _numeric(m.group(2))}
    if unit is not None:
        result["unit"] = unit
    return result


def normalize_time_schema(recipe: dict[str, Any]) -> None:
    """Normalize time/timing fields before writing app JSON.

    Supported canonical forms:

      time:
        total:
          quantity: 45
          unit: minutes

      time:
        cook:
          min_quantity: 45
          max_quantity: 60
          unit: minutes

    This function is intentionally forgiving so older YAML such as
    `total: 45 minutes` or `quantity: "6-8"` does not break the app JSON.
    """
    for field in ("time", "timing"):
        value = recipe.get(field)
        if not isinstance(value, dict):
            continue

        for key, amount in list(value.items()):
            replacement: dict[str, Any] | None = None

            if isinstance(amount, str):
                replacement = parse_time_amount(amount)

            elif isinstance(amount, dict):
                q = amount.get("quantity")
                if isinstance(q, str):
                    replacement = _parse_range_quantity(q, amount.get("unit")) or parse_time_amount(q)
                    if replacement is not None:
                        for old_key, old_value in amount.items():
                            if old_key not in {"quantity", "unit"}:
                                replacement[old_key] = old_value

                min_q = amount.get("min_quantity")
                max_q = amount.get("max_quantity")
                if replacement is None and (isinstance(min_q, str) or isinstance(max_q, str)):
                    new_min = _numeric(min_q)
                    new_max = _numeric(max_q)
                    if new_min is not None and new_max is not None:
                        replacement = {"min_quantity": new_min, "max_quantity": new_max}
                        if amount.get("unit") is not None:
                            replacement["unit"] = amount.get("unit")
                        for old_key, old_value in amount.items():
                            if old_key not in {"min_quantity", "max_quantity", "unit"}:
                                replacement[old_key] = old_value

            if replacement is not None:
                value[key] = replacement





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
        normalize_ingredient_preparation(data, path)
        normalize_time_schema(data)
        normalize_recipe_links(data)
        badge = seasonality_badge(data, "en")
        if badge:
            data["seasonality_badge"] = badge
        enrich_app_fields(data)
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


def _safe_image_path(raw_path: Any, context: str) -> PurePosixPath:
    """Return a safe repository-relative image path.

    Image references are copied into the app bundle, so absolute paths and
    parent-directory traversal must never be accepted.
    """
    value = str(raw_path or "").strip().replace("\\", "/")
    relative = PurePosixPath(value)
    if (
        not value
        or relative.is_absolute()
        or not relative.parts
        or relative.parts[0] != "images"
        or ".." in relative.parts
    ):
        raise ValueError(
            f"{context}: image path must be relative to the repository images/ "
            f"directory, got {raw_path!r}"
        )
    return relative


def _case_insensitive_file(relative: PurePosixPath) -> Path | None:
    """Resolve a repository path while tolerating filename-case differences."""
    current = ROOT
    for part in relative.parts:
        exact = current / part
        if exact.exists():
            current = exact
            continue
        if not current.is_dir():
            return None
        matches = [child for child in current.iterdir() if child.name.casefold() == part.casefold()]
        if not matches:
            return None
        if len(matches) > 1:
            names = ", ".join(sorted(child.name for child in matches))
            raise ValueError(f"Ambiguous case-insensitive image path {relative}: {names}")
        current = matches[0]
    return current if current.is_file() else None


def _resolve_source_image(
    raw_path: Any,
    context: str,
) -> tuple[Path, PurePosixPath]:
    """Resolve a YAML image reference and choose its app-bundle path.

    Existing extensions are kept exactly as written in YAML. If the extension
    is omitted, a single matching source image is found and its extension is
    appended to the generated JSON path.
    """
    relative = _safe_image_path(raw_path, context)
    source = _case_insensitive_file(relative)

    if source is None and not relative.suffix:
        parent_relative = PurePosixPath(*relative.parts[:-1])
        parent = ROOT if not parent_relative.parts else _case_insensitive_directory(parent_relative)
        if parent is not None:
            candidates = [
                child
                for child in parent.iterdir()
                if child.is_file()
                and child.stem.casefold() == relative.name.casefold()
                and child.suffix.casefold() in SUPPORTED_IMAGE_EXTENSIONS
            ]
            if len(candidates) == 1:
                source = candidates[0]
                relative = PurePosixPath(f"{relative}{source.suffix}")
            elif len(candidates) > 1:
                names = ", ".join(sorted(child.name for child in candidates))
                raise ValueError(f"{context}: image path {raw_path!r} is ambiguous: {names}")

    if source is None:
        raise FileNotFoundError(f"{context}: referenced image does not exist: {raw_path}")
    if source.suffix.casefold() not in SUPPORTED_IMAGE_EXTENSIONS:
        raise ValueError(f"{context}: unsupported image type: {source.name}")
    return source, relative


def _case_insensitive_directory(relative: PurePosixPath) -> Path | None:
    """Resolve a repository directory while tolerating case differences."""
    current = ROOT
    for part in relative.parts:
        exact = current / part
        if exact.is_dir():
            current = exact
            continue
        if not current.is_dir():
            return None
        matches = [
            child
            for child in current.iterdir()
            if child.is_dir() and child.name.casefold() == part.casefold()
        ]
        if not matches:
            return None
        if len(matches) > 1:
            names = ", ".join(sorted(child.name for child in matches))
            raise ValueError(f"Ambiguous case-insensitive image directory {relative}: {names}")
        current = matches[0]
    return current


def _collect_image_references(
    recipes: list[dict[str, Any]],
    chapters: list[dict[str, Any]],
) -> list[tuple[dict[str, Any] | list[Any], str | int, Any, str]]:
    """Collect mutable locations for recipe and chapter image paths."""
    references: list[tuple[dict[str, Any] | list[Any], str | int, Any, str]] = []

    for recipe in recipes:
        recipe_id = str(recipe.get("id") or "unknown recipe")
        photos = recipe.get("photos") or []
        if not isinstance(photos, list):
            raise ValueError(f"Recipe {recipe_id}: photos must be a list")
        for index, photo in enumerate(photos):
            context = f"Recipe {recipe_id}, photo {index + 1}"
            if isinstance(photo, str):
                references.append((photos, index, photo, context))
            elif isinstance(photo, dict):
                if photo.get("path"):
                    references.append((photo, "path", photo["path"], context))
            else:
                raise ValueError(f"{context}: photo must be a path or mapping")

    for chapter in chapters:
        chapter_id = str(chapter.get("id") or "unknown chapter")
        image = chapter.get("image")
        context = f"Chapter {chapter_id}"
        if isinstance(image, str):
            references.append((chapter, "image", image, context))
        elif isinstance(image, dict) and image.get("path"):
            references.append((image, "path", image["path"], context))

    return references


def copy_referenced_images(
    recipes: list[dict[str, Any]],
    chapters: list[dict[str, Any]],
    out_dir: Path,
) -> int:
    """Validate and copy every JSON-referenced image into Xcode Resources.

    The original repository-relative layout is preserved below Resources so
    the generated JSON path can be used directly by the iPhone app.
    """
    references = _collect_image_references(recipes, chapters)
    resolved: list[
        tuple[dict[str, Any] | list[Any], str | int, Path, PurePosixPath]
    ] = []
    errors: list[str] = []

    for container, key, raw_path, context in references:
        try:
            source, bundle_path = _resolve_source_image(raw_path, context)
            resolved.append((container, key, source, bundle_path))
        except (FileNotFoundError, ValueError) as error:
            errors.append(str(error))

    if errors:
        details = "\n".join(f"  - {error}" for error in errors)
        raise ValueError(f"Image validation failed:\n{details}")

    copies: dict[str, tuple[Path, PurePosixPath]] = {}
    for container, key, source, bundle_path in resolved:
        container[key] = bundle_path.as_posix()
        destination_key = bundle_path.as_posix().casefold()
        previous = copies.get(destination_key)
        if previous is not None and previous[0].resolve() != source.resolve():
            raise ValueError(
                f"Two source images would overwrite {bundle_path}: "
                f"{previous[0]} and {source}"
            )
        copies[destination_key] = (source, bundle_path)

    for source, bundle_path in copies.values():
        destination = out_dir.joinpath(*bundle_path.parts)
        destination.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(source, destination)

    return len(copies)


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



def _flagify(value: Any) -> str:
    """Normalize a tag/flag name for stable app filtering."""
    text = str(value or "").strip().lower()
    text = text.replace("-", "_").replace(" ", "_")
    text = re.sub(r"[^a-z0-9_]+", "", text)
    text = re.sub(r"_+", "_", text).strip("_")
    return text


def normalize_flag_list(value: Any) -> list[str]:
    """Normalize optional YAML fields like features/contains/verified_free.

    Supported YAML forms:
      features: [slow_cooker, make_ahead]
      features: {slow_cooker: true, weeknight: false}
      contains: beef
    """
    result: list[str] = []

    def add_one(v: Any) -> None:
        flag = _flagify(v)
        if flag and flag not in result:
            result.append(flag)

    if value is None:
        return result
    if isinstance(value, str):
        for part in re.split(r"[,;]", value):
            add_one(part)
    elif isinstance(value, dict):
        for key, enabled in value.items():
            if enabled is True or (isinstance(enabled, str) and enabled.strip().lower() in {"true", "yes", "y", "1"}):
                add_one(key)
    elif isinstance(value, list):
        for item in value:
            if isinstance(item, dict):
                for key, enabled in item.items():
                    if enabled is not False:
                        add_one(key)
            else:
                add_one(item)
    return result


def label_flags(flags: list[str], labels: dict[str, str]) -> list[str]:
    return [labels.get(flag, flag.replace("_", " ").title()) for flag in flags]


def ingredient_strings(recipe: dict[str, Any], lang: str = "en") -> list[str]:
    strings: list[str] = []
    for ing in recipe.get("ingredients", []) or []:
        if not isinstance(ing, dict):
            continue
        if "section" in ing and "item" not in ing:
            continue
        for key in ("item", "section", "notes", "preparation"):
            value = ing.get(key)
            text = localized(value, lang).strip()
            if text:
                strings.append(text)
    return strings


def normalize_ingredient_preparation(recipe: dict[str, Any], source: Path | None = None) -> None:
    """Normalize optional ingredient preparation text for app decoding.

    The canonical ingredient identity stays in ``item``.  Preparation details
    such as chopped, minced, peeled, drained, or divided stay in a separate
    localized ``preparation`` field.  YAML authors may use either the preferred
    ``{en, fr}`` mapping or a short English string; strings are normalized to a
    mapping because the Swift app decodes ``LocalizedText`` objects.
    """
    ingredients = recipe.get("ingredients") or []
    if not isinstance(ingredients, list):
        location = f" in {source}" if source else ""
        raise ValueError(f"Recipe ingredients must be a list{location}.")

    for index, ingredient in enumerate(ingredients):
        if not isinstance(ingredient, dict) or "preparation" not in ingredient:
            continue

        preparation = ingredient.get("preparation")
        if preparation is None:
            continue
        if isinstance(preparation, str):
            ingredient["preparation"] = {"en": preparation}
            continue
        if isinstance(preparation, dict):
            continue

        location = f" in {source}" if source else ""
        raise ValueError(
            f"Ingredient {index + 1} preparation must be text or an en/fr mapping{location}."
        )


def build_ingredient_search_text(recipe: dict[str, Any]) -> str:
    """Search text for ingredient-driven filtering, separate from full recipe text."""
    parts: list[str] = []
    for lang in ("en", "fr"):
        parts.extend(ingredient_strings(recipe, lang))
    # Include title lightly so 'beef' in Chateaubriand Beef Tenderloin helps search,
    # but keep this separate from general story/notes/wine-pairing text.
    parts.append(localized(recipe.get("title"), "en"))
    parts.append(localized(recipe.get("title"), "fr"))
    return " ".join(p.strip() for p in parts if p and p.strip())


def infer_contains_flags(recipe: dict[str, Any]) -> list[str]:
    """Infer likely contains flags from ingredient/title text.

    The app should display these as generated/inferred flags, not as verified
    dietary claims. Manual YAML fields remain authoritative:
      contains: [beef]
      verified_free: [beef]
    """
    haystack = build_ingredient_search_text(recipe).casefold()
    found: list[str] = []
    for flag, patterns in INFER_CONTAINS_PATTERNS.items():
        if any(re.search(pattern, haystack, flags=re.I) for pattern in patterns):
            found.append(flag)
    return found


def enrich_app_fields(recipe: dict[str, Any]) -> None:
    """Add generated app-facing filter/search fields without requiring every YAML
    file to explicitly include every possible flag.
    """
    features = normalize_flag_list(recipe.get("features"))
    manual_contains = normalize_flag_list(recipe.get("contains"))
    verified_free = normalize_flag_list(recipe.get("verified_free"))
    inferred_contains = infer_contains_flags(recipe)

    combined_contains = []
    for flag in manual_contains + inferred_contains:
        if flag not in combined_contains:
            combined_contains.append(flag)

    ingredient_search = build_ingredient_search_text(recipe)

    recipe["app_filters"] = {
        "features": features,
        "feature_badges": label_flags(features, FEATURE_LABELS),
        "contains": manual_contains,
        "contains_badges": label_flags(manual_contains, CONTAINS_LABELS),
        "inferred_contains": inferred_contains,
        "inferred_contains_badges": label_flags(inferred_contains, CONTAINS_LABELS),
        "avoidance_flags": combined_contains,
        "avoidance_badges": label_flags(combined_contains, CONTAINS_LABELS),
        "verified_free": verified_free,
        "verified_free_badges": label_flags(verified_free, CONTAINS_LABELS),
    }

    # Top-level aliases are convenient for early SwiftUI views and harmless for
    # Codable models that ignore unknown keys.
    recipe["feature_badges"] = recipe["app_filters"]["feature_badges"]
    recipe["contains_flags"] = manual_contains
    recipe["inferred_contains_flags"] = inferred_contains
    recipe["avoidance_flags"] = combined_contains
    recipe["verified_free_flags"] = verified_free
    recipe["ingredient_search_text"] = ingredient_search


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
    image_count = copy_referenced_images(recipes, chapters, args.out_dir)
    indent = 2 if args.pretty else None

    recipes_path = args.out_dir / "recipes.json"
    chapters_path = args.out_dir / "chapters.json"

    recipes_path.write_text(json.dumps(recipes, ensure_ascii=False, indent=indent) + "\n", encoding="utf-8")
    chapters_path.write_text(json.dumps(chapters, ensure_ascii=False, indent=indent) + "\n", encoding="utf-8")

    print(f"Wrote {recipes_path}")
    print(f"Wrote {chapters_path}")
    print(f"Copied {image_count} referenced images to {args.out_dir / 'images'}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
