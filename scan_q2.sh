python3 - <<'PY'
import json
from pathlib import Path

recipes = json.loads(Path("app/CookbookApp/CookbookApp/Resources/recipes.json").read_text())

r = recipes[30]
print("Recipe index:", 30)
print("Recipe id:", r.get("id"))
print("Recipe title:", json.dumps(r.get("title"), ensure_ascii=False))
print("time:", json.dumps(r.get("time"), indent=2, ensure_ascii=False))
PY
