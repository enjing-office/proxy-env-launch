# proxy-env-launch

把**当前 Windows 系统代理**交给某一个程序，而不是打开虚拟网卡。

Clash、iKuuu、v2rayN、sing-box、Surge 这类客户端打开「系统代理」后，浏览器会走本地端口（常见是 `127.0.0.1:7890`）。Codex 桌面版的云端 WebSocket、以及 git、npm、pip、cargo 这类程序，不读 Windows 系统代理。它们会尝试直连，在需要代理的网络里就会超时、重试。

这个脚本在**启动那一个进程**时读取注册表里的系统代理，并只为它设置：

- `HTTP_PROXY` / `HTTPS_PROXY`
- `NO_PROXY=localhost,127.0.0.1,::1`（本机地址仍然直连）
- `NODE_USE_ENV_PROXY=1`（Node 的 WebSocket 看到后才会走 `HTTPS_PROXY`）

换节点、换地区不用改任何文件：变的是 VPN 后面的服务器，本地端口通常不变。下次启动会重新读注册表，所以客户端如果改了本地端口，也会跟着变。

虚拟网卡仍然适合游戏、UDP，以及完全不看环境变量的程序。这个工具不替代它。

## 用法

在仓库目录打开 PowerShell：

```powershell
# 看现在的系统代理，以及内置预设
powershell -NoProfile -ExecutionPolicy Bypass -File .\proxy-launch.ps1 status

# 启动 Codex / ChatGPT 桌面版
powershell -NoProfile -ExecutionPolicy Bypass -File .\proxy-launch.ps1 launch -Preset codex

# 启动任意程序。系统代理关掉时仍会打开它，并给出警告
powershell -NoProfile -ExecutionPolicy Bypass -File .\proxy-launch.ps1 launch "C:\Path\App.exe"

# 打开一个带代理变量的命令行，给 git / npm / pip / cargo 用
powershell -NoProfile -ExecutionPolicy Bypass -File .\proxy-launch.ps1 shell

# 生成可双击的启动器。生成后的 cmd 会调用本仓库里的脚本
powershell -NoProfile -ExecutionPolicy Bypass -File .\proxy-launch.ps1 shortcut -Preset codex -Out "$env:USERPROFILE\Desktop\启动 Codex.cmd"
```

启动已经在运行的程序不会改它的环境。先从托盘完全退出，再用这里的命令打开。

## 预设

`presets.json` 里可以加自己的程序：

```json
{
  "codex": {
    "target": "%LOCALAPPDATA%\\Microsoft\\WindowsApps\\chatgpt-desktop.exe",
    "description": "ChatGPT / Codex 桌面版"
  }
}
```

`target` 支持 `%LOCALAPPDATA%` 这种环境变量。

## 能解决的场景

| 场景 | 做法 |
| --- | --- |
| Codex 云端连接每次都要重试 | `launch -Preset codex` |
| 某个 exe 不认系统代理，但认 `HTTPS_PROXY` | `launch "路径"` |
| 临时让当前终端里的 git、npm、pip、cargo 走同一个 VPN 端口 | `shell` |
| 换了 VPN 软件或本地端口 | 不用改脚本，系统代理开着即可 |

## 做不到的事

- 系统代理没开、或者只配置了 PAC 自动脚本时，读不到一个明确的本地端口。
- 不处理 UDP、游戏、以及连环境变量也不看的程序。
- `NO_PROXY` 只排除了本机。访问局域网地址（例如 `192.168.x` 或 `10.x`）的子进程仍可能被送进代理。
- 生成的快捷方式记录了本仓库的路径。把仓库挪走之后，重新执行一次 `shortcut`。

## 许可

MIT。与 OpenAI、Codex，以及任何 VPN 客户端都没有从属关系。
