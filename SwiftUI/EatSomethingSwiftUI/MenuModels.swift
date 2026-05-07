import Foundation

struct WeekMenu: Decodable {
    let number: Int
    let year: Int
    let days: [DayMenu]
}

struct DayMenu: Decodable {
    let date: String
    let dishes: [Dish]
}

struct Dish: Decodable, Identifiable, Hashable {
    let name: String
    let prices: Prices?
    let labels: [String]
    let dishType: String?

    var id: String {
        "\(name)-\(dishType ?? "")"
    }

    enum CodingKeys: String, CodingKey {
        case name
        case prices
        case labels
        case dishType = "dish_type"
    }
}

struct Prices: Decodable, Hashable {
    let students: Price?
}

struct Price: Decodable, Hashable {
    let basePrice: Double
    let pricePerUnit: Double
    let unit: String

    enum CodingKeys: String, CodingKey {
        case basePrice = "base_price"
        case pricePerUnit = "price_per_unit"
        case unit
    }
}

struct Canteen: Identifiable, Hashable {
    let id: String
    let name: String
    let shortName: String
    let openHours: [Int: String]

    static let supported: [Canteen] = [
        Canteen(
            id: "mensa-garching",
            name: "Mensa Garching",
            shortName: "Garching",
            openHours: [2: "10:45-14:15", 3: "10:45-14:15", 4: "10:45-14:15", 5: "10:45-14:15", 6: "10:45-14:15"]
        ),
        Canteen(
            id: "mensa-leopoldstr",
            name: "Mensa Leopoldstrasse",
            shortName: "Leopold",
            openHours: [2: "11:00-14:30", 3: "11:00-14:30", 4: "11:00-14:30", 5: "11:00-14:30", 6: "11:00-14:00"]
        ),
        Canteen(
            id: "mensa-arcisstr",
            name: "Mensa Arcisstrasse",
            shortName: "Arcis",
            openHours: [2: "11:00-14:00", 3: "11:00-14:00", 4: "11:00-14:00", 5: "11:00-14:00", 6: "11:00-14:00"]
        )
    ]

    static let comparisonIds = ["mensa-arcisstr", "mensa-leopoldstr"]
}

enum DietFilter: String, CaseIterable, Identifiable {
    case all
    case vegetarian
    case vegan

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: "全部"
        case .vegetarian: "素食"
        case .vegan: "纯素"
        }
    }
}
