import Foundation

struct CookbookData: Sendable {
    let recipes: [Recipe]
    let chapters: [Chapter]
}

enum CookbookLoadingError: LocalizedError, Sendable {
    case missingResource(String)

    var errorDescription: String? {
        switch self {
        case .missingResource(let filename):
            return "Could not find \(filename) in the app bundle."
        }
    }
}

func loadCookbookData() async throws -> CookbookData {
    try await Task.detached(priority: .userInitiated) {
        let recipes: [Recipe] = try decodeBundledJSON(
            [Recipe].self,
            resource: "recipes"
        )
        let chapters: [Chapter] = try decodeBundledJSON(
            [Chapter].self,
            resource: "chapters"
        )

        return CookbookData(recipes: recipes, chapters: chapters)
    }.value
}

private func decodeBundledJSON<T: Decodable>(
    _ type: T.Type,
    resource: String
) throws -> T {
    guard let url = Bundle.main.url(forResource: resource, withExtension: "json") else {
        throw CookbookLoadingError.missingResource("\(resource).json")
    }

    let data = try Data(contentsOf: url)
    print("\(resource).json bytes:", data.count)

    let decodedValue = try JSONDecoder().decode(type, from: data)
    print("Decoded \(resource)")
    return decodedValue
}
