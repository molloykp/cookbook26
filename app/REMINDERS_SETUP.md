# Apple Reminders setup

The Reminders integration adds one new Swift source file and updates
`ContentView.swift`.

## Files

- Replace `CookbookApp/ContentView.swift` with the new version.
- Add `CookbookApp/ReminderStore.swift` to the CookbookApp target. If the Xcode
  project does not use synchronized folders, drag the file into the CookbookApp
  group and select **Copy items if needed** and the **CookbookApp** target.

`CookbookAppApp.swift`, the JSON resources, and the asset catalog are unchanged.

## Privacy descriptions

In Xcode, select the project, select the CookbookApp target, open **Info**, and
add these custom iOS target properties:

| Xcode property | Raw key | Suggested value |
| --- | --- | --- |
| Privacy - Reminders Full Access Usage Description | `NSRemindersFullAccessUsageDescription` | Cookbook uses Reminders access to add recipe ingredients to your selected shopping list. |
| Privacy - Reminders Usage Description | `NSRemindersUsageDescription` | Cookbook uses Reminders access to add recipe ingredients to your selected shopping list. |

The second property supports the iOS 16 fallback. It can be omitted if the
deployment target is iOS 17 or newer.

## First run

1. Run the app on the iPhone.
2. Open the new **Settings** tab.
3. Tap **Allow Reminders Access** and grant full access.
4. Select **Groceries** (or another Reminders list) from the Shopping list picker.
5. Open a recipe and use **Add all to Groceries** or an individual cart button.

