import SwiftUI

struct ContentView: View {
    @StateObject private var viewModel = MenuViewModel()
    @State private var pickedDish: Dish?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    controls
                    comparison
                    recommendation
                    statusLine
                    dishList
                    footer
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 18)
            }
            .background(AppColors.paperGradient.ignoresSafeArea())
            .task {
                viewModel.load()
            }
            .onChange(of: viewModel.dishes) { _, _ in
                pickedDish = viewModel.pickDish()
            }
            .onChange(of: viewModel.filter) { _, _ in
                pickedDish = viewModel.pickDish()
            }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            IconButton(systemName: "chevron.left", accessibilityLabel: "前一个营业日") {
                viewModel.changeDate(byBusinessDays: -1)
            }

            VStack(alignment: .leading, spacing: 5) {
                Text(viewModel.dateLabel)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(AppColors.muted)
                Text(viewModel.pageTitle)
                    .font(.system(size: 36, weight: .heavy, design: .default))
                    .lineLimit(2)
                    .minimumScaleFactor(0.72)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            IconButton(systemName: "chevron.right", accessibilityLabel: "后一个营业日") {
                viewModel.changeDate(byBusinessDays: 1)
            }

            IconButton(systemName: "arrow.clockwise", accessibilityLabel: "刷新菜单") {
                viewModel.load(forceRefresh: true)
            }
        }
    }

    private var controls: some View {
        VStack(spacing: 12) {
            Picker("食堂", selection: $viewModel.selectedCanteen) {
                ForEach(viewModel.canteens) { canteen in
                    Text(canteen.name).tag(canteen)
                }
            }
            .pickerStyle(.menu)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14)
            .frame(height: 48)
            .background(AppColors.panel)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(AppColors.line))
            .onChange(of: viewModel.selectedCanteen) { _, _ in
                viewModel.load()
            }

            Picker("饮食偏好", selection: $viewModel.filter) {
                ForEach(DietFilter.allCases) { filter in
                    Text(filter.title).tag(filter)
                }
            }
            .pickerStyle(.segmented)
        }
    }

    private var comparison: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("对比")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(AppColors.muted)
                    Text("Arcis vs Leopold")
                        .font(.headline.weight(.heavy))
                }
                Spacer()
                Text(viewModel.isCompareLoading ? "读取中" : "\(viewModel.filteredComparisonTotal) 道可选")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(AppColors.muted)
            }

            HStack(alignment: .top, spacing: 10) {
                ForEach(Canteen.comparisonIds, id: \.self) { canteenId in
                    ComparisonColumn(
                        title: viewModel.compareName(canteenId),
                        dishes: viewModel.filteredComparisonDishes(for: canteenId),
                        isLoading: viewModel.isCompareLoading,
                        viewModel: viewModel
                    )
                }
            }
        }
    }

    private var recommendation: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text("推荐")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white.opacity(0.78))
                Text(pickedDish.map { viewModel.displayedName(for: $0) } ?? (viewModel.isMenuLoading ? "正在读取菜单" : "暂无可推荐菜品"))
                    .font(.title3.weight(.heavy))
                    .foregroundStyle(.white)
                Text(pickedDish.map { "\(dishTypeTitle($0.dishType)) · \(studentPrice($0.prices?.students))" } ?? "换个食堂或筛选试试")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white.opacity(0.78))
            }
            Spacer()
            Button {
                pickedDish = viewModel.pickDish()
            } label: {
                Label("换一道", systemImage: "shuffle")
                    .font(.headline.weight(.heavy))
                    .labelStyle(.titleAndIcon)
            }
            .buttonStyle(.borderedProminent)
            .tint(.white)
            .foregroundStyle(AppColors.accentDark)
        }
        .padding(18)
        .background(
            LinearGradient(
                colors: [AppColors.accent, Color(red: 0.11, green: 0.36, blue: 0.30)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private var statusLine: some View {
        HStack {
            Text(viewModel.statusText)
            Spacer()
            Text(viewModel.openHours)
        }
        .font(.subheadline.weight(.bold))
        .foregroundStyle(AppColors.muted)
    }

    private var dishList: some View {
        LazyVStack(spacing: 10) {
            if viewModel.filteredDishes.isEmpty {
                EmptyState(text: viewModel.isMenuLoading ? "正在读取菜单" : "没有找到菜单")
            } else {
                ForEach(viewModel.filteredDishes) { dish in
                    DishCard(dish: dish, viewModel: viewModel)
                }
            }
        }
    }

    private var footer: some View {
        Text("菜单数据来自 TUM-Dev/eat-api。个人自用，非官方应用。")
            .font(.caption)
            .foregroundStyle(AppColors.muted)
            .frame(maxWidth: .infinity)
            .multilineTextAlignment(.center)
            .padding(.top, 8)
    }
}

private struct ComparisonColumn: View {
    let title: String
    let dishes: [Dish]
    let isLoading: Bool
    @ObservedObject var viewModel: MenuViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.subheadline.weight(.heavy))
                Spacer()
                Text("\(dishes.count) 道")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(AppColors.muted)
            }

            if dishes.isEmpty {
                EmptyState(text: isLoading ? "读取中" : "没有匹配菜品")
            } else {
                ForEach(dishes) { dish in
                    DishCard(dish: dish, viewModel: viewModel, compact: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

private struct DishCard: View {
    let dish: Dish
    @ObservedObject var viewModel: MenuViewModel
    var compact = false

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 10 : 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text(dishTypeTitle(dish.dishType))
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(AppColors.tomato)
                Text(viewModel.displayedName(for: dish))
                    .font(.system(size: compact ? 15 : 18, weight: .heavy))
                    .foregroundStyle(AppColors.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if !compact, viewModel.originalNameVisible(for: dish) {
                    Text(dish.name)
                        .font(.subheadline)
                        .foregroundStyle(AppColors.muted)
                }
            }

            HStack(alignment: .bottom, spacing: 10) {
                Text(studentPrice(dish.prices?.students))
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(AppColors.muted)
                Spacer()
                if !compact {
                    LabelBadges(labels: dish.labels)
                }
            }
        }
        .padding(compact ? 11 : 15)
        .background(AppColors.panel.opacity(0.88))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(AppColors.line))
    }
}

private struct LabelBadges: View {
    let labels: [String]

    var body: some View {
        HStack(spacing: 6) {
            ForEach(visibleLabels(labels), id: \.self) { label in
                Text(labelTitle(label))
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(label == "VEGAN" || label == "VEGETARIAN" ? .white : AppColors.muted)
                    .padding(.horizontal, 8)
                    .frame(minHeight: 24)
                    .background(label == "VEGAN" || label == "VEGETARIAN" ? AppColors.leaf : Color(red: 0.94, green: 0.90, blue: 0.84))
                    .clipShape(Capsule())
            }
        }
    }
}

private struct EmptyState: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(AppColors.muted)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .background(AppColors.panel.opacity(0.46))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(AppColors.line, style: StrokeStyle(lineWidth: 1, dash: [5])))
    }
}

