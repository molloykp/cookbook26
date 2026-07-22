import SwiftUI
import UIKit

// MARK: - App language

enum AppLanguage: String, CaseIterable, Identifiable {
    case system
    case english
    case french

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .system: return tr("System Default", "Réglage du système")
        case .english: return "English"
        case .french: return "Français"
        }
    }

    var resolved: AppLanguage {
        guard self == .system else { return self }
        let preferred = Locale.preferredLanguages.first?.lowercased() ?? "en"
        return preferred.hasPrefix("fr") ? .french : .english
    }

    static var current: AppLanguage {
        let raw = UserDefaults.standard.string(forKey: "appLanguage") ?? AppLanguage.system.rawValue
        return (AppLanguage(rawValue: raw) ?? .system).resolved
    }
}

func tr(_ english: String, _ french: String) -> String {
    AppLanguage.current == .french ? french : english
}

// MARK: - Google Forms feedback configuration

/// Replace these values after you create the Google Form.
///
/// Suggested form fields:
/// - Recipe ID
/// - Recipe Title
/// - Your name
/// - Rating
/// - What should be changed?
/// - Notes / problems
///
/// To prefill recipe fields, open the Google Form, choose the three-dot menu,
/// choose "Get pre-filled link", fill in Recipe ID and Recipe Title, then copy
/// the entry numbers from the generated URL. They look like entry.123456789.
enum FeedbackFormConfig {
    static let formURLString = "https://docs.google.com/forms/d/e/1FAIpQLSfbSqY-SC4vfRKjVScW9HCWqySgvlM12lg_eW7CDRUc79z13Q/viewform"

    static let recipeIDEntryName: String? = "entry.449471621"
    static let recipeTitleEntryName: String? = "entry.771260303"
    static let servingsEntryName: String? = "entry.489548559"
    static let requestedChangesEntryName: String? = "entry.1841160371"

    static var isConfigured: Bool {
        !formURLString.contains("REPLACE_WITH_YOUR_FORM_ID")
    }

    static func feedbackURL(
        for recipe: Recipe,
        servings: Double? = nil,
        requestedChanges: String? = nil
    ) -> URL? {
        guard isConfigured, var components = URLComponents(string: formURLString) else {
            return nil
        }

        var queryItems = components.queryItems ?? []
        queryItems.append(URLQueryItem(name: "usp", value: "pp_url"))

        if let recipeIDEntryName {
            queryItems.append(URLQueryItem(name: recipeIDEntryName, value: recipe.id))
        }

        if let recipeTitleEntryName {
            queryItems.append(URLQueryItem(name: recipeTitleEntryName, value: recipe.title.display))
        }

        if let servingsEntryName, let servings {
            queryItems.append(URLQueryItem(name: servingsEntryName, value: formatNumber(servings)))
        }

        if let requestedChangesEntryName,
           let requestedChanges,
           !requestedChanges.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            queryItems.append(URLQueryItem(name: requestedChangesEntryName, value: requestedChanges))
        }

        components.queryItems = queryItems
        return components.url
    }
}

// MARK: - Localized text

struct LocalizedText: Codable, Hashable, Sendable {
    let en: String?
    let fr: String?

    var display: String {
        if AppLanguage.current == .french {
            return nonempty(fr) ?? nonempty(en) ?? ""
        }
        return nonempty(en) ?? nonempty(fr) ?? ""
    }

    var stableIngredientID: String {
        normalized(nonempty(en) ?? nonempty(fr) ?? "")
    }

    var allSearchableText: String {
        [en, fr].compactMap(nonempty).joined(separator: " ")
    }
}

func nonempty(_ value: String?) -> String? {
    guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else {
        return nil
    }
    return value
}

// MARK: - Models

struct Recipe: Identifiable, Codable, Hashable, Sendable {
    let id: String
    let chapter_id: String?
    let chapter_order: Int?
    let type: String?
    let title: LocalizedText
    let subtitle: LocalizedText?
    let base_servings: Double?
    let yield: LocalizedText?
    let time: RecipeTime?
    let timing: RecipeTime?
    let dietary: [String: DietaryInfo]?
    let seasonality: Seasonality?
    let features: [String]?
    let contains: [String]?
    let verified_free: [String]?
    let app_filters: AppFilters?
    let revision: RecipeRevision?
    let ingredients: [IngredientEntry]?
    let steps: [LocalizedText]?
    let notes: LocalizedText?
    let wine_pairings: [WinePairing]?
    let photos: [RecipePhoto]?
    let search_text: String?
    let ingredient_search_text: String?

    var bestSearchText: String {
        [
            title.allSearchableText,
            subtitle?.allSearchableText,
            search_text,
            ingredient_search_text,
            ingredients?.compactMap { $0.item?.allSearchableText }.joined(separator: " "),
            steps?.map(\.allSearchableText).joined(separator: " "),
            notes?.allSearchableText
        ]
        .compactMap { $0 }
        .joined(separator: " ")
    }

    var bestIngredientSearchText: String {
        if let ingredient_search_text, !ingredient_search_text.isEmpty {
            return ingredient_search_text
        }

        return ingredients?
            .compactMap { $0.item?.display }
            .joined(separator: " ") ?? ""
    }

    var normalizedIngredientNames: Set<String> {
        Set(
            (ingredients ?? [])
                .compactMap { $0.item?.stableIngredientID }
                .filter { !$0.isEmpty }
        )
    }

    var bestTime: RecipeTime? {
        time ?? timing
    }
}

struct Chapter: Identifiable, Codable, Hashable, Sendable {
    let id: String
    let order: Int?
    let title: LocalizedText
    let subtitle: LocalizedText?
    let intro: LocalizedText?
    let image: ChapterImage?
    let quote: ChapterQuote?

    enum CodingKeys: String, CodingKey {
        case id
        case order
        case sortOrder = "sort_order"
        case title
        case subtitle
        case intro
        case image
        case quote
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        order = try container.decodeIfPresent(Int.self, forKey: .order)
            ?? container.decodeIfPresent(Int.self, forKey: .sortOrder)
        title = try container.decode(LocalizedText.self, forKey: .title)
        subtitle = try container.decodeIfPresent(LocalizedText.self, forKey: .subtitle)
        intro = try container.decodeIfPresent(LocalizedText.self, forKey: .intro)
        image = try container.decodeIfPresent(ChapterImage.self, forKey: .image)
        quote = try container.decodeIfPresent(ChapterQuote.self, forKey: .quote)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encodeIfPresent(order, forKey: .sortOrder)
        try container.encode(title, forKey: .title)
        try container.encodeIfPresent(subtitle, forKey: .subtitle)
        try container.encodeIfPresent(intro, forKey: .intro)
        try container.encodeIfPresent(image, forKey: .image)
        try container.encodeIfPresent(quote, forKey: .quote)
    }
}

struct ChapterImage: Codable, Hashable, Sendable {
    let path: String?
    let alt: LocalizedText?

    enum CodingKeys: String, CodingKey {
        case path
        case alt
    }

    init(from decoder: Decoder) throws {
        if let legacyPath = try? decoder.singleValueContainer().decode(String.self) {
            path = legacyPath
            alt = nil
            return
        }

        let container = try decoder.container(keyedBy: CodingKeys.self)
        path = try container.decodeIfPresent(String.self, forKey: .path)
        alt = try container.decodeIfPresent(LocalizedText.self, forKey: .alt)
    }
}

struct ChapterQuote: Codable, Hashable, Sendable {
    let text: LocalizedText?
    let attribution: LocalizedText?
}

struct AppFilters: Codable, Hashable, Sendable {
    let features: [String]?
    let feature_badges: [String]?
    let contains: [String]?
    let inferred_contains: [String]?
    let avoidance_flags: [String]?
    let verified_free: [String]?
}

struct RecipeRevision: Codable, Hashable, Sendable {
    let created: String?
    let updated: String?
    let version: Int?
    let change_note: LocalizedText?
}

struct RecipeTime: Codable, Hashable, Sendable {
    let total: TimeAmount?
    let prep: TimeAmount?
    let cook: TimeAmount?
    let inactive: TimeAmount?
    let chill: TimeAmount?
    let rest: TimeAmount?
    let need_to_start: TimeAmount?
}

struct TimeAmount: Codable, Hashable, Sendable {
    let quantity: Double?
    let min_quantity: Double?
    let max_quantity: Double?
    let unit: String?
    let note: LocalizedText?

    enum CodingKeys: String, CodingKey {
        case quantity
        case min_quantity
        case max_quantity
        case unit
        case note
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        quantity = try container.decodeFlexibleDoubleIfPresent(forKey: .quantity)
        min_quantity = try container.decodeFlexibleDoubleIfPresent(forKey: .min_quantity)
        max_quantity = try container.decodeFlexibleDoubleIfPresent(forKey: .max_quantity)
        unit = try container.decodeIfPresent(String.self, forKey: .unit)
        note = try container.decodeIfPresent(LocalizedText.self, forKey: .note)
    }
}

struct DietaryInfo: Codable, Hashable, Sendable {
    let status: String?
    let adaptation: LocalizedText?
}

struct Seasonality: Codable, Hashable, Sendable {
    let availability: String?
    let best_seasons: [String]?
    let best_months: [Int]?
    let peak_ingredients: [String]?
    let notes: LocalizedText?
}

struct IngredientEntry: Identifiable, Codable, Hashable, Sendable {
    var id = UUID()

    let section: LocalizedText?
    let quantity: Double?
    let unit: String?
    let item: LocalizedText?
    let scaling: String?
    let notes: LocalizedText?
    let recipe_id: String?

    enum CodingKeys: String, CodingKey {
        case section
        case quantity
        case unit
        case item
        case scaling
        case notes
        case recipe_id
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        section = try container.decodeIfPresent(LocalizedText.self, forKey: .section)
        quantity = try container.decodeFlexibleDoubleIfPresent(forKey: .quantity)
        unit = try container.decodeIfPresent(String.self, forKey: .unit)
        item = try container.decodeIfPresent(LocalizedText.self, forKey: .item)
        scaling = try container.decodeIfPresent(String.self, forKey: .scaling)
        notes = try container.decodeIfPresent(LocalizedText.self, forKey: .notes)
        recipe_id = try container.decodeIfPresent(String.self, forKey: .recipe_id)
    }
}

