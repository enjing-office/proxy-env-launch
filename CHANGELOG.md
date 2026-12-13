# Changelog

All notable changes to ScopeProxy are documented here.

## [1.1.0] - 2026-12-13

### Improved
- Start target applications directly with `ProcessStartInfo`; remove the temporary CMD launcher file.
- Improve Windows command-line argument quoting, including spaces, embedded quotes, and trailing backslashes.
- Clear inherited proxy variables before applying the current system proxy configuration.
- Clear stale `ALL_PROXY` and `FTP_PROXY` variants as well as HTTP(S) proxy variables.
- Support a configurable `-NoProxy` bypass list.
- Generate shortcut command files with PowerShell `-EncodedCommand` to avoid command-line quoting and Unicode path issues.
- Validate application paths before launching or generating shortcuts.
- Refresh project documentation and introduce the ScopeProxy product name.

## [1.0.0]

- Initial PowerShell-based application proxy launcher.
- Read the current user's Windows system proxy settings.
- Support status, launch, shell, and shortcut commands.
