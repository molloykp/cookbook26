import SwiftUI

// MARK: - Basic localized text

struct LocalizedText: Codable {
    let en: String?
    let fr: String?

    var display: String {
        en ?? fr ?? ""
    }
}

// MARK: - Recipe model

struct Recipe: Identifiable, Codable {
    let id: String
    let title: LocalizedText
    let base_servings: Double?
    let yield: LocalizedText?
    let time: RecipeTime?
    let dietary: [String: DietaryInfo]?
    let seasonality: Seasonality?
    let ingredients: [IngredientEntry]?
    let steps: [LocalizedText]?
    let notes: LocalizedText?
    let wine_pairings: [WinePairing]?
    let photos: [RecipePhoto]?
    let search_text: String?
}

struct RecipeTime: Codable {
    let total: TimeAmount?
    let prep: TimeAmount?
    let cook: TimeAmount?
    let inactive: TimeAmount?
}

struct TimeAmount: Codable {
    let quantity: Double?
    let unit: String?
}

struct DietaryInfo: Codable {
    let status: String?
    let adaptation: LocalizedText?
}

struct Seasonality: Codable {
    let best_seasons: [String]?
    let best_months: [Int]?
    let peak_ingredients: [String]?
    let notes: LocalizedText?
}

struct IngredientEntry: Identifiable, Codable {
    var id = UUID()

    let section: LocalizedText?
    let quantity: Double?
    let unit: String?
    let item: LocalizedText?
    let scaling: String?

    enum CodingKeys: String, CodingKey {
        case section
        case quantity
        case unit
        case item
        case scaling
    }
}

struct WinePairing: Identifiable, Codable {
    var id = UUID()

    let wine: LocalizedText?
    let style: String?
    let body: String?
    let region: String?
    let notes: LocalizedText?

    enum CodingKeys: String, CodingKey {
        case wine
        case style
        case body
        case region
        case notes
    }
}

struct RecipePhoto: Identifiable, Codable {
    var id = UUID()

    let role: String?
    let layout: String?
    let path: String?
    let caption: LocalizedText?
    let alt: LocalizedText?

    enum CodingKeys: String, CodingKey {
        case role
        case layout
        case path
        case caption
        case alt
    }
}

// MARK: - Main view

struct ContentView: View {
    @State private var recipes: [Recipe] = []
    @State private var searchText = ""

    var filteredRecipes: [Recipe] {
        if searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return recipes
        }

        return recipes.filter { recipe in
            recipe.title.display.localizedCaseInsensitiveContains(searchText) ||
            (recipe.search_text ?? "").localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        NavigationStack {
            List(filteredRecipes) { recipe in
                NavigationLink {
                    RecipeDetailView(recipe: recipe)
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(recipe.title.display)
                            .font(.headline)

                        if let yield = recipe.yield?.display, !yield.isEmpty {
                            Text(yield)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }

                        RecipeBadgeRow(recipe: recipe)
                    }
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle("Cookbook")
            .searchable(text: $searchText)
            .task {
                recipes = loadRecipes()
            }
        }
    }
}

// MARK: - Recipe detail

struct RecipeDetailView: View {
    let recipe: Recipe

    @State private var selectedServings: Double

    init(recipe: Recipe) {
        self.recipe = recipe
        _selectedServings = State(initialValue: recipe.base_servings ?? 4)
    }

    var scalingFactor: Double {
        guard let base = recipe.base_servings, base > 0 else {
            return 1
        }
        return selectedServings / base
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {

                Text(recipe.title.display)
                    .font(.largeTitle)
                    .bold()

                if let yield = recipe.yield?.display, !yield.isEmpty {
                    Text(yield)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                HeroPhotoView(recipe: recipe)

                RecipeBadgeRow(recipe: recipe)

                if let baseServings = recipe.base_servings {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Servings")
                            .font(.headline)

                        Stepper(
                            "\(Int(selectedServings)) servings",
                            value: $selectedServings,
                            in: 1...16,
                            step: 1
                        )

                        Text("Base recipe: \(Int(baseServings)) servings")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if let time = recipe.time {
                    TimeSection(time: time)
                }

                if let ingredients = recipe.ingredients, !ingredients.isEmpty {
                    IngredientsSection(
                        ingredients: ingredients,
                        scalingFactor: scalingFactor
                    )
                }

                if let steps = recipe.steps, !steps.isEmpty {
                    StepsSection(steps: steps)
                }

                if let notes = recipe.notes?.display, !notes.isEmpty {
                    SectionBlock(title: "Notes") {
                        Text(notes)
                    }
                }

                if let pairings = recipe.wine_pairings, !pairings.isEmpty {
                    WinePairingsSection(pairings: pairings)
                }
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle(recipe.title.display)
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Sections

struct TimeSection: View {
    let time: RecipeTime

    var body: some View {
        SectionBlock(title: "Time") {
            VStack(alignment: .leading, spacing: 4) {
                timeLine("Total", time.total)
                timeLine("Prep", time.prep)
                timeLine("Cook", time.cook)
                timeLine("Inactive", time.inactive)
            }
        }
    }

    @ViewBuilder
    func timeLine(_ label: String, _ amount: TimeAmount?) -> some View {
        if let quantity = amount?.quantity, let unit = amount?.unit {
            Text("\(label): \(formatNumber(quantity)) \(unit)")
        }
    }
}

struct IngredientsSection: View {
    let ingredients: [IngredientEntry]
    let scalingFactor: Double

    var body: some View {
        SectionBlock(title: "Ingredients") {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(ingredients) { ingredient in
                    if let section = ingredient.section?.display, !section.isEmpty {
                        Text(section)
                            .font(.headline)
                            .padding(.top, 8)
                    } else {
                        Text(ingredientText(ingredient))
                    }
                }
            }
        }
    }

    func ingredientText(_ ingredient: IngredientEntry) -> String {
        let item = ingredient.item?.display ?? ""

        guard let quantity = ingredient.quantity else {
            return item
        }

        let scaling = ingredient.scaling ?? "linear"
        let displayedQuantity: Double

        if scaling == "linear" {
            displayedQuantity = quantity * scalingFactor
        } else {
            displayedQuantity = quantity
        }

        let quantityText = formatNumber(displayedQuantity)

        if let unit = ingredient.unit, !unit.isEmpty, unit != "each" {
            return "\(quantityText) \(unit) \(item)"
        } else {
            return "\(quantityText) \(item)"
        }
    }
}

struct StepsSection: View {
    let steps: [LocalizedText]

    var body: some View {
        SectionBlock(title: "Directions") {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .top, spacing: 10) {
                        Text("\(index + 1).")
                            .bold()
                        Text(step.display)
                    }
                }
            }
        }
    }
}

struct WinePairingsSection: View {
    let pairings: [WinePairing]

