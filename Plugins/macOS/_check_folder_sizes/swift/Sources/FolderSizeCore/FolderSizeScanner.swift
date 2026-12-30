import Darwin
import Foundation

public struct ScanConfiguration: Equatable {
    public var roots: [String]
    public var excludes: [String]
    public var outputPath: String
    public var progressPath: String?
    public var progressUpdateInterval: Int
    public var thresholdKilobytes: Int64
    public var maxResults: Int
    public var maxReportedIssues: Int

    public init(
        roots: [String] = ["/Library", "/Applications", "/Users", "/var"],
        excludes: [String] = [
            "/Users/*/Library/CloudStorage",
            "/Users/*/Library/CloudStorage/*",
            "/Users/*/Library/Mobile Documents",
            "/Users/*/Library/Mobile Documents/*",
            "/Users/*/Library/Application Support/CloudDocs",
            "/Users/*/Library/Application Support/CloudDocs/*",
            "/Users/*/Library/Application Support/FileProvider",
            "/Users/*/Library/Application Support/FileProvider/*",
            "/Library/Application Support/com.apple.TCC",
            "/Library/Application Support/com.apple.TCC/*",
            "/Users/*/Library/Application Support/com.apple.TCC",
            "/Users/*/Library/Application Support/com.apple.TCC/*",
            "/Users/*/Library/Application Support/CallHistoryDB",
            "/Users/*/Library/Application Support/CallHistoryDB/*",
            "/Users/*/Library/Application Support/CallHistoryTransactions",
            "/Users/*/Library/Application Support/CallHistoryTransactions/*",
            "/Users/*/Library/Application Support/Knowledge",
            "/Users/*/Library/Application Support/Knowledge/*",
            "/Users/*/Library/Application Support/FaceTime",
            "/Users/*/Library/Application Support/FaceTime/*",
            "/Users/*/Library/Assistant/SiriVocabulary",
            "/Users/*/Library/Assistant/SiriVocabulary/*",
            "/Users/*/Library/Daemon Containers",
            "/Users/*/Library/Daemon Containers/*"
        ],
        outputPath: String = "/Library/MonitoringClient/PluginSupport/_check_folder_sizes.txt",
        progressPath: String? = "/Library/MonitoringClient/PluginSupport/_check_folder_sizes.progress",
        progressUpdateInterval: Int = 500,
        thresholdKilobytes: Int64 = 5 * 1024 * 1024,
        maxResults: Int = 25,
        maxReportedIssues: Int = 5
    ) {
        self.roots = roots
        self.excludes = excludes
        self.outputPath = outputPath
        self.progressPath = progressPath
        self.progressUpdateInterval = progressUpdateInterval
        self.thresholdKilobytes = thresholdKilobytes
        self.maxResults = maxResults
        self.maxReportedIssues = maxReportedIssues
    }
}

public struct FolderSizeEntry: Equatable {
    public let path: String
    public let kilobytes: Int64

    public init(path: String, kilobytes: Int64) {
        self.path = path
        self.kilobytes = kilobytes
    }
}

public struct ScanIssue: Equatable {
    public let path: String
    public let message: String

    public init(path: String, message: String) {
        self.path = path
        self.message = message
    }
}

public struct ScanSummary: Equatable {
    public let entries: [FolderSizeEntry]
    public let issues: [ScanIssue]
    public let excludedPaths: [String]
    public let scannedRootCount: Int
    public let startedAt: Date
    public let finishedAt: Date

    public init(
        entries: [FolderSizeEntry],
        issues: [ScanIssue],
        excludedPaths: [String],
        scannedRootCount: Int,
        startedAt: Date,
        finishedAt: Date
    ) {
        self.entries = entries
        self.issues = issues
        self.excludedPaths = excludedPaths
        self.scannedRootCount = scannedRootCount
        self.startedAt = startedAt
        self.finishedAt = finishedAt
    }
}