struct WinePairing: Identifiable, Codable, Hashable, Sendable {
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

struct RecipePhoto: Identifiable, Codable, Hashable, Sendable {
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

// MARK: - App root

struct ContentView: View {
    @State private var recipes: [Recipe] = []
    @State private var chapters: [Chapter] = []
    @State private var hasStartedLoading = false
    @State private var isLoadingCookbook = true
    @State private var loadingErrorMessage: String?
    @StateObject private var reminderStore = ReminderStore()
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("appLanguage") private var appLanguageRaw = AppLanguage.system.rawValue

    var body: some View {
        ZStack {
            TabView {
                RecipeSearchView(recipes: recipes)
                    .tabItem {
                        Label(tr("Search", "Recherche"), systemImage: "magnifyingglass")
                    }

                ChapterListView(chapters: chapters, recipes: recipes)
                    .tabItem {
                        Label(tr("Chapters", "Chapitres"), systemImage: "book")
                    }

                FavoriteRecipesView(recipes: recipes)
                    .tabItem {
                        Label(tr("Favorites", "Favoris"), systemImage: "heart")
                    }

                ShoppingSettingsView(recipes: recipes, chapters: chapters)
                    .tabItem {
                        Label(tr("Settings", "Réglages"), systemImage: "gearshape")
                    }
            }
            .id(appLanguageRaw)

            if isLoadingCookbook || loadingErrorMessage != nil {
                CookbookLoadingView(
                    errorMessage: loadingErrorMessage,
                    retry: retryLoadingCookbook
                )
                .transition(.opacity)
                .zIndex(1)
            }
        }
        .environmentObject(reminderStore)
        .onAppear {
            startLoadingCookbookIfNeeded()
            reminderStore.refreshAuthorizationAndData()
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                reminderStore.refreshAuthorizationAndData()
            }
        }
    }

    @MainActor
    private func startLoadingCookbookIfNeeded() {
        guard !hasStartedLoading else { return }
        hasStartedLoading = true
        isLoadingCookbook = true
        loadingErrorMessage = nil

        Task { @MainActor in
            do {
                let cookbookData = try await loadCookbookData()
                recipes = cookbookData.recipes
                chapters = cookbookData.chapters

                withAnimation(.easeOut(duration: 0.25)) {
                    isLoadingCookbook = false
                }
            } catch {
                isLoadingCookbook = false
                loadingErrorMessage = error.localizedDescription
            }
        }
    }

    @MainActor
    private func retryLoadingCookbook() {
        hasStartedLoading = false
        startLoadingCookbookIfNeeded()
    }
}

struct CookbookLoadingView: View {
    let errorMessage: String?
    let retry: () -> Void

    private let backgroundColor = Color(red: 1.0, green: 0.97, blue: 0.89)
    private let accentColor = Color(red: 0.42, green: 0.16, blue: 0.36)

    var body: some View {
        ZStack {
            backgroundColor
                .ignoresSafeArea()

            VStack(spacing: 20) {
                Image("SplashLogo")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 190, height: 190)
                    .clipShape(RoundedRectangle(cornerRadius: 38, style: .continuous))
                    .shadow(color: .black.opacity(0.10), radius: 12, y: 6)

                Text(tr("Cookbook", "Livre de recettes"))
                    .font(.largeTitle)
                    .bold()
                    .foregroundStyle(accentColor)

                if let errorMessage {
                    Text(errorMessage)
                        .font(.callout)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 32)

                    Button(tr("Try Again", "Réessayer"), action: retry)
                        .buttonStyle(.borderedProminent)
                        .tint(accentColor)
                } else {
                    ProgressView()
                        .tint(accentColor)

                    Text(tr("Loading recipes…", "Chargement des recettes…"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityElement(children: .contain)
    }
}

struct ShoppingSettingsView: View {
    let recipes: [Recipe]
    let chapters: [Chapter]

    @EnvironmentObject private var reminderStore: ReminderStore
    @Environment(\.openURL) private var openURL
    @AppStorage("appLanguage") private var appLanguageRaw = AppLanguage.system.rawValue

    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text(tr("Language", "Langue"))) {
                    Picker(tr("App language", "Langue de l’app"), selection: $appLanguageRaw) {
                        ForEach(AppLanguage.allCases) { language in
                            Text(language.displayName).tag(language.rawValue)
                        }
                    }
                }

                Section(header: Text(tr("Apple Reminders", "Rappels Apple"))) {
                    if reminderStore.hasFullAccess {
                        Picker(tr("Shopping list", "Liste de courses"), selection: $reminderStore.selectedListIdentifier) {
                            ForEach(reminderStore.availableLists) { list in
                                Text(listLabel(list)).tag(list.id)
                            }
                        }

                        Button(tr("Refresh Reminders Lists", "Actualiser les listes de rappels")) {
                            reminderStore.refreshAuthorizationAndData()
                        }
                    } else {
                        Text(tr(
                            "Allow access to add recipe ingredients to an Apple Reminders list.",
                            "Autorisez l’accès pour ajouter les ingrédients des recettes à une liste de Rappels Apple."
                        ))
                            .foregroundStyle(.secondary)

                        if reminderStore.accessWasDenied {
                            Button(tr("Open iPhone Settings", "Ouvrir les réglages de l’iPhone")) {
                                if let url = URL(string: UIApplication.openSettingsURLString) {
                                    openURL(url)
                                }
                            }
                        } else {
                            Button(tr("Allow Reminders Access", "Autoriser l’accès aux rappels")) {
                                reminderStore.requestAccess()
                            }
                        }
                    }

                    if reminderStore.isWorking {
                        ProgressView()
                    }

                    if let message = reminderStore.feedbackMessage {
                        Text(message)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                Section(header: Text(tr("How ingredients are added", "Ajout des ingrédients"))) {
                    Text(tr(
                        "New reminders use “Ingredient — amount.” If an active reminder already exists, the new recipe amount is appended as “(+ amount).” Ingredients marked as on hand are skipped by Add Missing.",
                        "Les nouveaux rappels utilisent « Ingrédient — quantité ». Si un rappel actif existe déjà, la nouvelle quantité est ajoutée sous la forme « (+ quantité) ». Les ingrédients marqués comme disponibles sont ignorés par Ajouter les manquants."
                    ))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section {
                    NavigationLink {
                        AboutView(recipes: recipes, chapters: chapters)
                    } label: {
                        Label(tr("About", "À propos"), systemImage: "info.circle")
                    }
                } footer: {
                    Text("\(tr("Cookbook", "Livre de recettes")) \(appVersionDescription())")
                }
            }
            .navigationTitle(tr("Settings", "Réglages"))
        }
        .onAppear {
            reminderStore.refreshAuthorizationAndData()
        }
    }

    private func listLabel(_ list: ReminderListOption) -> String {
        let duplicateCount = reminderStore.availableLists.filter { $0.name == list.name }.count
        guard duplicateCount > 1, !list.sourceName.isEmpty else { return list.name }
        return "\(list.name) (\(list.sourceName))"
    }
}

struct AboutView: View {
    let recipes: [Recipe]
    let chapters: [Chapter]

    var latestRecipeUpdate: String? {
        recipes.compactMap { $0.revision?.updated }.max()
    }

    var body: some View {
        Form {
            Section {
                VStack(spacing: 12) {
                    Image("SplashLogo")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 96, height: 96)
                        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))

                    Text(tr("Cookbook", "Livre de recettes"))
                        .font(.title2)
                        .bold()

                    Text(appVersionDescription())
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }

            Section(tr("Cookbook Data", "Données du livre")) {
                LabeledContent(tr("Recipes", "Recettes"), value: "\(recipes.count)")
                LabeledContent(tr("Chapters", "Chapitres"), value: "\(chapters.count)")
                if let latestRecipeUpdate {
                    LabeledContent(tr("Latest recipe update", "Dernière mise à jour"), value: latestRecipeUpdate)
                }
            }

            Section(tr("Privacy", "Confidentialité")) {
                Text(tr(
                    "Recipe, favorite, pantry, and cooking-history data stay on this device. Reminders access is used only to read and update the shopping list you select.",
                    "Les recettes, favoris, ingrédients disponibles et l’historique de préparation restent sur cet appareil. L’accès aux rappels sert uniquement à lire et mettre à jour la liste de courses sélectionnée."
                ))
            }

            Section(tr("Feedback", "Commentaires")) {
                Text(tr(
                    "Open any recipe and choose Review recipe and ingredient amounts to send feedback.",
                    "Ouvrez une recette et choisissez Vérifier la recette et les quantités pour envoyer vos commentaires."
                ))
            }
        }
        .navigationTitle(tr("About", "À propos"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Search and filters

struct RecipeFilterState: Hashable {
    var searchText: String = ""
    var includeIngredients: Set<String> = []
    var requiredFeatures: Set<String> = []
    var avoidFlags: Set<String> = []
    var requireVerifiedFree: Set<String> = []
}

struct IngredientChoice: Identifiable, Hashable {
    let id: String
    let name: String
    let recipeCount: Int
}

struct RecipeSearchView: View {
    let recipes: [Recipe]

    @State private var filter = RecipeFilterState()
    @State private var showingFilters = false
    @AppStorage("myIngredientsJSON") private var myIngredientsJSON = "[]"
    @AppStorage("myIngredientsFilterEnabled") private var myIngredientsFilterEnabled = false

    var savedIngredients: [String] {
        decodeSavedIngredients(myIngredientsJSON)
    }

    var availableIngredients: [IngredientChoice] {
        ingredientChoices(from: recipes)
    }

    var availableIngredientIDs: Set<String> {
        Set(availableIngredients.map(\.id))
    }

    var validSavedIngredients: [String] {
        savedIngredients.filter { availableIngredientIDs.contains(normalized($0)) }
    }

    var unavailableSavedIngredients: [String] {
        savedIngredients.filter { !availableIngredientIDs.contains(normalized($0)) }
    }

    var hasActiveIngredientFilter: Bool {
        myIngredientsFilterEnabled && !validSavedIngredients.isEmpty
    }

    var effectiveFilter: RecipeFilterState {
        var result = filter
        if hasActiveIngredientFilter {
            result.includeIngredients = Set(validSavedIngredients.map(normalized))
        }
        return result
    }

    var matchingRecipes: [Recipe] {
        filteredRecipes(recipes: recipes, filter: effectiveFilter)
    }

    var activeFilterCount: Int {
        filter.requiredFeatures.count
            + filter.avoidFlags.count
            + filter.requireVerifiedFree.count
            + (hasActiveIngredientFilter ? 1 : 0)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        Text(tr(
                            "\(matchingRecipes.count) recipe\(matchingRecipes.count == 1 ? "" : "s")",
                            "\(matchingRecipes.count) recette\(matchingRecipes.count == 1 ? "" : "s")"
                        ))
                        .font(.headline)

                        Spacer()

                        if activeFilterCount > 0 {
                            Label(
                                tr("Filters active", "Filtres actifs"),
                                systemImage: "line.3.horizontal.decrease.circle.fill"
                            )
                            .font(.caption)
                            .foregroundStyle(.green)
                        }
                    }

                    if matchingRecipes.isEmpty {
                        ContentUnavailableView(
                            tr("No matching recipes", "Aucune recette correspondante"),
                            systemImage: "fork.knife",
                            description: Text(tr(
                                "Try changing your search or removing a filter.",
                                "Essayez de modifier votre recherche ou de supprimer un filtre."
                            ))
                        )
                    } else {
                        ForEach(matchingRecipes) { recipe in
                            NavigationLink {
                                RecipeDetailView(recipe: recipe)
                            } label: {
                                RecipeRow(recipe: recipe)
                            }
                        }
                    }
                }
            }
            .navigationTitle(tr("Cookbook", "Livre de recettes"))
            .searchable(
                text: $filter.searchText,
                placement: .toolbar,
                prompt: tr("Search recipes", "Rechercher des recettes")
            )
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showingFilters = true
                    } label: {
                        Label(
                            activeFilterCount == 0
                                ? tr("Filters", "Filtres")
                                : tr("Filters \(activeFilterCount)", "Filtres \(activeFilterCount)"),
                            systemImage: activeFilterCount == 0
                                ? "line.3.horizontal.decrease.circle"
                                : "line.3.horizontal.decrease.circle.fill"
                        )
                    }
                    .tint(activeFilterCount == 0 ? Color.accentColor : Color.green)
                }
            }
        }
        .sheet(isPresented: $showingFilters) {
            RecipeFiltersView(
                filter: $filter,
                availableIngredients: availableIngredients
            )
        }
    }
}

