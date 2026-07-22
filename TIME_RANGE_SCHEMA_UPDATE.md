# Cookbook time-range schema update

## Schema

Single-value time:

```yaml
time:
  total:
    quantity: 45
    unit: minutes
```

Range time:

```yaml
time:
  cook:
    min_quantity: 45
    max_quantity: 60
    unit: minutes
```

The same structure is also supported under `timing:`.

## Generator changes

- `scripts/generate_latex.py` now renders time ranges in the metadata line.
- `scripts/generate_latex.py` tolerates older string time values, but the YAML has been cleaned up where found.
- `scripts/generate_app_data.py` normalizes old time strings and range quantities before writing JSON.
- Generated app JSON should no longer contain string values under any `quantity` key.

## Recipe files changed

- `asparagus-risotto.yaml`
- `carnitas.yaml`
- `chateaubriand-beef-tenderloin.yaml`
- `curried-cauliflower-cilantro-sauce.yaml`
- `ginger-juice.yaml`
- `korean-pork-bulgogi.yaml`
- `parmesan-eggplant.yaml`
- `pickle-dip.yaml`
- `pork-brine-formula.yaml`
- `portobello-mushroom-burgers.yaml`
- `ratatouille-boats.yaml`
- `red-pepper-coulis.yaml`
- `stuffed-portobello-mushrooms-spinach-pepper-coulis.yaml`
- `thai-pork-eggplant.yaml`
- `wild-mushroom-tart.yaml`

## Specific conversions

