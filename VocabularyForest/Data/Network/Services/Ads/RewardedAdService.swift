//
//  RewardedAdService.swift
//  VocabularyForest
//
//  Created by Yakup Kavak on 24.08.2026.
//

import Foundation
import GoogleMobileAds
import UIKit

protocol RewardedAdServiceProtocol: AnyObject {
    /// Loads the next ad ahead of time so it is ready when an ad-gated offer appears.
    func preloadAd()
    /// Presents a rewarded ad and reports on the main thread whether the user earned the reward.
    func showRewardedAd(completion: @escaping (Bool) -> Void)
}

/// AdMob-backed rewarded ad flow: preload, present from the key window's root,
/// report the earned reward once the ad is dismissed, then preload the next one.
final class AdMobRewardedAdService: NSObject {

    // MARK: - PROPERTIES

    private var rewardedAd: RewardedAd?
    private var isLoading = false
    private var rewardEarned = false
    private var pendingCompletion: ((Bool) -> Void)?
}

// MARK: - PROTOCOL CONFORMANCE

extension AdMobRewardedAdService: RewardedAdServiceProtocol {

    func preloadAd() {
        guard rewardedAd == nil, !isLoading else { return }
        isLoading = true
        RewardedAd.load(with: AppConfig.rewardedAdUnitID, request: Request()) { [weak self] ad, _ in
            guard let self else { return }
            Task { @MainActor in
                self.isLoading = false
                self.rewardedAd = ad
                self.rewardedAd?.fullScreenContentDelegate = self
            }
        }
    }

    func showRewardedAd(completion: @escaping (Bool) -> Void) {
        DispatchQueue.main.async {
            guard let ad = self.rewardedAd, let rootViewController = Self.activeRootViewController else {
                // Not ready yet: report failure so the caller keeps its offer open,
                // and warm up an ad for the next attempt.
                self.preloadAd()
                completion(false)
                return
            }
            self.rewardEarned = false
            self.pendingCompletion = completion
            ad.present(from: rootViewController) { [weak self] in
                self?.rewardEarned = true
            }
        }
    }
}

// MARK: - FULL SCREEN CONTENT DELEGATE

extension AdMobRewardedAdService: FullScreenContentDelegate {

    func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) {
        finishPresentation(rewarded: false)
    }

    func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) {
        finishPresentation(rewarded: rewardEarned)
    }
}

// MARK: - HELPERS

private extension AdMobRewardedAdService {

    /// A rewarded ad instance can only be presented once; drop it and load the next.
    /// The completion runs after dismissal so the reward UI never appears under the ad.
    func finishPresentation(rewarded: Bool) {
        rewardedAd = nil
        let completion = pendingCompletion
        pendingCompletion = nil
        preloadAd()
        DispatchQueue.main.async { completion?(rewarded) }
    }

    /// The protocol hides UIKit from callers, so the presenting controller is
    /// resolved here from the foreground scene's key window.
    static var activeRootViewController: UIViewController? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }?
            .windows.first { $0.isKeyWindow }?
            .rootViewController
    }
}
