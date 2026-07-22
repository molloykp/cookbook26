import Combine
import Foundation
@preconcurrency import EventKit

struct ShoppingIngredient: Hashable {
    let name: String
    let amount: String?
    let aliases: [String]

    init(name: String, amount: String?, aliases: [String] = []) {
        self.name = name
        self.amount = amount
        self.aliases = aliases
    }
}

struct ReminderListOption: Identifiable, Hashable {
    let id: String
    let name: String
    let sourceName: String
}

private struct ReminderFetchResult: @unchecked Sendable {
    let reminders: [EKReminder]
}

@MainActor
final class ReminderStore: ObservableObject {
    @Published private(set) var authorizationStatus: EKAuthorizationStatus
    @Published private(set) var availableLists: [ReminderListOption] = []
    @Published var selectedListIdentifier: String {
        didSet {
            guard selectedListIdentifier != oldValue else { return }
            defaults.set(selectedListIdentifier, forKey: Self.selectedListDefaultsKey)
            activeIngredientKeys = []
            refreshReminders()
        }
    }
    @Published private(set) var activeIngredientKeys: Set<String> = []
    @Published private(set) var isWorking = false
    @Published private(set) var feedbackMessage: String?

    private static let selectedListDefaultsKey = "shoppingReminderListIdentifier"
    private static let preferredDefaultListName = "Groceries"

    private let eventStore = EKEventStore()
    private let defaults: UserDefaults
    private var changeSubscription: AnyCancellable?
    private var pendingIngredients: [ShoppingIngredient] = []

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.selectedListIdentifier = defaults.string(forKey: Self.selectedListDefaultsKey) ?? ""
        self.authorizationStatus = EKEventStore.authorizationStatus(for: .reminder)