struct RecipeFiltersView: View {
    @Binding var filter: RecipeFilterState
    let availableIngredients: [IngredientChoice]

    @Environment(\.dismiss) private var dismiss
    @State private var showingMyIngredients = false
    @State private var confirmingClearIngredients = false
    @AppStorage("myIngredientsJSON") private var myIngredientsJSON = "[]"
    @AppStorage("myIngredientsFilterEnabled") private var myIngredientsFilterEnabled = false

    var savedIngredients: [String] { decodeSavedIngredients(myIngredientsJSON) }
    var availableIngredientIDs: Set<String> { Set(availableIngredients.map(\.id)) }
    var validSavedIngredients: [String] {
        savedIngredients.filter { availableIngredientIDs.contains(normalized($0)) }
    }
    var unavailableSavedIngredients: [String] {
        savedIngredients.filter { !availableIngredientIDs.contains(normalized($0)) }
    }
    var hasActiveIngredientFilter: Bool {
        myIngredientsFilterEnabled && !validSavedIngredients.isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text(tr("My Ingredients", "Mes ingrédients"))) {
                    myIngredientsStatus
                        .listRowBackground(
                            hasActiveIngredientFilter ? Color.green.opacity(0.16) : Color.clear
                        )
                }

                Section(tr("Quick Filters", "Filtres rapides")) {
                    ChipToggleGrid(options: [
                        FilterOption(tr("Slow Cooker", "Mijoteuse"), "slow_cooker"),
                        FilterOption(tr("Make Ahead", "À préparer à l’avance"), "make_ahead"),
                        FilterOption(tr("Good for the Week", "Pour la semaine"), "weekly_fridge"),
                        FilterOption(tr("Freezer Friendly", "Se congèle bien"), "freezer_friendly"),
                        FilterOption(tr("Weeknight", "Soir de semaine"), "weeknight"),
                        FilterOption(tr("Entertaining", "Pour recevoir"), "entertaining")
                    ], selectedValues: $filter.requiredFeatures)
                }

                Section(tr("Avoid", "Éviter")) {
                    ChipToggleGrid(options: [
                        FilterOption(tr("Beef", "Bœuf"), "beef"),
                        FilterOption(tr("Pork", "Porc"), "pork"),
                        FilterOption(tr("Poultry", "Volaille"), "poultry"),
                        FilterOption(tr("Seafood", "Fruits de mer"), "seafood"),
                        FilterOption(tr("Dairy", "Produits laitiers"), "dairy"),
                        FilterOption(tr("Gluten", "Gluten"), "gluten"),
                        FilterOption(tr("Alcohol", "Alcool"), "alcohol"),
                        FilterOption(tr("Nuts", "Fruits à coque"), "nuts")
                    ], selectedValues: $filter.avoidFlags)
                }

                Section(tr("Strict Verified-Free Filters", "Filtres stricts sans allergène vérifié")) {
                    ChipToggleGrid(options: [
                        FilterOption(tr("Beef-free", "Sans bœuf"), "beef"),
                        FilterOption(tr("Pork-free", "Sans porc"), "pork"),
                        FilterOption(tr("Gluten-free", "Sans gluten"), "gluten"),
                        FilterOption(tr("Dairy-free", "Sans produits laitiers"), "dairy"),
                        FilterOption(tr("Nut-free", "Sans fruits à coque"), "nuts")
                    ], selectedValues: $filter.requireVerifiedFree)
                }

                Section {
                    Button(tr("Clear Recipe Filters", "Effacer les filtres"), role: .destructive) {
                        let searchText = filter.searchText
                        filter = RecipeFilterState()
                        filter.searchText = searchText
                        myIngredientsFilterEnabled = false
                    }
                }
            }
            .navigationTitle(tr("Filters", "Filtres"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Done", "Terminé")) { dismiss() }
                }
            }
        }
        .sheet(isPresented: $showingMyIngredients) {
            MyIngredientsView(availableIngredients: availableIngredients)
        }
        .confirmationDialog(
            tr("Clear all saved ingredients?", "Effacer tous les ingrédients enregistrés ?"),
            isPresented: $confirmingClearIngredients,
            titleVisibility: .visible
        ) {
            Button(tr("Clear My Ingredients", "Effacer mes ingrédients"), role: .destructive) {
                myIngredientsJSON = encodeSavedIngredients([])
                myIngredientsFilterEnabled = false
            }
            Button(tr("Cancel", "Annuler"), role: .cancel) {}
        } message: {
            Text(tr(
                "This removes the saved ingredient list. It cannot be undone.",
                "Cette action supprime la liste enregistrée et ne peut pas être annulée."
            ))
        }
    }

    @ViewBuilder
    private var myIngredientsStatus: some View {
        if savedIngredients.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(tr(
                    "Save ingredients you commonly have available. Recipes will mark them as on hand.",
                    "Enregistrez les ingrédients que vous avez habituellement. Ils seront signalés comme disponibles dans les recettes."
                ))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Button {
                    showingMyIngredients = true
                } label: {
                    Label(tr("Set Up My Ingredients", "Configurer mes ingrédients"), systemImage: "carrot")
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 12) {
                Label(
                    hasActiveIngredientFilter
                        ? tr("Pantry filter active", "Filtre du garde-manger actif")
                        : tr("Pantry filter bypassed", "Filtre du garde-manger désactivé"),
                    systemImage: hasActiveIngredientFilter
                        ? "checkmark.circle.fill"
                        : "pause.circle.fill"
                )
                .font(.headline)
                .foregroundStyle(hasActiveIngredientFilter ? .green : .orange)

                Text(
                    hasActiveIngredientFilter
                        ? tr(
                            "Recipes must contain all \(validSavedIngredients.count) selected ingredients.",
                            "Les recettes doivent contenir les \(validSavedIngredients.count) ingrédients sélectionnés."
                        )
                        : tr(
                            "\(validSavedIngredients.count) ingredients are marked as on hand but are not filtering recipes.",
                            "\(validSavedIngredients.count) ingrédients sont disponibles mais ne filtrent pas les recettes."
                        )
                )
                .font(.subheadline)

                if !unavailableSavedIngredients.isEmpty {
                    Label(
                        tr(
                            "\(unavailableSavedIngredients.count) saved ingredient entries need review.",
                            "\(unavailableSavedIngredients.count) ingrédients enregistrés doivent être vérifiés."
                        ),
                        systemImage: "exclamationmark.triangle.fill"
                    )
                    .font(.footnote)
                    .foregroundStyle(.orange)
                }

                HStack {
                    Button(tr("Manage", "Gérer")) {
                        showingMyIngredients = true
                    }

                    Button(myIngredientsFilterEnabled ? tr("Bypass", "Désactiver") : tr("Enable Filter", "Activer le filtre")) {
                        myIngredientsFilterEnabled.toggle()
                    }
                    .disabled(validSavedIngredients.isEmpty)

                    Button(tr("Clear", "Effacer"), role: .destructive) {
                        confirmingClearIngredients = true
                    }
                }
                .buttonStyle(.borderless)
            }
            .padding(.vertical, 4)
        }
    }
}

struct MyIngredientsView: View {
    let availableIngredients: [IngredientChoice]

    @Environment(\.dismiss) private var dismiss
    @AppStorage("myIngredientsJSON") private var myIngredientsJSON = "[]"
    @AppStorage("myIngredientsFilterEnabled") private var myIngredientsFilterEnabled = false
    @State private var searchText = ""

    var savedIngredients: [String] {
        decodeSavedIngredients(myIngredientsJSON)
    }

    var savedIngredientIDs: Set<String> {
        Set(savedIngredients.map(normalized))
    }

    var availableIngredientIDs: Set<String> {
        Set(availableIngredients.map(\.id))
    }

