Side-by-side ingredient/photo layout fix
=======================================

This package corrects the generator bug that emitted:

  \\begin{ingredientswithphoto}{...}

instead of:

  \begin{ingredientswithphoto}{...}

The doubled backslash made LaTeX treat the line as a line break command, causing:

  LaTeX Error: There's no line here to end.

Files included:

  scripts/generate_latex.py
  cookbook_sty_side_by_side_ingredients_snippet.tex

Install:

1. Replace your scripts/generate_latex.py with the included version.
2. Replace the earlier ingredientswithphoto snippet in latex/cookbook.sty with the corrected snippet in cookbook_sty_side_by_side_ingredients_snippet.tex.
3. Regenerate the LaTeX files and rebuild the PDF.

YAML usage:

photos:
  - role: hero
    layout: side_by_side_with_ingredients
    path: images/recipes/ScallopsWatercress.jpg
    caption:
      en: Scallops in watercress cream.
      fr: Noix de Saint-Jacques à la crème de cresson.
    alt:
      en: Seared scallops served over watercress cream.
      fr: Noix de Saint-Jacques poêlées servies sur une crème de cresson.
