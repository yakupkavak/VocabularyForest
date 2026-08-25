//
//  RewardCatalogResolver.swift
//  VocabularyForest
//
//  Created by Yakup Kavak on 16.07.2026.
//

import Foundation

/// Resolves asset source information for restored forest entities using the
/// centralized rewards catalog (`rewards_config` on Remote Config).
struct RewardCatalogResolver {

    struct ResolvedAsset {
        let assetSource: ImageSourceType
        let poster: RewardAssetReference
        /// False when the catalog could not be read at all: the app-bundle fallback is then a
        /// guess, and freezing it into CoreData would hide a downloadable reward forever.
        let isCatalogBacked: Bool
    }

    private let itemsById: [String: RemoteRewardModel]
    private let itemsByAssetName: [String: RemoteRewardModel]

    init(items: [RemoteRewardModel]) {
        var byId: [String: RemoteRewardModel] = [:]
        var byAssetName: [String: RemoteRewardModel] = [:]
        for item in items {
            if let id = item.id, byId[id] == nil {
                byId[id] = item
            }
            if let assetName = item.assetName, byAssetName[assetName] == nil {
                byAssetName[assetName] = item
            }
        }
        self.itemsById = byId
        self.itemsByAssetName = byAssetName
    }

    /// True when the catalog carries no entry at all, i.e. Remote Config was unreachable or
    /// the key is unpublished. Callers must not persist a resolution made from an empty catalog.
    var isEmpty: Bool {
        itemsById.isEmpty && itemsByAssetName.isEmpty
    }

    /// Finds the catalog entry for a restored entity. Older cloud records may not
    /// contain a rewardId; in that case we fall back to matching by assetName.
    func catalogItem(rewardId: String?, assetName: String) -> RemoteRewardModel? {
        if let rewardId, let item = itemsById[rewardId] {
            return item
        }
        return itemsByAssetName[assetName]
    }

    /// Resolves where the entity's main asset and poster live. When the reward is
    /// unknown to the catalog we assume it ships within the app bundle.
    func resolveAsset(rewardId: String?, assetName: String) -> ResolvedAsset {
        guard let item = catalogItem(rewardId: rewardId, assetName: assetName),
              let resolved = resolvedAsset(from: item, assetName: assetName) else {
            return ResolvedAsset(
                assetSource: .appAssets,
                poster: RewardAssetReference(key: assetName, source: .appAssets),
                isCatalogBacked: !isEmpty
            )
        }
        return resolved
    }

    /// Strict lookup used when repairing an entity already stored in CoreData: it resolves
    /// through the reward id only, so an assetName shared by a local and a bundle variant
    /// (`reward-animal-cat` / `reward-animal-cat-bundle`) can never pick the wrong one.
    /// Returns nil when the id is unknown, which means "leave the stored value alone".
    func resolveAsset(forRewardId rewardId: String, assetName: String) -> ResolvedAsset? {
        guard let item = itemsById[rewardId] else { return nil }
        return resolvedAsset(from: item, assetName: assetName)
    }
}

// MARK: - HELPERS

private extension RewardCatalogResolver {

    func resolvedAsset(from item: RemoteRewardModel, assetName: String) -> ResolvedAsset? {
        guard let sourceString = item.imageSource,
              let imageSource = ImageSource.convertImageSource(value: sourceString) else {
            return nil
        }

        switch imageSource {
        case .local:
            return ResolvedAsset(
                assetSource: .appAssets,
                poster: RewardAssetReference(key: item.localImageName ?? assetName, source: .appAssets),
                isCatalogBacked: true
            )
        case .remote, .zip:
            return ResolvedAsset(
                assetSource: .offlineStorage,
                poster: RewardAssetReference(
                    key: RewardRepository.posterName(assetName: assetName),
                    source: .offlineStorage
                ),
                isCatalogBacked: true
            )
        }
    }
}
