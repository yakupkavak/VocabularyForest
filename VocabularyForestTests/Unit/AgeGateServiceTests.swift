//
//  AgeGateServiceTests.swift
//  VocabularyForest
//
//  Created by Yakup Kavak on 07.12.2026.
//

@testable import VocabularyForest
import Foundation
import Testing

struct AgeGateServiceTests {

    @Test func unknownAgeIsTreatedAsChild() {
        #expect(AgeGateService.isChild(birthYear: nil, currentYear: 2026))
    }

    @Test func underThirteenIsChild() {
        #expect(AgeGateService.isChild(birthYear: 2016, currentYear: 2026))
    }

    @Test func yearTurningThirteenIsStillChildBecauseBirthdayIsUnknown() {
        #expect(AgeGateService.isChild(birthYear: 2013, currentYear: 2026))
    }

    @Test func fourteenAndOlderIsNotChild() {
        #expect(!AgeGateService.isChild(birthYear: 2012, currentYear: 2026))
        #expect(!AgeGateService.isChild(birthYear: 1990, currentYear: 2026))
    }

    @Test func savedYearClearsTheGate() throws {
        let defaults = try #require(UserDefaults(suiteName: "AgeGateServiceTests"))
        defaults.removePersistentDomain(forName: "AgeGateServiceTests")
        let service = AgeGateService(defaults: defaults)
        #expect(service.needsAgeGate)

        service.saveBirthYear(1995)

        #expect(!service.needsAgeGate)
        #expect(!service.isChildOrUnknown)
    }
}
