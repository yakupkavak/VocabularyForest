//
//  AssetSourceCorrection.swift
//  VocabularyForest
//
//  Created by Yakup Kavak on 25.08.2026.
//

import Foundation

/// Where a stored entity's asset really lives according to the rewards catalog, written when
/// CoreData disagrees with it. A restore that ran without a catalog stores every reward as an
/// app-bundle asset; the entity then renders from an atlas that does not ship in the app and is
/// silently skipped, so the corrected source has to be written back before it can be downloaded.
///
/// Device-local state only: `lastUpdatedDate` is deliberately left untouched so a correction
/// never travels to the cloud as an edit.
struct AssetSourceCorrection: Equatable {
    let rewardId: String
    let assetSource: ImageSourceType
    let poster: RewardAssetReference
    /// Ready only for bundle assets; a downloadable one must be verified on disk first.
    let assetReady: Bool
}
