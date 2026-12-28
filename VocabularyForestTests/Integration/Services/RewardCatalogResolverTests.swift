//
//  RewardCatalogResolverTests.swift
//  VocabularyForest
//
//  Created by Yakup Kavak on 25.08.2026.
//

@testable import VocabularyForest
import Testing
import Foundation

// MARK: - CATALOG TEST HELPER

private enum CatalogFixture {

    /// Mirrors the shape of `rewards_config`, including the local/bundle pair that shares an
    /// assetName (`reward-animal-cat` and `reward-animal-cat-bundle`).
    static let json = """
    {
      "id": "rewards_v1",
      "items": [
        {
          "id": "reward-animal-cat",
          "category": "animal",
          "assetName": "Cat",
          "imageSource": "local",
          "localImageName": "Cat"
        },
        {
          "id": "reward-animal-cat-bundle",
          "category": "animal",
          "assetName": "Cat",
          "imageSource": "zip",
          "remoteAssetVersion": 1,
          "remotePath": "assets/animals/cat_bundle_v1.zip"
        },
        {
          "id": "reward-animal-fox-bundle",
          "category": "animal",
          "assetName": "Fox",
          "imageSource": "zip",
          "remoteAssetVersion": 1,
          "remotePath": "assets/animals/fox_bundle_v1.zip",
          "posterIconPath": "assets/icons/animals/fox.png"
        }
      ]
    }
    """

    static func resolver() throws -> RewardCatalogResolver {
        let list = try JSONDecoder().decode(RemoteRewardListModel.self, from: Data(json.utf8))
        return RewardCatalogResolver(items: list.items ?? [])
    }
}

// MARK: - RESOLVER TESTS

@Suite("Reward Catalog Resolver", .tags(.network))
struct RewardCatalogResolverTests {

    @Test("A zip reward resolves to offline storage with a poster of its own")
    func zipRewardResolvesToOfflineStorage() throws {
        let sut = try CatalogFixture.resolver()

        let resolved = sut.resolveAsset(rewardId: "reward-animal-fox-bundle", assetName: "Fox")

        #expect(resolved.assetSource == .offlineStorage)
        #expect(resolved.poster.source == .offlineStorage)
        #expect(resolved.poster.key == RewardRepository.posterName(assetName: "Fox"))
        #expect(resolved.isCatalogBacked)
    }

    @Test("A local reward resolves to the app bundle")
    func localRewardResolvesToAppAssets() throws {
        let sut = try CatalogFixture.resolver()

        let resolved = sut.resolveAsset(rewardId: "reward-animal-cat", assetName: "Cat")

        #expect(resolved.assetSource == .appAssets)
        #expect(resolved.poster.source == .appAssets)
        #expect(resolved.isCatalogBacked)
    }

    @Test("An empty catalog resolves to the bundle but is never catalog backed")
    func emptyCatalogIsNotTrusted() {
        let sut = RewardCatalogResolver(items: [])

        let resolved = sut.resolveAsset(rewardId: "reward-animal-fox-bundle", assetName: "Fox")

        #expect(sut.isEmpty)
        #expect(resolved.assetSource == .appAssets)
        // The restore must not freeze this guess: a bundle asset marked ready would render from
        // an atlas that does not ship in the app and be skipped silently, forever.
        #expect(resolved.isCatalogBacked == false)
    }

    @Test("A reward unknown to a loaded catalog still counts as catalog backed")
    func unknownRewardInLoadedCatalogStaysTrusted() throws {
        let sut = try CatalogFixture.resolver()

        // Legacy bundled entities (e.g. the starter rabbit) never entered the catalog.
        let resolved = sut.resolveAsset(rewardId: nil, assetName: "Rabbit")

        #expect(resolved.assetSource == .appAssets)
        #expect(resolved.isCatalogBacked)
    }

    @Test("The strict lookup picks the bundle variant that shares an assetName")
    func strictLookupIgnoresSharedAssetName() throws {
        let sut = try CatalogFixture.resolver()

        let strict = sut.resolveAsset(forRewardId: "reward-animal-cat-bundle", assetName: "Cat")
        let lenient = sut.resolveAsset(rewardId: nil, assetName: "Cat")

        #expect(strict?.assetSource == .offlineStorage)
        // The assetName fallback cannot tell the two apart, which is why repairs use the id only.
        #expect(lenient.assetSource == .appAssets)
    }

    @Test("The strict lookup returns nil for an unknown reward id")
    func strictLookupReturnsNilForUnknownId() throws {
        let sut = try CatalogFixture.resolver()

        #expect(sut.resolveAsset(forRewardId: "reward-animal-unicorn", assetName: "Unicorn") == nil)
    }
}
