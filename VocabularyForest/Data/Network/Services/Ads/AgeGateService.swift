//
//  AgeGateService.swift
//  VocabularyForest
//
//  Created by Yakup Kavak on 07.12.2026.
//

import Foundation
import GoogleMobileAds

protocol AgeGateServiceProtocol: AnyObject {
    /// True until the user picks a birth year; the age popup must run before the first ad.
    var needsAgeGate: Bool { get }
    /// Unknown age counts as a child, so ads stay child-directed until a year is saved.
    var isChildOrUnknown: Bool { get }
    /// Stores the year on this device only and re-applies the ad request configuration.
    func saveBirthYear(_ year: Int)
    /// Tags every following ad request for the stored age. Call before the Mobile Ads SDK starts.
    func applyAdRequestConfiguration()
}

// MARK: - CONSTANTS

extension AgeGateService {
    enum Constants {
        static let birthYearKey = "birthYear"
        /// COPPA limit: under 13 is a child.
        static let childAgeLimit = 13
        /// Oldest year offered in the popup's list.
        static let oldestBirthYear = 1920
    }
}

/// Google Play's Families policy treats an app whose target audience is "all ages" as mixed
/// audience and requires a neutral age screen so children only get child-directed ads. The year
/// is asked once, right before the first rewarded ad, and never leaves the device.
final class AgeGateService {

    // MARK: - PROPERTIES

    private let defaults: UserDefaults
    private let calendar: Calendar

    // MARK: - INIT

    init(defaults: UserDefaults = .standard, calendar: Calendar = .current) {
        self.defaults = defaults
        self.calendar = calendar
    }

    /// The birthday is unknown, so the year someone turns 13 still counts as a child
    /// (born 2013 in 2026). A missing year also counts as a child.
    static func isChild(birthYear: Int?, currentYear: Int) -> Bool {
        guard let birthYear else { return true }
        return currentYear - birthYear <= Constants.childAgeLimit
    }
}

// MARK: - PROTOCOL CONFORMANCE

extension AgeGateService: AgeGateServiceProtocol {

    var needsAgeGate: Bool {
        storedBirthYear == nil
    }

    var isChildOrUnknown: Bool {
        Self.isChild(birthYear: storedBirthYear, currentYear: calendar.component(.year, from: Date()))
    }

    func saveBirthYear(_ year: Int) {
        defaults.set(year, forKey: Constants.birthYearKey)
        applyAdRequestConfiguration()
    }

    func applyAdRequestConfiguration() {
        let configuration = MobileAds.shared.requestConfiguration
        // nil = unspecified: an adult's requests are no longer forced into child-directed treatment.
        configuration.tagForChildDirectedTreatment = isChildOrUnknown ? NSNumber(value: true) : nil
        // The app appeals to children too, so adults stay on general-audience ads as well.
        configuration.maxAdContentRating = .general
    }
}

// MARK: - HELPERS

private extension AgeGateService {

    var storedBirthYear: Int? {
        defaults.object(forKey: Constants.birthYearKey) as? Int
    }
}