    var selectedIngredients: [IngredientChoice] {
        availableIngredients.filter { savedIngredientIDs.contains($0.id) }
    }

    var unavailableSavedIngredients: [String] {
        savedIngredients.filter { !availableIngredientIDs.contains(normalized($0)) }
    }

    var filteredAvailableIngredients: [IngredientChoice] {
        let query = normalized(searchText)
        guard !query.isEmpty else { return availableIngredients }
        return availableIngredients.filter { normalized($0.name).contains(query) }
    }

    var body: some View {
        NavigationStack {
            List {
                if !selectedIngredients.isEmpty {
                    Section(
                        header: Text(tr("Selected", "Sélectionnés")),
                        footer: Text(tr(
                            "Tap a selected ingredient to remove it.",
                            "Touchez un ingrédient sélectionné pour le retirer."
                        ))
                    ) {
                        ForEach(selectedIngredients) { ingredient in
                            Button {
                                toggleIngredient(ingredient)
                            } label: {
                                Label(ingredient.name, systemImage: "checkmark.circle.fill")
                                    .foregroundStyle(Color.primary, Color.green)
                            }
                        }
                    }
                }

                if !unavailableSavedIngredients.isEmpty {
                    Section(
                        header: Text(tr("Needs Review", "À vérifier")),
                        footer: Text(tr(
                            "These older entries do not exactly match an ingredient currently used by a recipe. Remove them, then select the intended recipe ingredient below.",
                            "Ces anciennes entrées ne correspondent pas exactement à un ingrédient actuel. Supprimez-les, puis sélectionnez l’ingrédient voulu ci-dessous."
                        ))
                    ) {
                        ForEach(unavailableSavedIngredients, id: \.self) { ingredient in
                            Label(ingredient, systemImage: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                        }
                        .onDelete(perform: deleteUnavailableIngredients)
                    }
                }

                Section(
                    header: Text(tr("Ingredients Used in Recipes", "Ingrédients utilisés dans les recettes")),
                    footer: Text(tr(
                        "This list comes directly from the recipes. Exact names are used, so “chicken breast” and “chicken stock” are different ingredients.",
                        "Cette liste provient directement des recettes. Les noms exacts sont utilisés : « blanc de poulet » et « fond de poulet » sont donc des ingrédients différents."
                    ))
                ) {
                    if filteredAvailableIngredients.isEmpty {
                        ContentUnavailableView(
                            tr("No ingredients found", "Aucun ingrédient trouvé"),
                            systemImage: "magnifyingglass",
                            description: Text(tr(
                                "No recipe ingredient matches “\(searchText)”.",
                                "Aucun ingrédient ne correspond à « \(searchText) »."
                            ))
                        )
                    } else {
                        ForEach(filteredAvailableIngredients) { ingredient in
                            Button {
                                toggleIngredient(ingredient)
                            } label: {
                                HStack {
                                    Image(systemName: savedIngredientIDs.contains(ingredient.id) ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(savedIngredientIDs.contains(ingredient.id) ? Color.green : Color.secondary)

                                    Text(ingredient.name)
                                        .foregroundStyle(.primary)

                                    Spacer()

                                    Text("\(ingredient.recipeCount)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .accessibilityLabel(tr(
                                            "Used in \(ingredient.recipeCount) recipes",
                                            "Utilisé dans \(ingredient.recipeCount) recettes"
                                        ))
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle(tr("My Ingredients", "Mes ingrédients"))
            .searchable(
                text: $searchText,
                placement: .toolbar,
                prompt: tr("Search recipe ingredients", "Rechercher des ingrédients")
            )
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if !savedIngredients.isEmpty {
                        Button(tr("Clear", "Effacer"), role: .destructive) {
                            myIngredientsJSON = encodeSavedIngredients([])
                            myIngredientsFilterEnabled = false
                        }
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Done", "Terminé")) {
                        dismiss()
                    }
                }
            }
        }
    }

    private func toggleIngredient(_ choice: IngredientChoice) {
        var ingredients = savedIngredients
        if savedIngredientIDs.contains(choice.id) {
            ingredients.removeAll { normalized($0) == choice.id }
        } else {
            ingredients.append(choice.id)
        }

        myIngredientsJSON = encodeSavedIngredients(ingredients)
        let hasValidSelection = ingredients.contains {
            availableIngredientIDs.contains(normalized($0))
        }
        myIngredientsFilterEnabled = hasValidSelection
    }

    private func deleteUnavailableIngredients(at offsets: IndexSet) {
        var ingredients = savedIngredients
        let valuesToRemove = Set(offsets.map { unavailableSavedIngredients[$0] })
        ingredients.removeAll { valuesToRemove.contains($0) }
        myIngredientsJSON = encodeSavedIngredients(ingredients)

        if !ingredients.contains(where: { availableIngredientIDs.contains(normalized($0)) }) {
            myIngredientsFilterEnabled = false
        }
    }
}

func ingredientChoices(from recipes: [Recipe]) -> [IngredientChoice] {
    var choices: [String: (name: String, recipeIDs: Set<String>)] = [:]

    for recipe in recipes {
        for ingredient in recipe.ingredients ?? [] {
            guard let item = ingredient.item else { continue }
            let name = item.display.trimmingCharacters(in: .whitespacesAndNewlines)
            let id = item.stableIngredientID
            guard !id.isEmpty else { continue }

            var choice = choices[id] ?? (name: name, recipeIDs: [])
            choice.recipeIDs.insert(recipe.id)
            choices[id] = choice
        }
    }

    return choices.map { id, choice in
        IngredientChoice(id: id, name: choice.name, recipeCount: choice.recipeIDs.count)
    }
    .sorted { lhs, rhs in
        lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
    }
}

func decodeSavedIngredients(_ raw: String) -> [String] {
    guard let data = raw.data(using: .utf8),
          let values = try? JSONDecoder().decode([String].self, from: data) else {
        return []
    }

    return values
        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty }
        .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
}

func encodeSavedIngredients(_ ingredients: [String]) -> String {
    let uniqueIngredients = Dictionary(
        ingredients.map { (normalized($0), $0.trimmingCharacters(in: .whitespacesAndNewlines)) },
        uniquingKeysWith: { first, _ in first }
    )
    .values
    .filter { !$0.isEmpty }
    .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }

    guard let data = try? JSONEncoder().encode(uniqueIngredients),
          let encoded = String(data: data, encoding: .utf8) else {
        return "[]"
    }
    return encoded
}

struct FilterOption: Identifiable, Hashable {
    let id: String
    let title: String

    init(_ title: String, _ id: String) {
        self.title = title
        self.id = id
    }
}

struct ChipToggleGrid: View {
    let options: [FilterOption]
    @Binding var selectedValues: Set<String>

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 135), spacing: 8)], spacing: 8) {
            ForEach(options) { option in
                Button {
                    toggle(option.id)
                } label: {
                    HStack {
                        Image(systemName: selectedValues.contains(option.id) ? "checkmark.circle.fill" : "circle")
                        Text(option.title)
                        Spacer(minLength: 0)
                    }
                    .font(.subheadline)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(selectedValues.contains(option.id) ? Color.accentColor.opacity(0.18) : Color.secondary.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 4)
    }

    func toggle(_ value: String) {
        if selectedValues.contains(value) {
            selectedValues.remove(value)
        } else {
            selectedValues.insert(value)
        }
    }
}

struct WrappingChipRow: View {
    let values: [String]
    let onRemove: (String) -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 8)], spacing: 8) {
            ForEach(values, id: \.self) { value in
                Button {
                    onRemove(value)
                } label: {
                    HStack(spacing: 6) {
                        Text(value)
                        Image(systemName: "xmark.circle.fill")
                    }
                    .font(.subheadline)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity)
                    .background(Color.accentColor.opacity(0.15))
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 4)
    }
}

func filteredRecipes(recipes: [Recipe], filter: RecipeFilterState) -> [Recipe] {
    recipes.filter { recipe in
        let queryTerms = parseIngredientTerms(filter.searchText)
        if !queryTerms.isEmpty {
            let haystack = normalized(recipe.bestSearchText)
            if !queryTerms.allSatisfy({ haystack.contains($0) }) {
                return false
            }
        }

        if !filter.includeIngredients.isEmpty {
            if !filter.includeIngredients.isSubset(of: recipe.normalizedIngredientNames) {
                return false
            }
        }

        let features = Set(recipe.app_filters?.features ?? recipe.features ?? [])
        if !filter.requiredFeatures.isSubset(of: features) {
            return false
        }

        let avoidanceFlags = Set(recipe.app_filters?.avoidance_flags ?? [])
        if !filter.avoidFlags.isDisjoint(with: avoidanceFlags) {
            return false
        }

        let verifiedFree = Set(recipe.app_filters?.verified_free ?? recipe.verified_free ?? [])
        if !filter.requireVerifiedFree.isSubset(of: verifiedFree) {
            return false
        }

        return true
    }
    .sorted { lhs, rhs in
        lhs.title.display.localizedCaseInsensitiveCompare(rhs.title.display) == .orderedAscending
    }
}

func parseIngredientTerms(_ text: String) -> Set<String> {
    let separators = CharacterSet(charactersIn: ",;\n")
    return Set(text
        .components(separatedBy: separators)
        .flatMap { chunk in chunk.split(separator: " ").map(String.init) }
        .map { normalized($0) }
        .filter { !$0.isEmpty })
}

func normalized(_ text: String) -> String {
    text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
        .lowercased()
        .trimmingCharacters(in: .whitespacesAndNewlines)
}

// MARK: - Chapters

struct ChapterListView: View {
    let chapters: [Chapter]
    let recipes: [Recipe]