    var body: some View {
        SectionBlock(title: "Wine Pairings") {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(pairings) { pairing in
                    VStack(alignment: .leading, spacing: 4) {
                        if let wine = pairing.wine?.display, !wine.isEmpty {
                            Text(wine)
                                .font(.headline)
                        }

                        HStack {
                            if let style = pairing.style {
                                Text(style.capitalized)
                            }

                            if let region = pairing.region {
                                Text("· \(region)")
                            }
                        }
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                        if let notes = pairing.notes?.display, !notes.isEmpty {
                            Text(notes)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Photos

struct HeroPhotoView: View {
    let recipe: Recipe

    var heroPhoto: RecipePhoto? {
        recipe.photos?.first(where: { $0.role == "hero" }) ?? recipe.photos?.first
    }

    var body: some View {
        if let path = heroPhoto?.path,
           let uiImage = loadImageFromBundle(path: path) {
            VStack(alignment: .leading, spacing: 6) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                if let caption = heroPhoto?.caption?.display, !caption.isEmpty {
                    Text(caption)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

// MARK: - Badges

struct RecipeBadgeRow: View {
    let recipe: Recipe

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack {
                if let season = recipe.seasonality?.best_seasons?.first {
                    Badge(text: season.capitalized)
                }

                if let dietary = recipe.dietary {
                    ForEach(dietary.keys.sorted(), id: \.self) { key in
                        if dietary[key]?.status == "free" {
                            Badge(text: "\(key.replacingOccurrences(of: "_", with: " "))-free")
                        } else if dietary[key]?.status == "adaptable" {
                            Badge(text: "\(key.replacingOccurrences(of: "_", with: " ")) adaptable")
                        }
                    }
                }
            }
        }
    }
}

struct Badge: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(.thinMaterial)
            .clipShape(Capsule())
    }
}

// MARK: - Reusable section block

struct SectionBlock<Content: View>: View {
    let title: String
    let content: Content

    init(title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.title2)
                .bold()

            content
        }
    }
}

// MARK: - Loading helpers

func loadRecipes() -> [Recipe] {
//    guard let url = Bundle.main.url(forResource: "recipes", withExtension: "json") else {
//        print("Could not find recipes.json in app bundle.")
//        return []
//    }
//
//    do {
//        let data = try Data(contentsOf: url)
//        let decoder = JSONDecoder()
//        return try decoder.decode([Recipe].self, from: data)
//    } catch {
//        print("Error loading recipes.json: \(error)")
//        return []
//    }
    guard let url = Bundle.main.url(forResource: "recipes", withExtension: "json") else {
        print("Could not find recipes.json in bundle")
        return []
    }

    do {
        let data = try Data(contentsOf: url)
        print("recipes.json bytes:", data.count)

        let preview = String(data: data.prefix(500), encoding: .utf8) ?? "not utf8"
        print("recipes.json preview:", preview)

        let recipes = try JSONDecoder().decode([Recipe].self, from: data)
        print("Decoded recipes:", recipes.count)
        return recipes
    } catch {
        print("Failed to load/decode recipes.json:", error)
        return []
    }
}

func loadImageFromBundle(path: String) -> UIImage? {
    let nsPath = path as NSString
    let filename = nsPath.lastPathComponent
    let name = (filename as NSString).deletingPathExtension
    let ext = (filename as NSString).pathExtension

    return UIImage(named: name) ??
           UIImage(named: filename) ??
           UIImage(contentsOfFile: Bundle.main.path(forResource: name, ofType: ext) ?? "")
}

func formatNumber(_ value: Double) -> String {
    if value.rounded() == value {
        return String(Int(value))
    }

    if (value * 2).rounded() == value * 2 {
        return String(format: "%.1f", value)
    }

    return String(format: "%.2f", value)
}

#Preview {
    ContentView()
}
