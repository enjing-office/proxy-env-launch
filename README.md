# ScopeProxy

### Your Proxy. Your Scope.

**ScopeProxy** is a lightweight, application-level proxy launcher for Windows. It reads the Windows system proxy and passes the current proxy settings only to the application you choose to launch.

No global environment-variable changes. No need to enable a TUN adapter just to make a supported desktop application use your existing system proxy.

> **Current version: 1.1.0** · Windows PowerShell 5.1+

## Why ScopeProxy?

Some desktop applications and command-line tools do not consistently follow the Windows system proxy. ScopeProxy bridges that gap by starting a selected process with proxy environment variables.

- **Scoped:** only the launched process and its child processes inherit the injected settings.
- **Automatic:** reads the current proxy address from the current Windows user's Internet Settings registry key each time it launches.
- **Lightweight:** a PowerShell script; no background service or system-wide network changes.
- **Practical:** supports reusable application presets, custom bypass lists, shell sessions, and generated launch shortcuts.

## How it works

1. Enable the system proxy in your VPN / proxy client (for example Clash, v2rayN, sing-box, or Surge).
2. ScopeProxy reads `ProxyEnable` and `ProxyServer` from the current Windows user.
3. It starts the selected application with these environment variables:

   - `HTTP_PROXY` / `HTTPS_PROXY` and lowercase variants
   - `NO_PROXY` / `no_proxy`
   - `NODE_USE_ENV_PROXY=1` for compatible Node.js runtimes

ScopeProxy does not change Windows' global environment variables or system proxy settings. Applications that are already running are not affected.

If the Windows system proxy is off, ScopeProxy removes inherited proxy variables from the new process environment and starts the target directly. This prevents stale user-level proxy variables from being reused accidentally.

## Quick start

Open PowerShell in the repository directory.

### 1. Check the current proxy

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\proxy-launch.ps1 status
```

### 2. Launch the configured Codex / ChatGPT Desktop preset

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\proxy-launch.ps1 launch -Preset codex
```

Quit the application completely before launching it this way. An already-running process keeps the environment it was started with.

### 3. Launch another application

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\proxy-launch.ps1 launch "C:\Path\App.exe" --some-flag "argument with spaces"
```

### 4. Open a proxy-enabled CMD shell

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\proxy-launch.ps1 shell
```

### 5. Generate a desktop launch command

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\proxy-launch.ps1 shortcut -Preset codex -Out "$env:USERPROFILE\Desktop\Codex.cmd"
```

The generated command file stores the path to this repository. If you move the repository, generate the shortcut again.

## Configuration

### Application presets

Edit `presets.json` to add frequently used applications:

```json
{
  "codex": {
    "target": "%LOCALAPPDATA%\\Microsoft\\WindowsApps\\chatgpt-desktop.exe",
    "description": "ChatGPT / Codex Desktop"
  },
  "vscode": {
    "target": "%LOCALAPPDATA%\\Programs\\Microsoft VS Code\\Code.exe",
    "description": "Visual Studio Code"
  }
}
```

Environment variables such as `%LOCALAPPDATA%` are expanded automatically.

### Custom NO_PROXY list

The default bypass list is:

```text
localhost,127.0.0.1,::1
```

Override it for a launch:

```powershell
.\proxy-launch.ps1 launch -Preset codex -NoProxy "localhost,127.0.0.1,::1,192.168.0.0/16"
```

You can also set the list to an empty string if you intentionally want no bypass entries:

```powershell
.\proxy-launch.ps1 launch -Preset codex -NoProxy ""
```

CIDR notation is interpreted by the target application; support varies.

## Commands

| Command | Purpose |
|---|---|
| `status` | Show proxy status, bypass list, and available presets |
| `launch` | Launch an executable with the current proxy environment |
| `shell` | Open a CMD session with the current proxy environment |
| `shortcut` | Generate a reusable `.cmd` launch shortcut |

## Compatibility and limitations

- Requires Windows PowerShell 5.1 or later.
- Works with proxy clients that configure the standard Windows system proxy.
- A PAC script alone does not provide a single proxy host and port for ScopeProxy to pass through.
- UDP applications, games, and software that ignores proxy environment variables may still require a TUN adapter or application-specific proxy configuration.
- `NODE_USE_ENV_PROXY` is honored only by compatible Node.js versions and applications using supported Node.js networking APIs.
- `NO_PROXY` defaults to loopback addresses only. Add LAN addresses or ranges explicitly if needed.
- ScopeProxy configures the launched process and its descendants; it cannot retrofit proxy settings into an already-running application.

## Development

See [CHANGELOG.md](CHANGELOG.md) for release history.

## License

MIT. ScopeProxy is not affiliated with OpenAI, Codex, or any VPN / proxy client.
