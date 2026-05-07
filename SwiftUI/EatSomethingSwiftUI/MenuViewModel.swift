import Foundation

@MainActor
final class MenuViewModel: ObservableObject {
    @Published var selectedCanteen = Canteen.supported[0]
    @Published var filter: DietFilter = .all
    @Published var date = Date()
    @Published var dishes: [Dish] = []
    @Published var comparisonDishes: [String: [Dish]] = [:]
    @Published var translations: [String: String] = [:]
    @Published var isMenuLoading = false
    @Published var isCompareLoading = false
    @Published var statusText = "连接 eat-api"

    let canteens = Canteen.supported
    private let menuService = MenuService()
    private let translationService = TranslationService()
    private var loadId = 0

    var pageTitle: String {
        "\(dateTitlePrefix(date))吃什么"
    }

    var dateLabel: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月d日 EEEE"
        return formatter.string(from: date)
    }

    var openHours: String {
        let weekday = Calendar.current.component(.weekday, from: date)
        return selectedCanteen.openHours[weekday] ?? "今日可能不营业"
    }

    var filteredDishes: [Dish] {
        filter(dishes)
    }

    var filteredComparisonTotal: Int {
        comparisonDishes.values.reduce(0) { partial, dishes in
            partial + filter(dishes).count
        }
    }

    func load(forceRefresh: Bool = false) {
        loadId += 1
        let currentLoadId = loadId
        let currentDate = date
        let canteen = selectedCanteen

        isMenuLoading = true
        isCompareLoading = true
        dishes = []
        comparisonDishes = [:]
        statusText = "读取菜单"

        Task {
            async let selected = loadSafe(canteen.id, date: currentDate, forceRefresh: forceRefresh)
            async let arcis = loadSafe("mensa-arcisstr", date: currentDate, forceRefresh: forceRefresh)
            async let leopold = loadSafe("mensa-leopoldstr", date: currentDate, forceRefresh: forceRefresh)

            let loadedSelected = await selected
            let loadedArcis = await arcis
            let loadedLeopold = await leopold

            guard currentLoadId == loadId else {
                return
            }

            dishes = loadedSelected
            comparisonDishes = [
                "mensa-arcisstr": loadedArcis,
                "mensa-leopoldstr": loadedLeopold
            ]
            isMenuLoading = false
            isCompareLoading = false
            statusText = dishes.isEmpty ? "没有菜单" : "\(dishes.count) 道菜"

            translateVisibleMenus(loadId: currentLoadId)
        }
    }

    func changeDate(byBusinessDays direction: Int) {
        date = addBusinessDays(to: date, direction: direction)
        load()
    }

    func displayedName(for dish: Dish) -> String {
        translations[translationKey(dish.name)] ?? dish.name
    }

    func originalNameVisible(for dish: Dish) -> Bool {
        displayedName(for: dish) != dish.name
    }

    func filteredComparisonDishes(for canteenId: String) -> [Dish] {
        filter(comparisonDishes[canteenId] ?? [])
    }

    func pickDish() -> Dish? {
        filteredDishes.randomElement()
    }

    func compareName(_ canteenId: String) -> String {
        Canteen.supported.first(where: { $0.id == canteenId })?.shortName ?? canteenId
    }

    private func loadSafe(_ canteenId: String, date: Date, forceRefresh: Bool) async -> [Dish] {
        do {
            return try await menuService.dailyDishes(canteenId: canteenId, date: date, forceRefresh: forceRefresh)
        } catch {
            return []
        }
    }

    private func translateVisibleMenus(loadId: Int) {
        let uniqueDishes = Dictionary(grouping: (dishes + comparisonDishes.values.flatMap { $0 }), by: \.name)
            .compactMap { $0.value.first }

        Task {
            for dish in uniqueDishes {
                let key = translationKey(dish.name)
                if let cached = await translationService.cachedTranslation(for: dish.name) {
                    guard loadId == self.loadId else { return }
                    translations[key] = cached
                    continue
                }

                if let translated = await translationService.translate(dish.name) {
                    guard loadId == self.loadId else { return }
                    translations[key] = translated
                }
            }

            guard loadId == self.loadId else {
                return
            }
            statusText = dishes.isEmpty ? "没有菜单" : "\(dishes.count) 道菜，已翻译"
        }
    }

    private func filter(_ dishes: [Dish]) -> [Dish] {
        dishes.filter { dish in
            switch filter {
            case .all:
                true
            case .vegetarian:
                dish.labels.contains("VEGETARIAN") || dish.labels.contains("VEGAN")
            case .vegan:
                dish.labels.contains("VEGAN")
            }
        }
    }

    private func translationKey(_ text: String) -> String {
        "en:\(text.trimmingCharacters(in: .whitespacesAndNewlines))"
    }

    private func dateTitlePrefix(_ date: Date) -> String {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let target = calendar.startOfDay(for: date)
        let dayDelta = calendar.dateComponents([.day], from: today, to: target).day ?? 0

        switch dayDelta {
        case -1:
            return "昨天"
        case 0:
            return "今天"
        case 1:
            return "明天"
        case 2:
            return "后天"
        default:
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "zh_CN")
            formatter.dateFormat = "M月d日"
            return formatter.string(from: date)
        }
    }

    private func addBusinessDays(to date: Date, direction: Int) -> Date {
        var next = date
        repeat {
            next = Calendar.current.date(byAdding: .day, value: direction, to: next) ?? next
        } while isWeekend(next)
        return next
    }

    private func isWeekend(_ date: Date) -> Bool {
        let weekday = Calendar.current.component(.weekday, from: date)
        return weekday == 1 || weekday == 7
    }
}
