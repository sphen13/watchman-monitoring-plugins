import XCTest
@testable import FolderSizeCore

final class FolderSizeScannerTests: XCTestCase {
    func testReportIncludesLargestDirectoriesInDescendingOrder() throws {
        try withTemporaryDirectory { root in
            let small = root.appendingPathComponent("small")
            let large = root.appendingPathComponent("large")
            try FileManager.default.createDirectory(at: small, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: large, withIntermediateDirectories: true)
            try Data(repeating: 1, count: 2 * 1024).write(to: small.appendingPathComponent("small.bin"))
            try Data(repeating: 1, count: 6 * 1024).write(to: large.appendingPathComponent("large.bin"))

            let configuration = ScanConfiguration(
                roots: [root.path],
                outputPath: root.appendingPathComponent("report.txt").path,
                thresholdKilobytes: 0,
                maxResults: 10
            )

            let scanner = FolderSizeScanner()
            let summary = scanner.scan(configuration: configuration)
            let paths = summary.entries.map(\.path)

            XCTAssertTrue(paths.contains(large.path))
            XCTAssertTrue(paths.contains(small.path))
            XCTAssertLessThan(
                paths.firstIndex(of: large.path)!,
                paths.firstIndex(of: small.path)!
            )
        }
    }

    func testMissingRootIsReportedAsIncompleteScan() throws {
        try withTemporaryDirectory { root in
            let missing = root.appendingPathComponent("missing")
            let configuration = ScanConfiguration(
                roots: [missing.path],
                outputPath: root.appendingPathComponent("report.txt").path,
                thresholdKilobytes: 1,
                maxResults: 10
            )

            let scanner = FolderSizeScanner()
            let summary = scanner.scan(configuration: configuration)
            let report = scanner.render(summary: summary, configuration: configuration)

            XCTAssertEqual(summary.issues.count, 1)
            XCTAssertTrue(report.contains("Scan incomplete: 1 paths could not be read or scanned."))
            XCTAssertTrue(report.contains("Path does not exist: \(missing.path)"))
        }
    }

    func testExcludedPathsAreNotScanned() throws {
        try withTemporaryDirectory { root in
            let included = root.appendingPathComponent("included")
            let excluded = root.appendingPathComponent("excluded")
            try FileManager.default.createDirectory(at: included, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: excluded, withIntermediateDirectories: true)
            try Data(repeating: 1, count: 2 * 1024).write(to: included.appendingPathComponent("included.bin"))
            try Data(repeating: 1, count: 10 * 1024).write(to: excluded.appendingPathComponent("excluded.bin"))

            let configuration = ScanConfiguration(
                roots: [root.path],
                excludes: [excluded.path, "\(excluded.path)/*"],
                outputPath: root.appendingPathComponent("report.txt").path,
                thresholdKilobytes: 0,
                maxResults: 10
            )

            let scanner = FolderSizeScanner()
            let summary = scanner.scan(configuration: configuration)
            let report = scanner.render(summary: summary, configuration: configuration)
            let paths = summary.entries.map(\.path)

            XCTAssertTrue(paths.contains(included.path))
            XCTAssertFalse(paths.contains(excluded.path))
            XCTAssertEqual(summary.excludedPaths, [excluded.path])
            XCTAssertFalse(report.contains("Scan scoped:"))
            XCTAssertFalse(report.contains("Excluded: \(excluded.path)"))
        }
    }

    func testDefaultExcludesSkipCloudAndPrivacyInternals() throws {
        let configuration = ScanConfiguration()

        XCTAssertTrue(configuration.excludes.contains("/Users/*/Library/CloudStorage"))
        XCTAssertTrue(configuration.excludes.contains("/Users/*/Library/Application Support/CloudDocs"))
        XCTAssertTrue(configuration.excludes.contains("/Users/*/Library/Application Support/FileProvider"))
        XCTAssertTrue(configuration.excludes.contains("/Library/Application Support/com.apple.TCC"))
        XCTAssertTrue(configuration.excludes.contains("/Users/*/Library/Application Support/com.apple.TCC"))
        XCTAssertTrue(configuration.excludes.contains("/Users/*/Library/Application Support/CallHistoryDB"))
        XCTAssertTrue(configuration.excludes.contains("/Users/*/Library/Application Support/Knowledge"))
        XCTAssertTrue(configuration.excludes.contains("/Users/*/Library/Application Support/FaceTime"))
        XCTAssertTrue(configuration.excludes.contains("/Users/*/Library/Assistant/SiriVocabulary"))
        XCTAssertTrue(configuration.excludes.contains("/Users/*/Library/Daemon Containers"))
        XCTAssertEqual(configuration.maxReportedIssues, 5)
    }

    func testWritesReportAtomically() throws {
        try withTemporaryDirectory { root in
            let reportURL = root.appendingPathComponent("nested/report.txt")
            let scanner = FolderSizeScanner()

            try scanner.writeReport("hello\n", to: reportURL.path)

            XCTAssertEqual(try String(contentsOf: reportURL, encoding: .utf8), "hello\n")
        }
    }

    private func withTemporaryDirectory(_ body: (URL) throws -> Void) throws {
        let root = URL(fileURLWithPath: "/private/tmp", isDirectory: true)
            .appendingPathComponent("check-folder-sizes-tests")
            .appendingPathComponent(UUID().uuidString)

        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.removeItem(at: root)
        }

        try body(root)
    }
}
