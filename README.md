# proxy-env-launch

Start one Windows program with the system proxy you already turned on. Leave every other program alone, and leave TUN / virtual adapters off.

用你已经打开的系统代理启动**一个**程序。其他程序保持原样，也不必打开虚拟网卡。

Works with clients that set the Windows system proxy, including Clash, v2rayN, sing-box, Surge, and others. Switching region does not require editing this repo: each launch reads the current registry settings again.

适用于会设置 Windows「系统代理」的客户端。切换节点不用修改配置；每次启动都会重新读取当前注册表设置。

## How it works

The launcher reads `ProxyEnable` and `ProxyServer` from the current Windows user, then starts the target process directly with proxy environment variables:

- `HTTP_PROXY` / `HTTPS_PROXY` (also lowercase variants)
- `NO_PROXY` / `no_proxy` (default: `localhost,127.0.0.1,::1`)
- `NODE_USE_ENV_PROXY=1` for supported Node.js runtimes

It does **not** change Windows' global environment variables or proxy settings. Other already-running applications are not affected. The target process and any child processes it starts inherit the configured environment.

If the Windows system proxy is off, inherited proxy variables are removed from the new process environment so stale user-level settings do not accidentally send traffic to an old proxy. The target still starts directly.

## Usage

Run these commands in PowerShell from the repository directory:

```powershell
# Show proxy status and available presets
powershell -NoProfile -ExecutionPolicy Bypass -File .\proxy-launch.ps1 status

# Launch the configured Codex / ChatGPT Desktop preset
powershell -NoProfile -ExecutionPolicy Bypass -File .\proxy-launch.ps1 launch -Preset codex

# Launch an arbitrary executable (additional arguments are supported)
powershell -NoProfile -ExecutionPolicy Bypass -File .\proxy-launch.ps1 launch "C:\Path\App.exe" --some-flag "argument with spaces"

# Open a CMD window with the same proxy environment
powershell -NoProfile -ExecutionPolicy Bypass -File .\proxy-launch.ps1 shell

# Generate a desktop shortcut command file
powershell -NoProfile -ExecutionPolicy Bypass -File .\proxy-launch.ps1 shortcut -Preset codex -Out "$env:USERPROFILE\Desktop\Codex.cmd"

# Customize the bypass list for one launch / shortcut
powershell -NoProfile -ExecutionPolicy Bypass -File .\proxy-launch.ps1 launch -Preset codex -NoProxy "localhost,127.0.0.1,::1,192.168.0.0/16"
```

Quit the target application completely before launching it again. An already-running process keeps the environment it was started with.

### Presets

Edit `presets.json` to add frequently used applications. Environment variables such as `%LOCALAPPDATA%` are expanded automatically.

### V1.1 changes

- Starts programs directly with `ProcessStartInfo`; no temporary CMD launcher file is created.
- Correctly quotes Windows command-line arguments, including spaces, quotes, and trailing backslashes.
- Clears inherited proxy variables when the system proxy is off, preventing stale settings from being reused.
- Clears inherited `ALL_PROXY`, `FTP_PROXY`, and their lowercase variants before applying the current configuration.
- Makes `NO_PROXY` configurable with `-NoProxy`.
- Generates shortcuts with PowerShell `-EncodedCommand`, avoiding CMD quoting and Unicode path issues.
- Checks the target path before launch and before creating a shortcut.

## Limits

- A PAC script alone does not provide a single host and port for this launcher to use.
- UDP, games, and applications that ignore proxy environment variables may still need a virtual adapter or their own proxy configuration.
- `NO_PROXY` defaults to loopback only. Add LAN ranges explicitly if you want them bypassed; CIDR support depends on the application.
- `NODE_USE_ENV_PROXY` is honored only by compatible Node.js versions and applications using Node's supported proxy-aware networking APIs.
- A generated shortcut stores the path to this repository. If you move the repository, generate the shortcut again.

## 许可

MIT. Not affiliated with OpenAI, Codex, or any VPN client.

MIT 许可。与 OpenAI、Codex 以及任何 VPN 客户端都没有从属关系。