public final class FolderSizeScanner {
    private let fileManager: FileManager
    private var progress = ScanProgress()
    private let resourceKeys: Set<URLResourceKey> = [
        .isDirectoryKey,
        .isSymbolicLinkKey,
        .totalFileAllocatedSizeKey,
        .fileAllocatedSizeKey,
        .fileSizeKey
    ]

    public init(fileManager: FileManager = .default) {
        self.fileManager = fileManager
    }

    public func scan(configuration: ScanConfiguration) -> ScanSummary {
        let startedAt = Date()
        var allEntries: [FolderSizeEntry] = []
        var issues: [ScanIssue] = []
        var excludedPaths: [String] = []
        var scannedRoots = 0
        progress = ScanProgress()
        writeProgress(configuration: configuration, startedAt: startedAt, currentPath: "Starting scan")

        for root in configuration.roots {
            let url = URL(fileURLWithPath: root)
            writeProgress(configuration: configuration, startedAt: startedAt, currentPath: "Scanning \(url.path)")
            guard fileManager.fileExists(atPath: url.path) else {
                issues.append(ScanIssue(path: url.path, message: "Path does not exist"))
                continue
            }

            scannedRoots += 1
            _ = scan(
                url: url,
                configuration: configuration,
                startedAt: startedAt,
                entries: &allEntries,
                issues: &issues,
                excludedPaths: &excludedPaths
            )
        }

        let entries = allEntries
            .sorted { left, right in
                if left.kilobytes == right.kilobytes {
                    return left.path < right.path
                }
                return left.kilobytes > right.kilobytes
            }
            .prefix(configuration.maxResults)

        let summary = ScanSummary(
            entries: Array(entries),
            issues: issues,
            excludedPaths: excludedPaths,
            scannedRootCount: scannedRoots,
            startedAt: startedAt,
            finishedAt: Date()
        )
        writeProgress(configuration: configuration, startedAt: startedAt, currentPath: "Finished scan")
        return summary
    }

    public func render(summary: ScanSummary, configuration: ScanConfiguration) -> String {
        var lines: [String] = []
        lines.append("Largest \(configuration.maxResults) folders over \(humanReadable(kilobytes: configuration.thresholdKilobytes)) as of \(Self.dateFormatter.string(from: summary.startedAt)):")
        lines.append("<tt>")

        if summary.entries.isEmpty {
            lines.append("No folders over threshold were found.")
        } else {
            for entry in summary.entries {
                lines.append("\(humanReadable(kilobytes: entry.kilobytes))\t\(entry.path)")
            }
        }

        if !summary.issues.isEmpty {
            lines.append("")
            lines.append("Scan incomplete: \(summary.issues.count) paths could not be read or scanned.")
            for issue in summary.issues.prefix(configuration.maxReportedIssues) {
                lines.append("\(issue.message): \(issue.path)")
            }
            if summary.issues.count > configuration.maxReportedIssues {
                lines.append("Additional skipped paths: \(summary.issues.count - configuration.maxReportedIssues)")
            }
        }

        lines.append("</tt>")
        return lines.joined(separator: "\n") + "\n"
    }

    public func writeReport(_ report: String, to outputPath: String) throws {
        let outputURL = URL(fileURLWithPath: outputPath)
        let outputDirectory = outputURL.deletingLastPathComponent()
        try fileManager.createDirectory(at: outputDirectory, withIntermediateDirectories: true)

        let temporaryURL = outputDirectory.appendingPathComponent(".\(outputURL.lastPathComponent).tmp")
        try report.write(to: temporaryURL, atomically: true, encoding: .utf8)
        _ = try fileManager.replaceItemAt(outputURL, withItemAt: temporaryURL)
    }

