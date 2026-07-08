Seasonality generator update
============================

Copy these files into your project:

  scripts/generate_latex.py
  scripts/generate_app_data.py

New YAML convention:

  seasonality:
    availability: year_round
    best_seasons: []
    best_months: []
    peak_ingredients: []
    notes:
      en: >
        Good year-round; this recipe does not depend strongly on seasonal produce.
      fr: >
        Bon toute l’année ; cette recette ne dépend pas fortement des produits de saison.

Supported availability values:

  seasonal
  year_round
  holiday
  pantry

LaTeX behavior:
- availability: year_round displays a concise "Year-round" badge.
- availability: holiday displays "Holiday".
- availability: pantry displays "Pantry".
- seasonal or missing availability keeps the previous behavior: display the first best_seasons entry, e.g. Summer.

App JSON behavior:
- The full seasonality object is preserved.
- A generated seasonality_badge field is also added when applicable, e.g. "Year-round".

Rebuild:

  python3 scripts/generate_latex.py
  python3 scripts/generate_app_data.py --pretty
  ./build.sh