    var sortedChapters: [Chapter] {
        chapters.sorted { lhs, rhs in
            (lhs.order ?? Int.max, lhs.title.display) < (rhs.order ?? Int.max, rhs.title.display)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if sortedChapters.isEmpty {
                    ForEach(derivedChapterIDs(), id: \.self) { chapterID in
                        NavigationLink {
                            RecipeListView(title: displayChapterID(chapterID), recipes: recipesForChapter(chapterID))
                        } label: {
                            ChapterRow(title: displayChapterID(chapterID), count: recipesForChapter(chapterID).count)
                        }
                    }
                } else {
                    ForEach(sortedChapters) { chapter in
                        NavigationLink {
                            RecipeListView(title: chapter.title.display, recipes: recipesForChapter(chapter.id))
                        } label: {
                            ChapterRow(title: chapter.title.display, count: recipesForChapter(chapter.id).count)
                        }
                    }
                }
            }
            .navigationTitle(tr("Chapters", "Chapitres"))
        }
    }

    func derivedChapterIDs() -> [String] {
        Array(Set(recipes.compactMap { $0.chapter_id })).sorted()
    }

    func recipesForChapter(_ chapterID: String) -> [Recipe] {
        recipes
            .filter { $0.chapter_id == chapterID }
            .sorted { lhs, rhs in
                (lhs.chapter_order ?? Int.max, lhs.title.display) < (rhs.chapter_order ?? Int.max, rhs.title.display)
            }
    }
}

struct ChapterRow: View {
    let title: String
    let count: Int

    var body: some View {
        HStack {
            Text(title)
                .font(.headline)
            Spacer()
            Text("\(count)")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}

struct RecipeListView: View {
    let title: String
    let recipes: [Recipe]

    var body: some View {
        List(recipes) { recipe in
            NavigationLink {
                RecipeDetailView(recipe: recipe)
            } label: {
                RecipeRow(recipe: recipe)
            }
        }
        .navigationTitle(title)
    }
}

// MARK: - Favorites

struct FavoriteRecipesView: View {
    let recipes: [Recipe]
    @AppStorage("favoriteRecipeIDs") private var favoriteRecipeIDsRaw: String = ""

    var favoriteRecipes: [Recipe] {
        let ids = favoriteIDs(from: favoriteRecipeIDsRaw)
        return recipes
            .filter { ids.contains($0.id) }
            .sorted { lhs, rhs in
                lhs.title.display.localizedCaseInsensitiveCompare(rhs.title.display) == .orderedAscending
            }
    }

    var body: some View {
        NavigationStack {
            List {
                if favoriteRecipes.isEmpty {
                    ContentUnavailableView(
                        tr("No favorites yet", "Aucun favori"),
                        systemImage: "heart",
                        description: Text(tr(
                            "Tap the heart on a recipe to save it here.",
                            "Touchez le cœur d’une recette pour l’enregistrer ici."
                        ))
                    )
                } else {
                    ForEach(favoriteRecipes) { recipe in
                        NavigationLink {
                            RecipeDetailView(recipe: recipe)
                        } label: {
                            RecipeRow(recipe: recipe)
                        }
                    }
                }
            }
            .navigationTitle(tr("Favorites", "Favoris"))
        }
    }
}

struct FavoriteButton: View {
    let recipeID: String
    @AppStorage("favoriteRecipeIDs") private var favoriteRecipeIDsRaw: String = ""

    var isFavorite: Bool {
        favoriteIDs(from: favoriteRecipeIDsRaw).contains(recipeID)
    }

    var body: some View {
        Button {
            var ids = favoriteIDs(from: favoriteRecipeIDsRaw)
            if ids.contains(recipeID) {
                ids.remove(recipeID)
            } else {
                ids.insert(recipeID)
            }
            favoriteRecipeIDsRaw = serializeFavoriteIDs(ids)
        } label: {
            Label(
                isFavorite ? tr("Remove Favorite", "Retirer des favoris") : tr("Favorite", "Favori"),
                systemImage: isFavorite ? "heart.fill" : "heart"
            )
        }
    }
}

func favoriteIDs(from raw: String) -> Set<String> {
    Set(raw.split(separator: "|").map(String.init).filter { !$0.isEmpty })
}

func serializeFavoriteIDs(_ ids: Set<String>) -> String {
    ids.sorted().joined(separator: "|")
}

func madeHistory(from raw: String) -> [String: [Date]] {
    guard let data = raw.data(using: .utf8),
          let history = try? JSONDecoder().decode([String: [Date]].self, from: data) else {
        return [:]
    }
    return history
}

func serializeMadeHistory(_ history: [String: [Date]]) -> String {
    guard let data = try? JSONEncoder().encode(history),
          let raw = String(data: data, encoding: .utf8) else {
        return "{}"
    }
    return raw
}

func shortDate(_ date: Date) -> String {
    let formatter = DateFormatter()
    formatter.locale = AppLanguage.current == .french
        ? Locale(identifier: "fr_FR")
        : Locale(identifier: "en_US")
    formatter.dateStyle = .medium
    formatter.timeStyle = .none
    return formatter.string(from: date)
}

struct RecipeHistorySection: View {
    let recipeID: String
    @AppStorage("recipeMadeHistoryJSON") private var madeHistoryJSON = "{}"

    var dates: [Date] {
        (madeHistory(from: madeHistoryJSON)[recipeID] ?? []).sorted(by: >)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(tr("Cooking History", "Historique de préparation"))
                .font(.title2)
                .bold()

            if let lastMade = dates.first {
                Text(tr("Last made: \(shortDate(lastMade))", "Dernière préparation : \(shortDate(lastMade))"))
                    .foregroundStyle(.secondary)
            } else {
                Text(tr("Not marked as made yet.", "Pas encore indiquée comme préparée."))
                    .foregroundStyle(.secondary)
            }

            HStack {
                Button {
                    markMadeToday()
                } label: {
                    Label(tr("Made Today", "Préparée aujourd’hui"), systemImage: "checkmark.seal.fill")
                }
                .buttonStyle(.borderedProminent)

                if !dates.isEmpty {
                    Button(tr("Undo Latest", "Annuler la dernière"), role: .destructive) {
                        removeLatest()
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
    }

    private func markMadeToday() {
        var history = madeHistory(from: madeHistoryJSON)
        history[recipeID, default: []].append(Date())
        madeHistoryJSON = serializeMadeHistory(history)
    }

    private func removeLatest() {
        var history = madeHistory(from: madeHistoryJSON)
        guard var recipeDates = history[recipeID], !recipeDates.isEmpty else { return }
        if let latestDate = recipeDates.max(),
           let latestIndex = recipeDates.firstIndex(of: latestDate) {
            recipeDates.remove(at: latestIndex)
        }
        if recipeDates.isEmpty {
            history.removeValue(forKey: recipeID)
        } else {
            history[recipeID] = recipeDates
        }
        madeHistoryJSON = serializeMadeHistory(history)
    }
}

// MARK: - Recipe detail

struct RecipeDetailView: View {
    let recipe: Recipe

    @State private var selectedServings: Double
    @EnvironmentObject private var reminderStore: ReminderStore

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
                VStack(alignment: .leading, spacing: 6) {
                    Text(recipe.title.display)
                        .font(.largeTitle)
                        .bold()

                    if let subtitle = recipe.subtitle?.display, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.title3)
                            .foregroundStyle(.secondary)
                    }

                    if let yield = recipe.yield?.display, !yield.isEmpty {
                        Text(yield)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                RecipePhotosButton(recipe: recipe)
                RecipeBadgeRow(recipe: recipe)

                if let baseServings = recipe.base_servings {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(tr("Servings", "Portions"))
                            .font(.title2)
                            .bold()

                        Stepper(
                            tr(
                                "\(Int(selectedServings)) servings",
                                "\(Int(selectedServings)) portions"
                            ),
                            value: $selectedServings,
                            in: 1...24,
                            step: 1
                        )

                        Text(tr(
                            "Base recipe: \(Int(baseServings)) servings",
                            "Recette de base : \(Int(baseServings)) portions"
                        ))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if let time = recipe.bestTime {
                    TimeSection(time: time)
                }

                if let ingredients = recipe.ingredients, !ingredients.isEmpty {
                    IngredientsSection(ingredients: ingredients, scalingFactor: scalingFactor)
                }

                if let steps = recipe.steps, !steps.isEmpty {
                    StepsSection(steps: steps)
                }

                if let notes = recipe.notes?.display, !notes.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(tr("Notes", "Notes"))
                            .font(.title2)
                            .bold()
                        Text(notes)
                    }
                }

                if let pairings = recipe.wine_pairings, !pairings.isEmpty {
                    WinePairingsSection(pairings: pairings)
                }

                RecipeHistorySection(recipeID: recipe.id)

                FeedbackSection(
                    recipe: recipe,
                    scalingFactor: scalingFactor,
                    selectedServings: selectedServings
                )
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle(recipe.title.display)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            RecipeShareButton(
                recipe: recipe,
                selectedServings: selectedServings,
                scalingFactor: scalingFactor
            )
            FavoriteButton(recipeID: recipe.id)
        }
        .onAppear {
            reminderStore.refreshAuthorizationAndData()
        }
    }
}

struct RecipeRow: View {
    let recipe: Recipe
    @AppStorage("favoriteRecipeIDs") private var favoriteRecipeIDsRaw: String = ""
    @AppStorage("myIngredientsJSON") private var myIngredientsJSON = "[]"
    @AppStorage("recipeMadeHistoryJSON") private var madeHistoryJSON = "{}"

    var isFavorite: Bool {
        favoriteIDs(from: favoriteRecipeIDsRaw).contains(recipe.id)
    }

    var pantryMatch: (onHand: Int, total: Int) {
        let pantryIDs = Set(decodeSavedIngredients(myIngredientsJSON).map(normalized))
        let recipeIDs = recipe.normalizedIngredientNames
        return (recipeIDs.intersection(pantryIDs).count, recipeIDs.count)
    }

    var lastMade: Date? {
        madeHistory(from: madeHistoryJSON)[recipe.id]?.max()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(recipe.title.display)
                    .font(.headline)

                if isFavorite {
                    Image(systemName: "heart.fill")
                        .foregroundStyle(.red)
                        .font(.caption)
                }
            }

            if let yield = recipe.yield?.display, !yield.isEmpty {
                Text(yield)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 12) {
                if pantryMatch.onHand > 0 {
                    Label(
                        tr(
                            "\(pantryMatch.onHand) of \(pantryMatch.total) on hand",
                            "\(pantryMatch.onHand) sur \(pantryMatch.total) disponibles"
                        ),
                        systemImage: "house.circle.fill"
                    )
                    .foregroundStyle(.green)
                }

                if let lastMade {
                    Label(
                        tr("Last made \(shortDate(lastMade))", "Préparée le \(shortDate(lastMade))"),
                        systemImage: "clock.arrow.circlepath"
                    )
                    .foregroundStyle(.secondary)
                }
            }
            .font(.caption)

            RecipeBadgeRow(recipe: recipe)
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Recipe sections

struct TimeSection: View {
    let time: RecipeTime

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(tr("Time", "Temps"))
                .font(.title2)
                .bold()

            VStack(alignment: .leading, spacing: 4) {
                timeLine(tr("Total", "Total"), time.total)
                timeLine(tr("Prep", "Préparation"), time.prep)
                timeLine(tr("Cook", "Cuisson"), time.cook)
                timeLine(tr("Inactive", "Inactif"), time.inactive)
                timeLine(tr("Chill", "Réfrigération"), time.chill)
                timeLine(tr("Rest", "Repos"), time.rest)
                timeLine(tr("Start", "Commencer"), time.need_to_start)
            }
        }
    }

    @ViewBuilder
    func timeLine(_ label: String, _ amount: TimeAmount?) -> some View {
        if let text = formatTimeAmount(amount) {
            Text("\(label): \(text)")
        }
    }
}

struct IngredientsSection: View {
    let ingredients: [IngredientEntry]
    let scalingFactor: Double
    @EnvironmentObject private var reminderStore: ReminderStore
    @AppStorage("myIngredientsJSON") private var myIngredientsJSON = "[]"