    private func scan(
        url: URL,
        configuration: ScanConfiguration,
        startedAt: Date,
        entries: inout [FolderSizeEntry],
        issues: inout [ScanIssue],
        excludedPaths: inout [String]
    ) -> Int64 {
        if isExcluded(path: url.path, patterns: configuration.excludes) {
            excludedPaths.append(url.path)
            return 0
        }

        let values: URLResourceValues
        do {
            values = try url.resourceValues(forKeys: resourceKeys)
        } catch {
            issues.append(ScanIssue(path: url.path, message: error.localizedDescription))
            return 0
        }

        var totalBytes = allocatedBytes(from: values)

        guard values.isDirectory == true, values.isSymbolicLink != true else {
            progress.filesVisited += 1
            return bytesToKilobytes(totalBytes)
        }

        progress.directoriesVisited += 1
        if progress.directoriesVisited >= progress.nextUpdate {
            progress.nextUpdate = progress.directoriesVisited + max(configuration.progressUpdateInterval, 1)
            writeProgress(configuration: configuration, startedAt: startedAt, currentPath: url.path)
        }

        do {
            let children = try fileManager.contentsOfDirectory(
                at: url,
                includingPropertiesForKeys: Array(resourceKeys),
                options: []
            )

            for child in children {
                totalBytes += scan(
                    url: child,
                    configuration: configuration,
                    startedAt: startedAt,
                    entries: &entries,
                    issues: &issues,
                    excludedPaths: &excludedPaths
                ) * 1024
            }
        } catch {
            issues.append(ScanIssue(path: url.path, message: error.localizedDescription))
        }

        let totalKilobytes = bytesToKilobytes(totalBytes)
        if totalKilobytes > configuration.thresholdKilobytes {
            entries.append(FolderSizeEntry(path: url.path, kilobytes: totalKilobytes))
        }

        return totalKilobytes
    }

    private func isExcluded(path: String, patterns: [String]) -> Bool {
        patterns.contains { pattern in
            fnmatch(pattern, path, 0) == 0
        }
    }

    private func writeProgress(configuration: ScanConfiguration, startedAt: Date, currentPath: String) {
        guard let progressPath = configuration.progressPath else {
            return
        }

        let body = """
        check-folder-sizes progress
        pid: \(ProcessInfo.processInfo.processIdentifier)
        started: \(Self.dateFormatter.string(from: startedAt))
        updated: \(Self.dateFormatter.string(from: Date()))
        directories visited: \(progress.directoriesVisited)
        files visited: \(progress.filesVisited)
        current path: \(currentPath)

        """

        do {
            let progressURL = URL(fileURLWithPath: progressPath)
            try fileManager.createDirectory(at: progressURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try body.write(to: progressURL, atomically: true, encoding: .utf8)
        } catch {
            // Progress is diagnostic only; report generation should continue.
        }
    }

    private struct ScanProgress {
        var directoriesVisited = 0
        var filesVisited = 0
        var nextUpdate = 0
    }

    private func allocatedBytes(from values: URLResourceValues) -> Int64 {
        if let totalFileAllocatedSize = values.totalFileAllocatedSize {
            return Int64(totalFileAllocatedSize)
        }
        if let fileAllocatedSize = values.fileAllocatedSize {
            return Int64(fileAllocatedSize)
        }
        if let fileSize = values.fileSize {
            return Int64(fileSize)
        }
        return 0
    }

    private func bytesToKilobytes(_ bytes: Int64) -> Int64 {
        if bytes <= 0 {
            return 0
        }
        return (bytes + 1023) / 1024
    }

    public func humanReadable(kilobytes: Int64) -> String {
        if kilobytes < 1000 {
            return "\(kilobytes)"
        }

        var value = Double(kilobytes) / 1024.0
        var suffixes = Array("MGT")

        while value >= 1000, suffixes.count > 1 {
            value /= 1024.0
            suffixes.removeFirst()
        }

        return "\(Int(value.rounded()))\(suffixes[0])"
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "EEE MMM d HH:mm:ss z yyyy"
        return formatter
    }()
}
