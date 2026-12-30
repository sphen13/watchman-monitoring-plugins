import Foundation
import FolderSizeCore

enum CommandLineError: Error, CustomStringConvertible {
    case missingValue(String)
    case invalidNumber(String, String)
    case unknownArgument(String)

    var description: String {
        switch self {
        case .missingValue(let argument):
            return "Missing value for \(argument)"
        case .invalidNumber(let argument, let value):
            return "Invalid number for \(argument): \(value)"
        case .unknownArgument(let argument):
            return "Unknown argument: \(argument)"
        }
    }
}

func parseArguments(_ arguments: [String]) throws -> ScanConfiguration {
    var configuration = ScanConfiguration()
    var roots: [String] = []
    var excludes: [String] = []
    var index = 0

    while index < arguments.count {
        let argument = arguments[index]

        func nextValue() throws -> String {
            let valueIndex = index + 1
            guard valueIndex < arguments.count else {
                throw CommandLineError.missingValue(argument)
            }
            index = valueIndex
            return arguments[valueIndex]
        }

        switch argument {
        case "--output":
            configuration.outputPath = try nextValue()
        case "--progress-output":
            let value = try nextValue()
            configuration.progressPath = value == "none" ? nil : value
        case "--progress-interval":
            let value = try nextValue()
            guard let number = Int(value) else {
                throw CommandLineError.invalidNumber(argument, value)
            }
            configuration.progressUpdateInterval = number
        case "--threshold-kb":
            let value = try nextValue()
            guard let number = Int64(value) else {
                throw CommandLineError.invalidNumber(argument, value)
            }
            configuration.thresholdKilobytes = number
        case "--max-results":
            let value = try nextValue()
            guard let number = Int(value) else {
                throw CommandLineError.invalidNumber(argument, value)
            }
            configuration.maxResults = number
        case "--max-reported-issues":
            let value = try nextValue()
            guard let number = Int(value) else {
                throw CommandLineError.invalidNumber(argument, value)
            }
            configuration.maxReportedIssues = number
        case "--root":
            roots.append(try nextValue())
        case "--exclude":
            excludes.append(try nextValue())
        case "--no-default-excludes":
            configuration.excludes = []
        case "--help", "-h":
            printUsage()
            exit(0)
        default:
            throw CommandLineError.unknownArgument(argument)
        }

        index += 1
    }

    if !roots.isEmpty {
        configuration.roots = roots
    }
    if !excludes.isEmpty {
        configuration.excludes.append(contentsOf: excludes)
    }

    return configuration
}

func printUsage() {
    print("""
    Usage: check-folder-sizes [options]

      --output PATH              Report path. Defaults to /Library/MonitoringClient/PluginSupport/_check_folder_sizes.txt
      --progress-output PATH     Progress path. Use "none" to disable. Defaults to /Library/MonitoringClient/PluginSupport/_check_folder_sizes.progress
      --progress-interval N      Update progress every N directories. Defaults to 500
      --root PATH                Root to scan. May be supplied multiple times. Defaults to /Library, /Applications, /Users, /var
      --exclude PATTERN          Exclude a path pattern. May be supplied multiple times.
      --no-default-excludes      Disable built-in cloud-provider and Apple privacy-data excludes.
      --threshold-kb KB          Minimum folder size to report. Defaults to 5242880
      --max-results COUNT        Maximum folder rows to report. Defaults to 25
      --max-reported-issues N    Maximum skipped path details to include. Defaults to 5
      --help                     Show this help
    """)
}

do {
    let configuration = try parseArguments(Array(CommandLine.arguments.dropFirst()))
    let scanner = FolderSizeScanner()
    let summary = scanner.scan(configuration: configuration)
    let report = scanner.render(summary: summary, configuration: configuration)
    try scanner.writeReport(report, to: configuration.outputPath)
} catch {
    fputs("check-folder-sizes: \(error)\n", stderr)
    exit(1)
}
