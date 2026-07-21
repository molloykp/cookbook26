python3 - <<'PY'
import json
from pathlib import Path

path = Path("app/CookbookApp/CookbookApp/Resources/recipes.json")
recipes = json.loads(path.read_text(encoding="utf-8"))

bad = []

def is_number_or_null(value):
    return value is None or isinstance(value, (int, float))

for recipe_index, recipe in enumerate(recipes):
    recipe_id = recipe.get("id", f"index-{recipe_index}")
    title = recipe.get("title", {})
    title_en = title.get("en") if isinstance(title, dict) else title

    for ing_index, ing in enumerate(recipe.get("ingredients", [])):
        if not isinstance(ing, dict):
            continue

        # Skip section headings.
        if "section" in ing and "quantity" not in ing:
            continue

        q = ing.get("quantity")
        if not is_number_or_null(q):
            item = ing.get("item", {})
            item_en = item.get("en") if isinstance(item, dict) else item
            unit = ing.get("unit")

            bad.append({
                "recipe_index": recipe_index,
                "recipe_id": recipe_id,
                "title": title_en,
                "ingredient_index": ing_index,
                "quantity": q,
                "unit": unit,
                "item": item_en,
            })

if not bad:
    print("No bad ingredient quantities found.")
else:
    print(f"Found {len(bad)} ingredient quantities that are not numeric/null:\n")

    for b in bad:
        print(f"{b['recipe_id']}  [{b['title']}]")
        print(f"  recipe[{b['recipe_index']}].ingredients[{b['ingredient_index']}]")
        print(f"  quantity: {b['quantity']!r}")
        print(f"  unit: {b['unit']!r}")
        print(f"  item: {b['item']!r}")
        print()
PY
