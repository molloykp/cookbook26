python3 - <<'PY'
import json
from pathlib import Path

chapters = json.loads(Path("app/CookbookApp/CookbookApp/Resources/chapters.json").read_text())
recipes = json.loads(Path("app/CookbookApp/CookbookApp/Resources/recipes.json").read_text())

print("chapters:", len(chapters))
print("recipes:", len(recipes))
print("chapter ids:")
for c in chapters:
    print(" ", c.get("id"), "-", c.get("title", {}).get("en"))

recipe_chapters = sorted(set(r.get("chapter_id") for r in recipes))
chapter_ids = sorted(set(c.get("id") for c in chapters))

print()
print("recipe chapter_ids missing from chapters.json:")
for cid in sorted(set(recipe_chapters) - set(chapter_ids)):
    print(" ", cid)
PY
