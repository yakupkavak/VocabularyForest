#if DEBUG
//
//  LocalRemoteConfigSource.swift
//  VocabularyForest
//
//  Created by Claude on 4.09.2026.
//

import Foundation

// MARK: - CONSTANTS

private extension LocalRemoteConfigSource {
    enum Constants {
        static let dataFolder = "Data"
        static let configFolder = "RemoteConfig"
        static let fileExtension = "json"
    }
}

/// Debug-only switch that serves the JSON files under `Preview Content/Data/RemoteConfig`
/// in place of Firebase Remote Config, keyed by the Remote Config parameter name.
/// Files are read from the host disk through `#filePath`, so they never ship in the app
/// bundle and the switch only takes effect on the simulator. Flip `isEnabled` to `true`
/// to try a config before publishing it to the console.
enum LocalRemoteConfigSource {
    static let isEnabled = false

    static func jsonData(forKey key: String) throws -> Data {
        let fileURL = directory
            .appendingPathComponent(key)
            .appendingPathExtension(Constants.fileExtension)
        return try Data(contentsOf: fileURL)
    }
}

// MARK: - HELPERS

private extension LocalRemoteConfigSource {
    /// `#filePath` points at `Preview Content/Models/<this file>`; the data folder is a sibling.
    static var directory: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent(Constants.dataFolder)
            .appendingPathComponent(Constants.configFolder)
    }
}
#endif
