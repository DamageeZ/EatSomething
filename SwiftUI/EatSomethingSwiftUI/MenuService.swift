import Foundation

actor MenuService {
    private let apiRoot = URL(string: "https://tum-dev.github.io/eat-api/en")!
    private var weekCache: [String: Task<WeekMenu, Error>] = [:]

    func dailyDishes(canteenId: String, date: Date, forceRefresh: Bool = false) async throws -> [Dish] {
        let weekMenu = try await weekMenu(canteenId: canteenId, date: date, forceRefresh: forceRefresh)
        let key = Self.dateKey(date)
        return weekMenu.days.first(where: { $0.date == key })?.dishes ?? []
    }

    private func weekMenu(canteenId: String, date: Date, forceRefresh: Bool) async throws -> WeekMenu {
        let iso = Self.isoWeek(date)
        let cacheKey = "\(canteenId)-\(iso.year)-\(iso.week)"

        if forceRefresh {
            weekCache[cacheKey] = nil
        }

        if let cached = weekCache[cacheKey] {
            return try await cached.value
        }

        let task = Task<WeekMenu, Error> {
            let url = apiRoot
                .appendingPathComponent(canteenId)
                .appendingPathComponent(String(iso.year))
                .appendingPathComponent("\(iso.week).json")

            let (data, response) = try await URLSession.shared.data(from: url)
            guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
                throw URLError(.badServerResponse)
            }

            return try JSONDecoder().decode(WeekMenu.self, from: data)
        }

        weekCache[cacheKey] = task

        do {
            return try await task.value
        } catch {
            weekCache[cacheKey] = nil
            throw error
        }
    }

    static func dateKey(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    static func isoWeek(_ date: Date) -> (year: Int, week: Int) {
        let calendar = Calendar(identifier: .iso8601)
        let components = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        return (components.yearForWeekOfYear ?? 0, components.weekOfYear ?? 0)
    }
}

actor TranslationService {
    private let cacheKey = "eat-something-swiftui-translations-v1"
    private let localTranslations: [String: String] = [
        "pizza funghi": "蘑菇披萨",
        "cevapcici (5 pieces) with ajvar": "巴尔干烤肉肠（5个）配阿伊瓦尔辣椒酱"
    ]
    private let toppings: [String: String] = [
        "funghi": "蘑菇",
        "pollo": "鸡肉",
        "margherita": "玛格丽特",
        "salami": "萨拉米",
        "tonno": "金枪鱼",
        "vegetaria": "蔬菜",
        "verdure": "蔬菜"
    ]
    private var cache: [String: String]

    init() {
        if let data = UserDefaults.standard.data(forKey: cacheKey),
           let decoded = try? JSONDecoder().decode([String: String].self, from: data) {
            cache = decoded
        } else {
            cache = [:]
        }
    }

    func cachedTranslation(for text: String) -> String? {
        cache[Self.normalize(text)]
    }

    func translate(_ text: String) async -> String? {
        let key = Self.normalize(text)
        if let cached = cache[key] {
            return cached
        }

        if let local = localTranslation(for: text) {
            cache[key] = local
            persist()
            return local
        }

        guard let url = myMemoryURL(for: text) else {
            return nil
        }

        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
                return nil
            }
            let payload = try JSONDecoder().decode(MyMemoryResponse.self, from: data)
            let translated = polish(payload.responseData.translatedText)
            guard !needsBetterTranslation(source: text, translated: translated) else {
                return nil
            }

            cache[key] = translated
            persist()
            return translated
        } catch {
            return nil
        }
    }

    private func localTranslation(for text: String) -> String? {
        let normalized = Self.normalizeForLookup(text)
        if let exact = localTranslations[normalized] {
            return exact
        }

        if normalized.hasPrefix("pizza ") {
            let topping = String(normalized.dropFirst("pizza ".count))
            if let translated = toppings[topping] {
                return "\(translated)披萨"
            }
        }

        if normalized.contains("cevapcici"), normalized.contains("ajvar") {
            return "巴尔干烤肉肠配阿伊瓦尔辣椒酱"
        }

        return nil
    }

    private func myMemoryURL(for text: String) -> URL? {
        var components = URLComponents(string: "https://api.mymemory.translated.net/get")
        components?.queryItems = [
            URLQueryItem(name: "q", value: text),
            URLQueryItem(name: "langpair", value: "en|zh-CN")
        ]
        return components?.url
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(cache) {
            UserDefaults.standard.set(data, forKey: cacheKey)
        }
    }

    private func polish(_ text: String) -> String {
        text
            .replacingOccurrences(of: "ajvar", with: "阿伊瓦尔辣椒酱")
            .replacingOccurrences(of: "Ajvar", with: "阿伊瓦尔辣椒酱")
            .replacingOccurrences(of: "Cevapcici", with: "巴尔干烤肉肠")
            .replacingOccurrences(of: "Köfte", with: "土耳其肉丸")
            .replacingOccurrences(of: "Halloumi", with: "哈罗米奶酪")
            .replacingOccurrences(of: "Polenta", with: "玉米粥")
            .replacingOccurrences(of: "Bolognese", with: "博洛尼亚肉酱")
            .replacingOccurrences(of: "Funghi", with: "蘑菇")
            .replacingOccurrences(of: "Pizza", with: "披萨")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func needsBetterTranslation(source: String, translated: String) -> Bool {
        if translated.isEmpty {
            return true
        }
        if Self.normalizeForLookup(source) == Self.normalizeForLookup(translated) {
            return true
        }

        let sourceWords = source.components(separatedBy: CharacterSet.letters.inverted).filter { !$0.isEmpty }
        let translatedWords = translated.components(separatedBy: CharacterSet.letters.inverted).filter { word in
            word.range(of: #"^[A-Za-z-]+$"#, options: .regularExpression) != nil
        }

        guard !sourceWords.isEmpty else {
            return false
        }

        return Double(translatedWords.count) / Double(sourceWords.count) > 0.45
    }

    private static func normalize(_ text: String) -> String {
        "en:\(text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression))"
    }

    private static func normalizeForLookup(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
    }
}

private struct MyMemoryResponse: Decodable {
    let responseData: MyMemoryData
}

private struct MyMemoryData: Decodable {
    let translatedText: String
}
