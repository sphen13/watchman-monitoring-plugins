# Large Folders

Reports the largest 25 folders within certain user locations.  Updated daily.

## Swift collector

This plugin is being migrated from a shell `du` collector to a signed Swift
command-line collector so MDM can grant Full Disk Access to one stable binary.

Build the payload binary before packaging:

```bash
Plugins/macOS/_check_folder_sizes/build-swift
```

The build helper creates a universal binary with these deployment targets:

- Intel: macOS 10.15+
- Apple Silicon: macOS 11.0+

To sign the binary for PPPC deployment:

```bash
CODESIGN_IDENTITY="Developer ID Application: Example Org (TEAMID)" Plugins/macOS/_check_folder_sizes/build-swift
```

After signing, capture the designated requirement for the PPPC profile:

```bash
codesign -dr - Plugins/macOS/_check_folder_sizes/payload/Library/MonitoringClient/PluginSupport/check-folder-sizes
```

Grant `SystemPolicyAllFiles` / Full Disk Access to the signed binary in MDM.
The LaunchDaemon runs `/Library/MonitoringClient/PluginSupport/check-folder-sizes`
directly and writes the existing Watchman report file:
`/Library/MonitoringClient/PluginSupport/_check_folder_sizes.txt`.

While a scan is running, progress is written to:
`/Library/MonitoringClient/PluginSupport/_check_folder_sizes.progress`.
This file shows the collector PID, directory/file counters, and the current path
being scanned.

By default the Swift collector excludes user cloud-provider roots that can be
extremely large or slow to traverse, plus Apple privacy-data internals that
usually add noise rather than useful cleanup signal:

- `/Users/*/Library/CloudStorage`
- `/Users/*/Library/Mobile Documents`
- `/Users/*/Library/Application Support/CloudDocs`
- `/Users/*/Library/Application Support/FileProvider`
- `/Library/Application Support/com.apple.TCC`
- `/Users/*/Library/Application Support/com.apple.TCC`
- `/Users/*/Library/Application Support/CallHistoryDB`
- `/Users/*/Library/Application Support/CallHistoryTransactions`
- `/Users/*/Library/Application Support/Knowledge`
- `/Users/*/Library/Application Support/FaceTime`
- `/Users/*/Library/Assistant/SiriVocabulary`
- `/Users/*/Library/Daemon Containers`

Additional path patterns can be skipped with `--exclude PATTERN`. Use
`--no-default-excludes` only when intentionally testing cloud-provider trees.