private struct IconButton: View {
    let systemName: String
    let accessibilityLabel: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.headline.weight(.bold))
                .foregroundStyle(AppColors.ink)
                .frame(width: 48, height: 48)
                .background(AppColors.panel.opacity(0.92))
                .clipShape(Circle())
                .shadow(color: Color.black.opacity(0.10), radius: 20, y: 12)
        }
        .accessibilityLabel(accessibilityLabel)
    }
}

private enum AppColors {
    static let paper = Color(red: 0.97, green: 0.95, blue: 0.91)
    static let panel = Color(red: 1.00, green: 0.98, blue: 0.95)
    static let ink = Color(red: 0.13, green: 0.13, blue: 0.12)
    static let muted = Color(red: 0.44, green: 0.42, blue: 0.38)
    static let line = Color(red: 0.87, green: 0.83, blue: 0.77)
    static let accent = Color(red: 0.06, green: 0.46, blue: 0.43)
    static let accentDark = Color(red: 0.04, green: 0.37, blue: 0.35)
    static let tomato = Color(red: 0.74, green: 0.25, blue: 0.17)
    static let leaf = Color(red: 0.18, green: 0.49, blue: 0.20)

    static var paperGradient: LinearGradient {
        LinearGradient(
            colors: [Color(red: 0.98, green: 0.97, blue: 0.93), paper, Color(red: 0.93, green: 0.91, blue: 0.86)],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

private func studentPrice(_ price: Price?) -> String {
    guard let price else {
        return "学生价未知"
    }

    var pieces: [String] = []
    if price.basePrice > 0 {
        pieces.append(String(format: "%.2f EUR", price.basePrice))
    }
    if price.pricePerUnit > 0 {
        pieces.append(String(format: "%.2f EUR/%@", price.pricePerUnit, price.unit))
    }

    return pieces.isEmpty ? "学生价按称重" : "学生 " + pieces.joined(separator: " + ")
}

private func dishTypeTitle(_ type: String?) -> String {
    switch type {
    case "Pasta": "意面"
    case "Pizza": "披萨"
    case "Grill": "烧烤"
    case "Wok": "炒菜"
    case "Studitopf": "学生锅"
    case "Vegetarisch/fleischlos": "素食"
    case "Vegan": "纯素"
    case "Fleisch": "肉类"
    case "Fisch": "鱼类"
    case "Tagessupe, Brot, Obst", "Tagessuppe, Brot, Obst": "每日汤品"
    case "Dessert (Glas)": "甜点"
    default: type ?? "菜单"
    }
}

private func visibleLabels(_ labels: [String]) -> [String] {
    ["VEGAN", "VEGETARIAN", "MEAT", "PORK", "BEEF", "FISH", "LACTOSE", "GLUTEN"]
        .filter { labels.contains($0) }
        .prefix(4)
        .map { $0 }
}

private func labelTitle(_ label: String) -> String {
    switch label {
    case "VEGAN": "纯素"
    case "VEGETARIAN": "素食"
    case "MEAT": "肉"
    case "PORK": "猪肉"
    case "BEEF": "牛肉"
    case "FISH": "鱼"
    case "LACTOSE": "乳糖"
    case "GLUTEN": "麸质"
    default: label
    }
}
