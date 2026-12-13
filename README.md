# proxy-env-launch

Start one Windows program with the system proxy you already turned on. Leave every other program alone, and leave TUN / virtual adapters off.

用你已经打开的系统代理启动**一个**程序。其他程序保持原样，也不必打开虚拟网卡。

Works with any client that sets the Windows system proxy: Clash, iKuuu, v2rayN, sing-box, Surge, and others. Switching region does not require editing this repo. The next launch reads the registry again.

适用于所有会打开 Windows「系统代理」的客户端。换地区不用改这里的文件，下次启动会重新读取注册表。

## English

Browsers follow the Windows system proxy. A lot of other software does not. Codex Desktop's cloud WebSocket, and tools such as git, npm, pip, and cargo, connect directly and then time out on networks that need a proxy.

This script reads `ProxyEnable` and `ProxyServer` from the current user, turns a bare `127.0.0.1:7890` into `http://127.0.0.1:7890`, and sets these variables for the new process only:

- `HTTP_PROXY` and `HTTPS_PROXY`
- `NO_PROXY=localhost,127.0.0.1,::1`
- `NODE_USE_ENV_PROXY=1`, which is what Codex checks before it sends a `wss:` connection through `HTTPS_PROXY`

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\proxy-launch.ps1 status
powershell -NoProfile -ExecutionPolicy Bypass -File .\proxy-launch.ps1 launch -Preset codex
powershell -NoProfile -ExecutionPolicy Bypass -File .\proxy-launch.ps1 launch "C:\Path\App.exe"
powershell -NoProfile -ExecutionPolicy Bypass -File .\proxy-launch.ps1 shell
powershell -NoProfile -ExecutionPolicy Bypass -File .\proxy-launch.ps1 shortcut -Preset codex -Out "$env:USERPROFILE\Desktop\Codex.cmd"
```

Quit the program completely before launching it again. An already running process keeps the environment it was started with.

If the system proxy is off, the program still starts, and a dialog says so.

### Limits

- A PAC script alone does not yield a host and port, so there is nothing to copy.
- UDP, games, and programs that ignore environment variables still need a virtual adapter.
- `NO_PROXY` covers loopback only. Traffic to LAN addresses can still enter the proxy.
- A generated shortcut stores the path of this repo. Move the repo, then run `shortcut` again.

## 中文

浏览器会走 Windows 系统代理。很多别的程序不会。Codex 桌面版的云端 WebSocket，以及 git、npm、pip、cargo，会自己直连；在必须走代理的网络里，就会超时并反复重试。

本脚本只读取当前用户注册表里的 `ProxyEnable` 和 `ProxyServer`。像 `127.0.0.1:7890` 这种没写协议的地址，会补成 `http://127.0.0.1:7890`。然后只给新启动的那一个进程设置：

- `HTTP_PROXY` 和 `HTTPS_PROXY`
- `NO_PROXY=localhost,127.0.0.1,::1`，本机地址仍直连
- `NODE_USE_ENV_PROXY=1`。Codex 只有看到这个值，才会让 `wss:` 走 `HTTPS_PROXY`

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\proxy-launch.ps1 status
powershell -NoProfile -ExecutionPolicy Bypass -File .\proxy-launch.ps1 launch -Preset codex
powershell -NoProfile -ExecutionPolicy Bypass -File .\proxy-launch.ps1 launch "C:\Path\App.exe"
powershell -NoProfile -ExecutionPolicy Bypass -File .\proxy-launch.ps1 shell
powershell -NoProfile -ExecutionPolicy Bypass -File .\proxy-launch.ps1 shortcut -Preset codex -Out "$env:USERPROFILE\Desktop\Codex.cmd"
```

已经开着的程序不会改环境。先从托盘完全退出，再用这里的命令打开。系统代理关着时，程序仍会启动，并弹出说明。

把常用程序写进 `presets.json`。`target` 里可以写 `%LOCALAPPDATA%` 这类变量。

### 做不到的事

- 只配置了 PAC 自动脚本时，注册表里没有可复制的主机和端口。
- UDP、游戏，以及完全不看环境变量的程序，仍要使用虚拟网卡。
- `NO_PROXY` 只排除了本机。访问局域网地址的子进程仍可能进入代理。
- 生成的快捷方式记下了本仓库的路径。移动仓库后，重新执行一次 `shortcut`。

## License

MIT. Not affiliated with OpenAI, Codex, or any VPN client.

MIT 许可。与 OpenAI、Codex 以及任何 VPN 客户端都没有从属关系。