    var pantryIngredientIDs: Set<String> {
        Set(decodeSavedIngredients(myIngredientsJSON).map(normalized))
    }

    var shoppingIngredients: [ShoppingIngredient] {
        ingredients.compactMap(shoppingIngredient)
    }

    var missingShoppingIngredients: [ShoppingIngredient] {
        ingredients.compactMap { ingredient in
            guard !isOnHand(ingredient) else { return nil }
            return shoppingIngredient(ingredient)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(tr("Ingredients", "Ingrédients"))
                    .font(.title2)
                    .bold()

                Spacer()

                Button {
                    reminderStore.addIngredients(missingShoppingIngredients)
                } label: {
                    Label(
                        tr(
                            "Add missing to \(reminderStore.selectedListName)",
                            "Ajouter les manquants à \(reminderStore.selectedListName)"
                        ),
                        systemImage: "cart.badge.plus"
                    )
                }
                .buttonStyle(.borderedProminent)
                .disabled(missingShoppingIngredients.isEmpty || reminderStore.isWorking)
            }

            let onHandCount = ingredients.filter(isOnHand).count
            if onHandCount > 0 {
                Label(
                    tr(
                        "\(onHandCount) ingredient\(onHandCount == 1 ? "" : "s") marked as on hand",
                        "\(onHandCount) ingrédient\(onHandCount == 1 ? "" : "s") disponible\(onHandCount == 1 ? "" : "s")"
                    ),
                    systemImage: "house.circle.fill"
                )
                .font(.caption)
                .foregroundStyle(.green)
            }

            if reminderStore.hasFullAccess, !shoppingIngredients.isEmpty {
                let listedCount = shoppingIngredients.filter {
                    reminderStore.isIngredientListed($0)
                }.count
                Text(tr(
                    "\(listedCount) of \(shoppingIngredients.count) already in \(reminderStore.selectedListName)",
                    "\(listedCount) sur \(shoppingIngredients.count) déjà dans \(reminderStore.selectedListName)"
                ))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if reminderStore.isWorking {
                ProgressView()
            }

            if let message = reminderStore.feedbackMessage {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 8) {
                ForEach(ingredients) { ingredient in
                    if let section = ingredient.section?.display, !section.isEmpty {
                        Text(section)
                            .font(.headline)
                            .padding(.top, 8)
                    } else {
                        ingredientRow(ingredient)
                    }
                }
            }
        }
    }

    @ViewBuilder
    func ingredientRow(_ ingredient: IngredientEntry) -> some View {
        if let shoppingIngredient = shoppingIngredient(ingredient) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(ingredientText(ingredient))

                Spacer(minLength: 8)

                if isOnHand(ingredient) {
                    Image(systemName: "house.circle.fill")
                        .foregroundStyle(.green)
                        .accessibilityLabel(tr("On hand", "Disponible"))
                }

                if reminderStore.isIngredientListed(shoppingIngredient) {
                    Image(systemName: "cart.circle.fill")
                        .foregroundStyle(.blue)
                        .accessibilityLabel(tr(
                            "Already in \(reminderStore.selectedListName)",
                            "Déjà dans \(reminderStore.selectedListName)"
                        ))
                }

                Button {
                    reminderStore.addIngredients([shoppingIngredient])
                } label: {
                    Image(systemName: "cart.badge.plus")
                }
                .buttonStyle(.borderless)
                .disabled(reminderStore.isWorking)
                .accessibilityLabel(
                    reminderStore.isIngredientListed(shoppingIngredient)
                        ? tr(
                            "Add another amount of \(shoppingIngredient.name)",
                            "Ajouter une autre quantité de \(shoppingIngredient.name)"
                        )
                        : tr(
                            "Add \(shoppingIngredient.name) to \(reminderStore.selectedListName)",
                            "Ajouter \(shoppingIngredient.name) à \(reminderStore.selectedListName)"
                        )
                )
            }
        } else {
            Text(ingredientText(ingredient))
        }
    }

    func ingredientText(_ ingredient: IngredientEntry) -> String {
        let item = ingredient.item?.display ?? ""
        guard let amount = ingredientAmount(ingredient) else { return item }
        return amount == tr("to taste", "au goût") ? "\(item), \(amount)" : "\(amount) \(item)"
    }

    func shoppingIngredient(_ ingredient: IngredientEntry) -> ShoppingIngredient? {
        guard let item = ingredient.item?.display.trimmingCharacters(in: .whitespacesAndNewlines),
              !item.isEmpty else {
            return nil
        }

        let aliases = [ingredient.item?.en, ingredient.item?.fr]
            .compactMap(nonempty)
            .filter { normalized($0) != normalized(item) }
        return ShoppingIngredient(
            name: item,
            amount: ingredientAmount(ingredient),
            aliases: aliases
        )
    }

    func ingredientAmount(_ ingredient: IngredientEntry) -> String? {
        displayedIngredientAmount(ingredient, scalingFactor: scalingFactor)
    }

    func isOnHand(_ ingredient: IngredientEntry) -> Bool {
        guard let id = ingredient.item?.stableIngredientID, !id.isEmpty else { return false }
        return pantryIngredientIDs.contains(id)
    }
}

