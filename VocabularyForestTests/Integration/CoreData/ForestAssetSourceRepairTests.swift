//
//  ForestAssetSourceRepairTests.swift
//  VocabularyForest
//
//  Created by Yakup Kavak on 25.08.2026.
//

@testable import VocabularyForest
import Testing
import Foundation

// MARK: - ASSET SOURCE REPAIR TESTS

/// A restore that ran while the rewards catalog was unreachable stores every reward as an app
/// bundle asset. For a reward that only exists as a downloadable bundle (Fox, Samoyed) the scene
/// then looks for an atlas the app does not ship and skips the entity silently, so the stored
/// source has to be repairable after the fact.
@Suite("Forest Data Manager - Asset Source Repair", .tags(.database))
@MainActor
struct ForestAssetSourceRepairTests: ForestTestHelperProtocol {

    var sut: ForestDataManagerProtocol
    let inMemoryCoreData = CoreDataManager(inMemory: true)

    private let rewardId = "reward-animal-fox-bundle"
    private let assetName = "Fox"

    init() {
        self.sut = ForestDataManager(
            mainContext: inMemoryCoreData.viewContext,
            backgroundContext: inMemoryCoreData.backgroundContext
        )
    }

    @Test("A bundle reward stored as an app asset is moved to offline storage and re-queued")
    func repairsWronglyStoredSource() throws {
        createForest()
        try claimFoxStoredAsAppAsset()

        let brokenAnimal = try #require(fetchFox())
        #expect(brokenAnimal.assetSource == .appAssets)
        #expect(brokenAnimal.assetReady, "An app asset is always considered ready, which is what hides the entity")

        let result = sut.correctAssetSources([foxCorrection], contextType: .main)

        let repairedAnimal = try #require(fetchFox())
        #expect(result.data == true)
        #expect(repairedAnimal.assetSource == .offlineStorage)
        #expect(repairedAnimal.poster.key == RewardRepository.posterName(assetName: assetName))
        #expect(repairedAnimal.poster.source == .offlineStorage)
        // Not ready yet: the bundle still has to be verified on disk, which is what puts the
        // entity into the hydration queue.
        #expect(repairedAnimal.assetReady == false)
    }

    @Test("Repairing an already correct entity writes nothing")
    func repairIsIdempotent() throws {
        createForest()
        try claimFoxStoredAsAppAsset()

        _ = sut.correctAssetSources([foxCorrection], contextType: .main)
        let secondResult = sut.correctAssetSources([foxCorrection], contextType: .main)

        #expect(secondResult.status == .success)
        #expect(secondResult.data == false, "A repeated pass must not touch CoreData again")
    }

    @Test("A correction for another reward leaves the entity alone")
    func repairMatchesOnRewardId() throws {
        createForest()
        try claimFoxStoredAsAppAsset()

        let otherCorrection = AssetSourceCorrection(
            rewardId: "reward-animal-samoyed-bundle",
            assetSource: .offlineStorage,
            poster: RewardAssetReference(key: "Samoyed_poster", source: .offlineStorage),
            assetReady: false
        )
        let result = sut.correctAssetSources([otherCorrection], contextType: .main)

        let animal = try #require(fetchFox())
        #expect(result.data == false)
        #expect(animal.assetSource == .appAssets)
    }
}

// MARK: - HELPERS

private extension ForestAssetSourceRepairTests {

    var foxCorrection: AssetSourceCorrection {
        AssetSourceCorrection(
            rewardId: rewardId,
            assetSource: .offlineStorage,
            poster: RewardAssetReference(key: RewardRepository.posterName(assetName: assetName), source: .offlineStorage),
            assetReady: false
        )
    }

    /// Reproduces what a catalog-less restore writes: a downloadable reward stored as a bundle asset.
    func claimFoxStoredAsAppAsset() throws {
        let reward = ReadyRewardModel(
            id: rewardId,
            category: .animal,
            rewardCount: 1,
            displayName: RemoteLocalizedText(tr: "Tilki", en: "Fox"),
            assetSource: RewardAssetReference(key: assetName, source: .appAssets),
            posterImage: RewardAssetReference(key: assetName, source: .appAssets)
        )
        try sut.claimReward(model: reward, contextType: .main)
    }

    func fetchFox() -> AnimalModel? {
        sut.fetchSafeForest(contextType: .main).data?.animals.first { $0.rewardId == rewardId }
    }
}
