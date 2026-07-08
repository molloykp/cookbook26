# Recipe Data Schema

Each recipe is stored as YAML so the same source can produce the printed LaTeX book and a future app.

## Key fields

- `base_servings`: canonical serving count used for app scaling.
- `ingredients[].scaling`: use `linear`, `to_taste`, `manual`, or `nonlinear`.
- `dietary.<category>.status`: use `free`, `contains`, `adaptable`, or `unknown`.
- `dietary.<category>.adaptation`: optional bilingual text used when status is `adaptable`.
- `seasonality.best_months`: month numbers, useful for app filtering.
- `seasonality.best_seasons`: printed labels such as Spring, Summer, Fall, Winter.
- `seasonality.peak_ingredients`: searchable seasonal ingredient index entries.
- `wine_pairings`: optional list of suggested pairings with bilingual notes.

## Dietary categories used in the starter template

- `dairy`
- `gluten`
- `peanuts`
- `tree_nuts`
- `soy`
- `citrus`

You can add more categories later, but also update `DIETARY_LABELS` in `scripts/generate_latex.py` if you want them printed as badges and indexed.

## Wine pairing format

Use a list so a recipe can have more than one good pairing.

```yaml
wine_pairings:
  - wine:
      en: Sancerre or other Sauvignon Blanc
      fr: Sancerre ou autre Sauvignon blanc
    style: white
    region: Loire Valley
    notes:
      en: The herbal profile works well with parsley and chives.
      fr: Le profil herbacé accompagne bien le persil et la ciboulette.
```

Suggested fields:

- `wine`: bilingual display name. This is indexed under Wine pairings.
- `style`: broad category such as `white`, `red`, `rosé`, `sparkling`, or `dessert`.
- `region`: useful for the printed index and future app filtering.
- `notes`: bilingual explanation of why the pairing works.

For the future app, you may later add structured fields such as `body`, `acidity`, `tannin`, `sweetness`, `avoid`, or `specific_bottles`.

## Photos

Use the `photos` list rather than a single `image` field. This keeps the book and future app aligned.

```yaml
photos:
  - role: hero
    path: images/recipes/carrot-ginger-soup.jpg
    caption:
      en: Carrot ginger coconut soup, finished with coconut milk.
      fr: Soupe carotte-gingembre au lait de coco.
    alt:
      en: A bowl of orange carrot ginger soup with a smooth texture.
      fr: Un bol de soupe orange carotte-gingembre à la texture lisse.

  - role: process
    path: images/step-by-step/carrot-ginger-soup-blending.jpg
    caption:
      en: Blend only once the carrots are completely tender.
      fr: Mixez seulement lorsque les carottes sont parfaitement tendres.
    alt:
      en: A blender jar filled with cooked carrot soup before blending.
      fr: Un bol de blender rempli de soupe de carottes cuite avant mixage.
    after_step: 4
```

Recommended roles:

- `hero`: the main finished-dish image shown near the top of the recipe.
- `process`: a step-by-step image, optionally displayed after a numbered step with `after_step`.
- `ingredient`: an ingredient or mise en place image. The current LaTeX generator does not display these by default, but the app can.
- `finished`: additional finished-dish images. The current LaTeX generator displays the first `hero` image only, but the app can use the rest.

Keep the `path` relative to the repository root, not the `latex/` folder. For example, use `images/recipes/soup.jpg`.

For the future app, `alt` text is important for accessibility. For the printed book, `caption` is displayed under the image.