struct StepsSection: View {
    let steps: [LocalizedText]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(tr("Directions", "Préparation"))
                .font(.title2)
                .bold()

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
        VStack(alignment: .leading, spacing: 10) {
            Text(tr("Wine Pairings", "Accords mets-vins"))
                .font(.title2)
                .bold()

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

struct FeedbackSection: View {
    let recipe: Recipe
    let scalingFactor: Double
    let selectedServings: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(tr("Feedback", "Commentaires"))
                .font(.title2)
                .bold()

            if FeedbackFormConfig.isConfigured {
                NavigationLink {
                    RecipeFeedbackView(
                        recipe: recipe,
                        scalingFactor: scalingFactor,
                        selectedServings: selectedServings
                    )
                } label: {
                    Label(
                        tr("Review recipe and ingredient amounts", "Vérifier la recette et les quantités"),
                        systemImage: "square.and.pencil"
                    )
                }
                .buttonStyle(.borderedProminent)
            } else {
                Text(tr(
                    "Google Forms feedback is not configured yet.",
                    "Le formulaire Google de commentaires n’est pas encore configuré."
                ))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct IngredientAmountAdjustment: Identifiable {
    let id: UUID
    let ingredientName: String
    let currentAmount: String
    let proposedAmount: String
}

struct RecipeFeedbackView: View {
    let recipe: Recipe
    let scalingFactor: Double
    let selectedServings: Double

    @Environment(\.openURL) private var openURL
    @State private var proposedAmounts: [UUID: String] = [:]
    @State private var generalFeedback = ""
    @State private var selectedIngredient: IngredientEntry?

    var adjustableIngredients: [IngredientEntry] {
        (recipe.ingredients ?? []).filter {
            guard let name = $0.item?.display else { return false }
            return !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    var adjustments: [IngredientAmountAdjustment] {
        adjustableIngredients.compactMap { ingredient in
            guard let rawProposed = proposedAmounts[ingredient.id] else {
                return nil
            }
            let proposed = rawProposed.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !proposed.isEmpty else { return nil }

            return IngredientAmountAdjustment(
                id: ingredient.id,
                ingredientName: ingredient.item?.display ?? tr("Ingredient", "Ingrédient"),
                currentAmount: displayedIngredientAmount(ingredient, scalingFactor: scalingFactor) ?? tr("not specified", "non précisée"),
                proposedAmount: proposed
            )
        }
    }

    var requestedChangesText: String {
        var sections: [String] = []

        if !adjustments.isEmpty {
            let lines = adjustments.map {
                "• \($0.ingredientName): \($0.currentAmount) → \($0.proposedAmount)"
            }
            sections.append(tr("Ingredient amount changes:\n", "Modifications des quantités :\n") + lines.joined(separator: "\n"))
        }

        let trimmedFeedback = generalFeedback.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedFeedback.isEmpty {
            sections.append(tr("General feedback:\n", "Commentaires généraux :\n") + trimmedFeedback)
        }

        return sections.joined(separator: "\n\n")
    }

    var body: some View {
        Form {
            Section {
                Text(tr(
                    "Tap an ingredient to propose a replacement amount. You can collect several changes before continuing to the feedback form.",
                    "Touchez un ingrédient pour proposer une nouvelle quantité. Vous pouvez regrouper plusieurs modifications avant de continuer vers le formulaire."
                ))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Section(tr("Ingredient Amounts", "Quantités des ingrédients")) {
                if adjustableIngredients.isEmpty {
                    Text(tr("This recipe has no editable ingredient entries.", "Cette recette ne contient aucun ingrédient modifiable."))
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(adjustableIngredients) { ingredient in
                        Button {
                            selectedIngredient = ingredient
                        } label: {
                            HStack(alignment: .firstTextBaseline) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(ingredient.item?.display ?? tr("Ingredient", "Ingrédient"))
                                        .foregroundStyle(.primary)

                                    Text(tr(
                                        "Current: \(displayedIngredientAmount(ingredient, scalingFactor: scalingFactor) ?? "not specified")",
                                        "Actuelle : \(displayedIngredientAmount(ingredient, scalingFactor: scalingFactor) ?? "non précisée")"
                                    ))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)

                                    if let proposed = proposedAmounts[ingredient.id],
                                       !proposed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                        Text(tr("Proposed: \(proposed)", "Proposée : \(proposed)"))
                                            .font(.caption)
                                            .foregroundStyle(.green)
                                    }
                                }

                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }
                }
            }

            if !adjustments.isEmpty {
                Section(tr("Proposed Changes", "Modifications proposées")) {
                    ForEach(adjustments) { adjustment in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(adjustment.ingredientName)
                                .font(.headline)
                            Text("\(adjustment.currentAmount) → \(adjustment.proposedAmount)")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .onDelete(perform: deleteAdjustments)
                }
            }

            Section(tr("General Feedback", "Commentaires généraux")) {
                TextEditor(text: $generalFeedback)
                    .frame(minHeight: 120)
            }

            Section {
                Button {
                    if let url = FeedbackFormConfig.feedbackURL(
                        for: recipe,
                        servings: selectedServings,
                        requestedChanges: requestedChangesText
                    ) {
                        openURL(url)
                    }
                } label: {
                    Label(tr("Continue to Google Form", "Continuer vers le formulaire Google"), systemImage: "arrow.up.right.square")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
            } footer: {
                Text(tr(
                    "The recipe, servings, ingredient changes, and general feedback will be prefilled. Review them, answer the form’s required rating question, then tap Submit.",
                    "La recette, les portions, les modifications et les commentaires seront préremplis. Vérifiez-les, répondez à la question obligatoire sur la note, puis touchez Envoyer."
                ))
            }
        }
        .navigationTitle(tr("Recipe Feedback", "Commentaires sur la recette"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $selectedIngredient) { ingredient in
            IngredientAmountEditView(
                ingredientName: ingredient.item?.display ?? tr("Ingredient", "Ingrédient"),
                currentAmount: displayedIngredientAmount(ingredient, scalingFactor: scalingFactor) ?? tr("not specified", "non précisée"),
                initialProposedAmount: proposedAmounts[ingredient.id]
            ) { proposedAmount in
                proposedAmounts[ingredient.id] = proposedAmount
            }
        }
    }

    private func deleteAdjustments(at offsets: IndexSet) {
        let idsToRemove = Set(offsets.map { adjustments[$0].id })
        for id in idsToRemove {
            proposedAmounts.removeValue(forKey: id)
        }
    }
}

struct IngredientAmountEditView: View {
    let ingredientName: String
    let currentAmount: String
    let onSave: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var proposedAmount: String

    init(
        ingredientName: String,
        currentAmount: String,
        initialProposedAmount: String?,
        onSave: @escaping (String) -> Void
    ) {
        self.ingredientName = ingredientName
        self.currentAmount = currentAmount
        self.onSave = onSave
        _proposedAmount = State(initialValue: initialProposedAmount ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(tr("Ingredient", "Ingrédient")) {
                    Text(ingredientName)
                        .font(.headline)
                    LabeledContent(tr("Current amount", "Quantité actuelle"), value: currentAmount)
                }

                Section(
                    header: Text(tr("Proposed Replacement", "Nouvelle quantité proposée")),
                    footer: Text(tr(
                        "Include both the quantity and unit, for example “2 cups” or “1½ teaspoons.”",
                        "Indiquez la quantité et l’unité, par exemple « 2 tasses » ou « 1½ cuillère à café »."
                    ))
                ) {
                    TextField(tr("New amount", "Nouvelle quantité"), text: $proposedAmount)
                        .textInputAutocapitalization(.never)
                }
            }
            .navigationTitle(tr("Adjust Amount", "Modifier la quantité"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("Cancel", "Annuler")) {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Save", "Enregistrer")) {
                        onSave(proposedAmount.trimmingCharacters(in: .whitespacesAndNewlines))
                        dismiss()
                    }
                    .disabled(proposedAmount.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

// MARK: - Recipe sharing and PDF

struct SharedRecipeFile: Identifiable {
    let id = UUID()
    let url: URL
}

struct RecipeShareButton: View {
    let recipe: Recipe
    let selectedServings: Double
    let scalingFactor: Double

    @AppStorage("recipeMadeHistoryJSON") private var madeHistoryJSON = "{}"
    @State private var sharedFile: SharedRecipeFile?
    @State private var sharingError: String?

    var body: some View {
        Button {
            do {
                let lastMade = madeHistory(from: madeHistoryJSON)[recipe.id]?.max()
                let url = try createRecipePDF(
                    recipe: recipe,
                    selectedServings: selectedServings,
                    scalingFactor: scalingFactor,
                    lastMade: lastMade
                )
                sharedFile = SharedRecipeFile(url: url)
            } catch {
                sharingError = error.localizedDescription
            }
        } label: {
            Label(tr("Share Recipe", "Partager la recette"), systemImage: "square.and.arrow.up")
        }
        .sheet(item: $sharedFile) { file in
            ActivityView(activityItems: [file.url])
        }
        .alert(
            tr("Could Not Create PDF", "Impossible de créer le PDF"),
            isPresented: Binding(
                get: { sharingError != nil },
                set: { if !$0 { sharingError = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(sharingError ?? "")
        }
    }
}

struct ActivityView: UIViewControllerRepresentable {
    let activityItems: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

func createRecipePDF(
    recipe: Recipe,
    selectedServings: Double,
    scalingFactor: Double,
    lastMade: Date?
) throws -> URL {
    let pageRect = CGRect(x: 0, y: 0, width: 612, height: 792)
    let margin: CGFloat = 42
    let contentWidth = pageRect.width - (margin * 2)
    let renderer = UIGraphicsPDFRenderer(bounds: pageRect)
    let filename = safeFilename(recipe.title.display) + ".pdf"
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString + "-" + filename)

    try renderer.writePDF(to: url) { context in
        var y = margin

        func beginPage() {
            context.beginPage()
            y = margin
        }

        func draw(
            _ text: String,
            font: UIFont,
            color: UIColor = .label,
            spacingAfter: CGFloat = 7,
            leftIndent: CGFloat = 0
        ) {
            let paragraph = NSMutableParagraphStyle()
            paragraph.lineBreakMode = .byWordWrapping
            paragraph.lineSpacing = 2
            let attributes: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: color,
                .paragraphStyle: paragraph
            ]
            let width = contentWidth - leftIndent
            let bounds = (text as NSString).boundingRect(
                with: CGSize(width: width, height: .greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                attributes: attributes,
                context: nil
            )

            if y + ceil(bounds.height) > pageRect.height - margin {
                beginPage()
            }

            (text as NSString).draw(
                with: CGRect(x: margin + leftIndent, y: y, width: width, height: ceil(bounds.height) + 2),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                attributes: attributes,
                context: nil
            )
            y += ceil(bounds.height) + spacingAfter
        }

        func section(_ title: String) {
            y += 8
            draw(title, font: .boldSystemFont(ofSize: 17), spacingAfter: 8)
        }

        beginPage()
        draw(recipe.title.display, font: .boldSystemFont(ofSize: 25), spacingAfter: 5)

        if let subtitle = nonempty(recipe.subtitle?.display) {
            draw(subtitle, font: .italicSystemFont(ofSize: 14), color: .secondaryLabel)
        }

        draw(
            tr("Servings: \(formatNumber(selectedServings))", "Portions : \(formatNumber(selectedServings))"),
            font: .systemFont(ofSize: 12),
            color: .secondaryLabel
        )

        if let lastMade {
            draw(
                tr("Last made: \(shortDate(lastMade))", "Dernière préparation : \(shortDate(lastMade))"),
                font: .systemFont(ofSize: 12),
                color: .secondaryLabel
            )
        }

        if let ingredients = recipe.ingredients, !ingredients.isEmpty {
            section(tr("Ingredients", "Ingrédients"))
            for ingredient in ingredients {
                if let sectionName = nonempty(ingredient.section?.display) {
                    draw(sectionName, font: .boldSystemFont(ofSize: 13), spacingAfter: 5)
                } else if let item = nonempty(ingredient.item?.display) {
                    let amount = displayedIngredientAmount(ingredient, scalingFactor: scalingFactor)
                    let line = amount.map { "• \($0) \(item)" } ?? "• \(item)"
                    draw(line, font: .systemFont(ofSize: 12), spacingAfter: 4, leftIndent: 8)
                }
            }
        }

        if let steps = recipe.steps, !steps.isEmpty {
            section(tr("Directions", "Préparation"))
            for (index, step) in steps.enumerated() {
                draw("\(index + 1). \(step.display)", font: .systemFont(ofSize: 12), spacingAfter: 8)
            }
        }

        if let notes = nonempty(recipe.notes?.display) {
            section(tr("Notes", "Notes"))
            draw(notes, font: .systemFont(ofSize: 12))
        }

        if let pairings = recipe.wine_pairings, !pairings.isEmpty {
            section(tr("Wine Pairings", "Accords mets-vins"))
            for pairing in pairings {
                let title = nonempty(pairing.wine?.display) ?? tr("Wine pairing", "Accord")
                let details = [pairing.style, pairing.region].compactMap(nonempty).joined(separator: " · ")
                draw(details.isEmpty ? "• \(title)" : "• \(title) — \(details)", font: .systemFont(ofSize: 12), spacingAfter: 4)
                if let notes = nonempty(pairing.notes?.display) {
                    draw(notes, font: .italicSystemFont(ofSize: 11), color: .secondaryLabel, spacingAfter: 7, leftIndent: 12)
                }
            }
        }
    }

    return url
}

func safeFilename(_ value: String) -> String {
    let invalid = CharacterSet(charactersIn: "/\\:?%*|\"<>")
    let cleaned = value.components(separatedBy: invalid).joined(separator: "-")
    return cleaned.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        ? "Recipe"
        : cleaned
}

// MARK: - Photos

struct LoadedRecipePhoto: Identifiable {
    let id: UUID
    let photo: RecipePhoto
    let image: UIImage
}

struct RecipePhotosButton: View {
    let recipe: Recipe
    @State private var showingPhotos = false

    var loadedPhotos: [LoadedRecipePhoto] {
        (recipe.photos ?? []).compactMap { photo in
            guard let path = photo.path, let image = loadImageFromBundle(path: path) else { return nil }
            return LoadedRecipePhoto(id: photo.id, photo: photo, image: image)
        }
    }

    var body: some View {
        if !loadedPhotos.isEmpty {
            Button {
                showingPhotos = true
            } label: {
                Label(
                    tr(
                        "Photos (\(loadedPhotos.count))",
                        "Photos (\(loadedPhotos.count))"
                    ),
                    systemImage: "photo.on.rectangle.angled"
                )
            }
            .buttonStyle(.bordered)
            .sheet(isPresented: $showingPhotos) {
                RecipePhotoGalleryView(recipe: recipe, photos: loadedPhotos)
            }
        }
    }
}

struct RecipePhotoGalleryView: View {
    let recipe: Recipe
    let photos: [LoadedRecipePhoto]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            TabView {
                ForEach(photos) { loadedPhoto in
                    ScrollView {
                        VStack(spacing: 12) {
                            Image(uiImage: loadedPhoto.image)
                                .resizable()
                                .scaledToFit()
                                .clipShape(RoundedRectangle(cornerRadius: 12))

                            if let caption = nonempty(loadedPhoto.photo.caption?.display) {
                                Text(caption)
                                    .font(.callout)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding()
                    }
                }
            }
            .tabViewStyle(.page(indexDisplayMode: photos.count > 1 ? .automatic : .never))
            .navigationTitle(recipe.title.display)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Done", "Terminé")) { dismiss() }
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
                ForEach(featureBadges(), id: \.self) { badge in
                    Badge(text: badge)
                }

                if let season = recipe.seasonality?.best_seasons?.first {
                    Badge(text: localizedSeason(season))
                }

                if let dietary = recipe.dietary {
                    ForEach(dietary.keys.sorted(), id: \.self) { key in
                        if dietary[key]?.status == "free" {
                            Badge(text: tr(
                                "\(key.replacingOccurrences(of: "_", with: " "))-free",
                                "sans \(localizedDietaryName(key))"
                            ))
                        } else if dietary[key]?.status == "adaptable" {
                            Badge(text: tr(
                                "\(key.replacingOccurrences(of: "_", with: " ")) adaptable",
                                "adaptable sans \(localizedDietaryName(key))"
                            ))
                        }
                    }
                }
            }
        }
    }

    func featureBadges() -> [String] {
        if AppLanguage.current == .english,
           let badges = recipe.app_filters?.feature_badges,
           !badges.isEmpty {
            return badges
        }

        let featureNames = [
            "slow_cooker": tr("Slow Cooker", "Mijoteuse"),
            "make_ahead": tr("Make Ahead", "À préparer à l’avance"),
            "weekly_fridge": tr("Good for the Week", "Pour la semaine"),
            "freezer_friendly": tr("Freezer Friendly", "Se congèle bien"),
            "weeknight": tr("Weeknight", "Soir de semaine"),
            "entertaining": tr("Entertaining", "Pour recevoir")
        ]

        return (recipe.app_filters?.features ?? recipe.features ?? []).compactMap { featureNames[$0] }
    }
}

func localizedSeason(_ season: String) -> String {
    guard AppLanguage.current == .french else { return season.capitalized }
    let names = [
        "spring": "Printemps", "summer": "Été", "fall": "Automne",
        "autumn": "Automne", "winter": "Hiver", "year_round": "Toute l’année"
    ]
    return names[season.lowercased()] ?? season.capitalized
}

func localizedDietaryName(_ key: String) -> String {
    let names = [
        "gluten": "gluten", "dairy": "produits laitiers", "nuts": "fruits à coque",
        "beef": "bœuf", "pork": "porc", "alcohol": "alcool", "seafood": "fruits de mer"
    ]
    return names[key] ?? key.replacingOccurrences(of: "_", with: " ")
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

// MARK: - Image loading

func loadImageFromBundle(path: String) -> UIImage? {
    let nsPath = path as NSString
    let filename = nsPath.lastPathComponent
    let name = (filename as NSString).deletingPathExtension
    let ext = (filename as NSString).pathExtension
    let directory = nsPath.deletingLastPathComponent

    if !ext.isEmpty,
       let bundledPath = Bundle.main.path(
        forResource: name,
        ofType: ext,
        inDirectory: directory.isEmpty ? nil : directory
       ),
       let image = UIImage(contentsOfFile: bundledPath) {
        return image
    }

    return UIImage(named: path) ??
           UIImage(named: name) ??
           UIImage(named: filename) ??
           UIImage(contentsOfFile: Bundle.main.path(forResource: name, ofType: ext) ?? "")
}

// MARK: - Formatting and decoding helpers

func displayedIngredientAmount(_ ingredient: IngredientEntry, scalingFactor: Double) -> String? {
    guard let quantity = ingredient.quantity else {
        return ingredient.unit == "to_taste" ? tr("to taste", "au goût") : nil
    }

    let scaling = ingredient.scaling ?? "linear"
    let displayedQuantity = scaling == "linear" ? quantity * scalingFactor : quantity
    let quantityText = formatNumber(displayedQuantity)

    if let unit = ingredient.unit, !unit.isEmpty, unit != "each" {
        return "\(quantityText) \(localizedIngredientUnit(unit, quantity: displayedQuantity))"
    }
    return quantityText
}

func localizedIngredientUnit(_ unit: String, quantity: Double) -> String {
    guard AppLanguage.current == .french else {
        return unit.replacingOccurrences(of: "_", with: " ")
    }

    let plural = quantity > 1.0001
    let units: [String: String] = [
        "cup": "tasse", "cups": "tasses", "packed_cup": "tasse tassée",
        "tbsp": "c. à soupe", "tsp": "c. à café",
        "clove": plural ? "gousses" : "gousse", "cloves": "gousses",
        "can": plural ? "boîtes" : "boîte", "cans": "boîtes",
        "package": plural ? "paquets" : "paquet",
        "pinch": plural ? "pincées" : "pincée",
        "dash": plural ? "traits" : "trait", "dashes": "traits",
        "slice": plural ? "tranches" : "tranche", "slices": "tranches",
        "sprig": plural ? "brins" : "brin", "sprigs": "brins",
        "bunch": plural ? "bouquets" : "bouquet",
        "head": plural ? "têtes" : "tête",
        "leaf": plural ? "feuilles" : "feuille", "leaves": "feuilles",
        "stick": plural ? "bâtonnets" : "bâtonnet",
        "piece": plural ? "morceaux" : "morceau", "pieces": "morceaux",
        "sheet": plural ? "feuilles" : "feuille",
        "branch": plural ? "branches" : "branche",
        "sachet": plural ? "sachets" : "sachet",
        "fillet": plural ? "filets" : "filet",
        "qt": "qt", "quart": plural ? "quarts" : "quart",
        "optional": "facultatif", "as_needed": "selon les besoins",
        "garnish": "pour garnir", "to_taste": "au goût",
        "large": plural ? "grands" : "grand", "medium": plural ? "moyens" : "moyen",
        "small": plural ? "petits" : "petit"
    ]
    return units[unit] ?? unit.replacingOccurrences(of: "_", with: " ")
}

func formatTimeAmount(_ amount: TimeAmount?) -> String? {
    guard let amount else { return nil }

    if let min = amount.min_quantity, let max = amount.max_quantity {
        return "\(formatNumber(min))–\(formatNumber(max)) \(localizedTimeUnit(amount.unit, quantity: max))"
    }

    if let quantity = amount.quantity {
        return "\(formatNumber(quantity)) \(localizedTimeUnit(amount.unit, quantity: quantity))"
    }

    return amount.note?.display
}

func localizedTimeUnit(_ unit: String?, quantity: Double) -> String {
    guard let unit else { return "" }
    guard AppLanguage.current == .french else { return unit }
    switch unit {
    case "hour", "hours": return quantity > 1.0001 ? "heures" : "heure"
    case "minute", "minutes": return quantity > 1.0001 ? "minutes" : "minute"
    default: return unit
    }
}

func appVersionDescription() -> String {
    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
    let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"
    return tr("Version \(version) (Build \(build))", "Version \(version) (build \(build))")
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

func displayChapterID(_ chapterID: String) -> String {
    chapterID
        .replacingOccurrences(of: "-", with: " ")
        .split(separator: " ")
        .map { $0.capitalized }
        .joined(separator: " ")
}

extension KeyedDecodingContainer {
    func decodeFlexibleDoubleIfPresent(forKey key: Key) throws -> Double? {
        if let value = try decodeIfPresent(Double.self, forKey: key) {
            return value
        }

        if let value = try decodeIfPresent(Int.self, forKey: key) {
            return Double(value)
        }

        if let stringValue = try decodeIfPresent(String.self, forKey: key) {
            return parseFlexibleDouble(stringValue)
        }

        return nil
    }
}

func parseFlexibleDouble(_ string: String) -> Double? {
    let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.isEmpty { return nil }

    if let value = Double(trimmed) {
        return value
    }

    if trimmed.contains("/") {
        let pieces = trimmed.split(separator: " ")
        if pieces.count == 2,
           let whole = Double(pieces[0]),
           let fraction = parseFraction(String(pieces[1])) {
            return whole + fraction
        }
        return parseFraction(trimmed)
    }

    if trimmed.contains("-") || trimmed.contains("–") {
        let normalizedRange = trimmed.replacingOccurrences(of: "–", with: "-")
        let parts = normalizedRange.split(separator: "-").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
        if parts.count == 2 {
            return (parts[0] + parts[1]) / 2.0
        }
    }

    return nil
}

func parseFraction(_ string: String) -> Double? {
    let parts = string.split(separator: "/")
    guard parts.count == 2,
          let numerator = Double(parts[0]),
          let denominator = Double(parts[1]),
          denominator != 0 else {
        return nil
    }
    return numerator / denominator
}

#Preview {
    ContentView()
}
