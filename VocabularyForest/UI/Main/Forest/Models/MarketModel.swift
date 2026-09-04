//
//  MarketModel.swift
//  VocabularyForest
//
//  Created by Yakup Kavak on 9.07.2026.
//

import Foundation

enum MarketCurrency: Hashable {
    case gold
    case diamond
    
    var iconName: String {
        switch self {
        case .gold:
            "gold_icon"
        case .diamond:
            "diamond_icon"
        }
    }
}

extension MarketCurrency {
    static func convertCurrency(value: String) -> Self? {
        return switch value {
        case "gold":
                .gold
        case "diamond":
                .diamond
        default:
            nil
        }
    }
}

struct MarketPriceModel: Hashable {
    let currency: MarketCurrency
    let amount: Int
}

struct MarketItemModel: Identifiable, Hashable {
    let id: String
    let price: MarketPriceModel
    let reward: LocalRewardModel
    /// Max purchases per ISO week; nil means unlimited
    let weeklyPurchaseLimit: Int?

    init(id: String, price: MarketPriceModel, reward: LocalRewardModel, weeklyPurchaseLimit: Int? = nil) {
        self.id = id
        self.price = price
        self.reward = reward
        self.weeklyPurchaseLimit = weeklyPurchaseLimit
    }
}

struct MarketSectionModel: Identifiable, Hashable {
    let id: String
    let title: String
    let items: [MarketItemModel]
}

struct MarketScreenModel {
    let title: String
    let sections: [MarketSectionModel]
}

struct MarketPackageModel: Identifiable, Hashable {
    let id: String
    let productId: String
    let displayName: String
    /// Localized price string provided by StoreKit
    let displayPrice: String
    let contents: [LocalRewardModel]
}

struct MarketPackageSectionModel: Hashable {
    let id: String
    let title: String
    let items: [MarketPackageModel]
}

// MARK: - CURRENCY PACKAGES

extension MarketCurrency {
    /// Reward categories that top up a balance; other categories are not currencies
    init?(category: QuestRewardModel) {
        switch category {
        case .gold:
            self = .gold
        case .diamond:
            self = .diamond
        case .animal, .plant, .water, .sculpture:
            return nil
        }
    }
}

extension MarketPackageModel {
    /// True when every item in the bundle is the given currency (pure top-up pack)
    func grantsOnly(_ currency: MarketCurrency) -> Bool {
        !contents.isEmpty && contents.allSatisfy { reward in
            guard case .standart(let model) = reward.reward else { return false }
            return MarketCurrency(category: model.category) == currency
        }
    }
}

extension MarketPackageModel {
    /// True for a pure gold or diamond top-up pack (no mixed contents)
    var isCurrencyPack: Bool {
        grantsOnly(.gold) || grantsOnly(.diamond)
    }
}

extension MarketPackageSectionModel {
    /// Mixed packs shown on the "Bundles" shelf
    var bundles: [MarketPackageModel] {
        items.filter { !$0.isCurrencyPack }
    }

    /// Pure gold/diamond packs shown on the "Resources" shelf below the bundles
    var currencyPacks: [MarketPackageModel] {
        items.filter(\.isCurrencyPack)
    }

    /// Packs offered from the "+" on a balance badge; falls back to the whole
    /// shelf when the config carries no pure pack for that currency.
    func packages(for currency: MarketCurrency) -> [MarketPackageModel] {
        let pure = items.filter { $0.grantsOnly(currency) }
        return pure.isEmpty ? items : pure
    }
}