        changeSubscription = NotificationCenter.default
            .publisher(for: .EKEventStoreChanged, object: eventStore)
            .debounce(for: .milliseconds(300), scheduler: RunLoop.main)
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.refreshAfterExternalChange()
                }
            }

        refreshAuthorizationAndData()
    }

    var hasFullAccess: Bool {
        if #available(iOS 17.0, *) {
            return authorizationStatus == .fullAccess
        } else {
            return authorizationStatus == .authorized
        }
    }

    var accessWasDenied: Bool {
        authorizationStatus == .denied || authorizationStatus == .restricted
    }

    var selectedListName: String {
        availableLists.first(where: { $0.id == selectedListIdentifier })?.name
            ?? Self.preferredDefaultListName
    }

    func refreshAuthorizationAndData() {
        authorizationStatus = EKEventStore.authorizationStatus(for: .reminder)

        guard hasFullAccess else {
            availableLists = []
            activeIngredientKeys = []
            return
        }

        loadReminderLists()
        refreshReminders()
    }

    func requestAccess() {
        requestAccess(ingredientsToAdd: [])
    }

    func addIngredients(_ ingredients: [ShoppingIngredient]) {
        let validIngredients = ingredients.filter {
            !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        guard !validIngredients.isEmpty else { return }

        feedbackMessage = nil

        guard hasFullAccess else {
            requestAccess(ingredientsToAdd: validIngredients)
            return
        }

        addIngredientsAfterAuthorization(validIngredients)
    }

    func isIngredientListed(_ name: String) -> Bool {
        activeIngredientKeys.contains(Self.normalizedIngredientName(name))
    }

    func isIngredientListed(_ ingredient: ShoppingIngredient) -> Bool {
        ([ingredient.name] + ingredient.aliases).contains { isIngredientListed($0) }
    }

    private func requestAccess(ingredientsToAdd: [ShoppingIngredient]) {
        pendingIngredients = ingredientsToAdd
        isWorking = true
        feedbackMessage = nil

        let completion: EKEventStoreRequestAccessCompletionHandler = { [weak self] granted, error in
            let errorDescription = error?.localizedDescription

            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isWorking = false

                if granted {
                    if #available(iOS 17.0, *) {
                        self.authorizationStatus = .fullAccess
                    } else {
                        self.authorizationStatus = .authorized
                    }
                } else {
                    self.authorizationStatus = EKEventStore.authorizationStatus(for: .reminder)
                }

                guard errorDescription == nil, granted else {
                    self.pendingIngredients = []
                    self.feedbackMessage = errorDescription
                        ?? tr(
                            "Reminders access was not granted. You can enable it in Settings.",
                            "L’accès aux rappels n’a pas été accordé. Vous pouvez l’activer dans Réglages."
                        )
                    return
                }

                self.loadReminderLists()
                self.refreshReminders()

                let ingredients = self.pendingIngredients
                self.pendingIngredients = []
                if !ingredients.isEmpty {
                    self.addIngredientsAfterAuthorization(ingredients)
                }
            }
        }

        if #available(iOS 17.0, *) {
            eventStore.requestFullAccessToReminders(completion: completion)
        } else {
            eventStore.requestAccess(to: .reminder, completion: completion)
        }
    }

    private func loadReminderLists() {
        let calendars = eventStore.calendars(for: .reminder)
        availableLists = calendars
            .map {
                ReminderListOption(
                    id: $0.calendarIdentifier,
                    name: $0.title,
                    sourceName: $0.source.title
                )
            }
            .sorted {
                ($0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending)
            }

        guard !availableLists.contains(where: { $0.id == selectedListIdentifier }) else {
            return
        }

        let preferred = calendars.first {
            $0.title.localizedCaseInsensitiveCompare(Self.preferredDefaultListName) == .orderedSame
        }
        let fallback = eventStore.defaultCalendarForNewReminders()
        let newIdentifier = preferred?.calendarIdentifier
            ?? fallback?.calendarIdentifier
            ?? calendars.first?.calendarIdentifier
            ?? ""

        if selectedListIdentifier != newIdentifier {
            selectedListIdentifier = newIdentifier
        }
    }

    private func selectedCalendar() -> EKCalendar? {
        eventStore.calendars(for: .reminder).first {
            $0.calendarIdentifier == selectedListIdentifier
        }
    }

    private func refreshAfterExternalChange() {
        guard hasFullAccess else {
            refreshAuthorizationAndData()
            return
        }

        loadReminderLists()
        refreshReminders()
    }

    private func refreshReminders() {
        guard hasFullAccess,
              let calendar = selectedCalendar() else {
            activeIngredientKeys = []
            return
        }

        let predicate = eventStore.predicateForReminders(in: [calendar])
        eventStore.fetchReminders(matching: predicate) { [weak self] reminders in
            let keys = Set((reminders ?? [])
                .filter { !$0.isCompleted }
                .compactMap { reminder -> String? in
                    guard let title = reminder.title else { return nil }
                    let key = Self.normalizedIngredientName(title)
                    return key.isEmpty ? nil : key
                })

            Task { @MainActor [weak self] in
                self?.activeIngredientKeys = keys
            }
        }
    }

    private func addIngredientsAfterAuthorization(_ ingredients: [ShoppingIngredient]) {
        guard let calendar = selectedCalendar() else {
            feedbackMessage = tr(
                "The selected Reminders list is unavailable. Choose another list in Settings.",
                "La liste de rappels sélectionnée n’est pas disponible. Choisissez-en une autre dans Réglages."
            )
            return
        }

        isWorking = true
        let listName = calendar.title
        let predicate = eventStore.predicateForReminders(in: [calendar])

        eventStore.fetchReminders(matching: predicate) { [weak self] reminders in
            let result = ReminderFetchResult(reminders: reminders ?? [])

            Task { @MainActor [weak self, result] in
                guard let self else { return }
                guard let currentCalendar = self.selectedCalendar() else {
                    self.feedbackMessage = tr(
                        "The selected Reminders list is unavailable. Choose another list in Settings.",
                        "La liste de rappels sélectionnée n’est pas disponible. Choisissez-en une autre dans Réglages."
                    )
                    self.isWorking = false
                    return
                }

                do {
                    var remindersByIngredient: [String: EKReminder] = [:]

                    for reminder in result.reminders where !reminder.isCompleted {
                        guard let title = reminder.title else { continue }
                        let key = Self.normalizedIngredientName(title)
                        if !key.isEmpty, remindersByIngredient[key] == nil {
                            remindersByIngredient[key] = reminder
                        }
                    }

                    for ingredient in ingredients {
                        let keys = ([ingredient.name] + ingredient.aliases)
                            .map(Self.normalizedIngredientName)
                            .filter { !$0.isEmpty }
                        guard let key = keys.first else { continue }
                        guard !key.isEmpty else { continue }

                        let reminder: EKReminder
                        if let existingReminder = keys.compactMap({ remindersByIngredient[$0] }).first {
                            reminder = existingReminder
                            reminder.title = Self.titleByAppending(
                                amount: ingredient.amount,
                                to: existingReminder.title ?? ingredient.name
                            )
                        } else {
                            reminder = EKReminder(eventStore: self.eventStore)
                            reminder.calendar = currentCalendar
                            reminder.title = Self.newReminderTitle(
                                name: ingredient.name,
                                amount: ingredient.amount
                            )
                            for aliasKey in keys {
                                remindersByIngredient[aliasKey] = reminder
                            }
                        }

                        try self.eventStore.save(reminder, commit: false)
                    }

                    try self.eventStore.commit()
                    self.feedbackMessage = ingredients.count == 1
                        ? tr("Added to \(listName).", "Ajouté à \(listName).")
                        : tr(
                            "Added \(ingredients.count) ingredients to \(listName).",
                            "\(ingredients.count) ingrédients ajoutés à \(listName)."
                        )
                    self.refreshReminders()
                } catch {
                    self.feedbackMessage = tr(
                        "Could not update \(listName): \(error.localizedDescription)",
                        "Impossible de mettre à jour \(listName) : \(error.localizedDescription)"
                    )
                    self.eventStore.reset()
                    self.refreshAuthorizationAndData()
                }

                self.isWorking = false
            }
        }
    }

    nonisolated private static func newReminderTitle(name: String, amount: String?) -> String {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let amount = cleanAmount(amount) else { return cleanName }
        return "\(cleanName) — \(amount)"
    }

    nonisolated private static func titleByAppending(amount: String?, to title: String) -> String {
        guard let amount = cleanAmount(amount) else { return title }
        return "\(title) (+ \(amount))"
    }

    nonisolated private static func cleanAmount(_ amount: String?) -> String? {
        guard let amount else { return nil }
        let trimmed = amount.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    nonisolated private static func normalizedIngredientName(_ text: String) -> String {
        let baseTitle = baseIngredientTitle(text)
        return baseTitle
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    nonisolated private static func baseIngredientTitle(_ title: String) -> String {
        let markers = [" — ", " (+"]
        let markerRanges = markers.compactMap { title.range(of: $0) }
        guard let firstMarker = markerRanges.min(by: { $0.lowerBound < $1.lowerBound }) else {
            return title
        }
        return String(title[..<firstMarker.lowerBound])
    }
}