- `asparagus-risotto.yaml` `time.prep` -> `{'quantity': 15, 'unit': 'minutes'}`
- `asparagus-risotto.yaml` `time.cook` -> `{'quantity': 45, 'unit': 'minutes'}`
- `asparagus-risotto.yaml` `time.total` -> `{'quantity': 1, 'unit': 'hours'}`
- `asparagus-risotto.yaml` `time.need_to_start` -> `{'quantity': 1, 'unit': 'hours'}`
- `carnitas.yaml` `time.cook` -> `{'min_quantity': 6, 'max_quantity': 8, 'unit': 'hour'}`
- `chateaubriand-beef-tenderloin.yaml` `timing.need_to_start` -> `{'min_quantity': 11, 'max_quantity': 14, 'unit': 'hours'}`
- `chateaubriand-beef-tenderloin.yaml` `timing.total` -> `{'min_quantity': 11, 'max_quantity': 14, 'unit': 'hours'}`
- `curried-cauliflower-cilantro-sauce.yaml` `time.prep` -> `{'quantity': 40, 'unit': 'minutes'}`
- `curried-cauliflower-cilantro-sauce.yaml` `time.cook` -> `{'quantity': 30, 'unit': 'minutes'}`
- `curried-cauliflower-cilantro-sauce.yaml` `time.total` -> `{'quantity': 40, 'unit': 'minutes'}`
- `curried-cauliflower-cilantro-sauce.yaml` `time.need_to_start` -> `{'quantity': 40, 'unit': 'minutes'}`
- `ginger-juice.yaml` `time.prep` -> `{'quantity': 10, 'unit': 'minutes'}`
- `ginger-juice.yaml` `time.cook` -> `{'quantity': 0, 'unit': 'minutes'}`
- `ginger-juice.yaml` `time.total` -> `{'quantity': 10, 'unit': 'minutes'}`
- `korean-pork-bulgogi.yaml` `time.inactive` -> `{'min_quantity': 6, 'max_quantity': 8, 'unit': 'hour'}`
- `parmesan-eggplant.yaml` `time.prep` -> `{'quantity': 40, 'unit': 'minutes'}`
- `parmesan-eggplant.yaml` `time.cook` -> `{'quantity': 20, 'unit': 'minutes'}`
- `parmesan-eggplant.yaml` `time.total` -> `{'quantity': 1, 'unit': 'hours'}`
- `parmesan-eggplant.yaml` `time.need_to_start` -> `{'quantity': 1, 'unit': 'hours'}`
- `pickle-dip.yaml` `time.prep` -> `{'quantity': 15, 'unit': 'minutes'}`
- `pickle-dip.yaml` `time.total` -> `{'quantity': 195, 'unit': 'minutes'}`
- `pickle-dip.yaml` `time.inactive` -> `{'quantity': 3, 'unit': 'hours'}`
- `pickle-dip.yaml` `time.need_to_start` -> `{'quantity': 3, 'unit': 'hours'}`
- `pork-brine-formula.yaml` `time.inactive` -> `{'min_quantity': 4, 'max_quantity': 6, 'unit': 'hour'}`
- `portobello-mushroom-burgers.yaml` `time.prep` -> `{'quantity': 10, 'unit': 'minutes'}`
- `portobello-mushroom-burgers.yaml` `time.cook` -> `{'quantity': 15, 'unit': 'minutes'}`
- `portobello-mushroom-burgers.yaml` `time.total` -> `{'quantity': 3.5, 'unit': 'hours'}`
- `portobello-mushroom-burgers.yaml` `time.inactive` -> `{'min_quantity': 2, 'max_quantity': 3, 'unit': 'hours'}`
- `portobello-mushroom-burgers.yaml` `time.need_to_start` -> `{'quantity': 3.5, 'unit': 'hours'}`
- `ratatouille-boats.yaml` `time.prep` -> `{'quantity': 40, 'unit': 'minutes'}`
- `ratatouille-boats.yaml` `time.cook` -> `{'quantity': 20, 'unit': 'minutes'}`
- `ratatouille-boats.yaml` `time.total` -> `{'quantity': 1, 'unit': 'hours'}`
- `ratatouille-boats.yaml` `time.need_to_start` -> `{'quantity': 1, 'unit': 'hours'}`
- `red-pepper-coulis.yaml` `time.prep` -> `{'quantity': 10, 'unit': 'minutes'}`
- `red-pepper-coulis.yaml` `time.cook` -> `{'quantity': 25, 'unit': 'minutes'}`
- `red-pepper-coulis.yaml` `time.total` -> `{'quantity': 35, 'unit': 'minutes'}`
- `stuffed-portobello-mushrooms-spinach-pepper-coulis.yaml` `time.prep` -> `{'quantity': 10, 'unit': 'minutes'}`
- `stuffed-portobello-mushrooms-spinach-pepper-coulis.yaml` `time.cook` -> `{'quantity': 75, 'unit': 'minutes'}`
- `stuffed-portobello-mushrooms-spinach-pepper-coulis.yaml` `time.total` -> `{'quantity': 1.5, 'unit': 'hours'}`
- `stuffed-portobello-mushrooms-spinach-pepper-coulis.yaml` `time.need_to_start` -> `{'quantity': 1.5, 'unit': 'hours'}`
- `thai-pork-eggplant.yaml` `time.inactive` -> `{'min_quantity': 8, 'max_quantity': 18, 'unit': 'hour'}`
- `wild-mushroom-tart.yaml` `time.prep` -> `{'quantity': 15, 'unit': 'minutes'}`
- `wild-mushroom-tart.yaml` `time.cook` -> `{'quantity': 45, 'unit': 'minutes'}`
- `wild-mushroom-tart.yaml` `time.total` -> `{'quantity': 1, 'unit': 'hours'}`
- `wild-mushroom-tart.yaml` `time.need_to_start` -> `{'quantity': 1, 'unit': 'hours'}`

## Swift model note

If your Swift model has a time amount type, it should support optional range fields:

```swift
struct TimeAmount: Codable, Hashable {
    let quantity: Double?
    let minQuantity: Double?
    let maxQuantity: Double?
    let unit: String?

    enum CodingKeys: String, CodingKey {
        case quantity
        case minQuantity = "min_quantity"
        case maxQuantity = "max_quantity"
        case unit
    }
}
```

Existing single-value times use `quantity`; range times use `minQuantity` and `maxQuantity`.
