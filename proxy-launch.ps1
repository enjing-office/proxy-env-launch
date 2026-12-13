#Requires -Version 5.1
<#
.SYNOPSIS
  Launch a Windows program with HTTP(S)_PROXY taken from the current system proxy.

.DESCRIPTION
  VPN clients such as Clash, iKuuu, v2rayN and sing-box usually turn on the
  Windows system proxy. Browsers follow it. Many other programs do not, and
  then hang or retry while connecting directly. This script reads that system
  proxy at launch time and hands it to one process only.

  Changing the VPN region does not require editing anything here: the local
  proxy port stays the same. If the client changes that port, the next launch
  picks up the new value from the registry.
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateSet('status', 'launch', 'shell', 'shortcut')]
    [string]$Command = 'status',

    [Parameter(Position = 1, ValueFromRemainingArguments = $true)]
    [string[]]$TargetArgs,

    [string]$Preset,

    [string]$Out
)

$ErrorActionPreference = 'Stop'
$Script:NoProxy = 'localhost,127.0.0.1,::1'

function Get-PresetMap {
    $path = Join-Path $PSScriptRoot 'presets.json'
    if (-not (Test-Path -LiteralPath $path)) {
        return @{}
    }
    $raw = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
    $map = @{}
    foreach ($prop in $raw.PSObject.Properties) {
        $map[$prop.Name] = $prop.Value
    }
    return $map
}

function Expand-TargetPath {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) {
        throw 'Missing target path.'
    }
    return [Environment]::ExpandEnvironmentVariables($Path)
}

function Convert-ProxyToken {
    param([string]$Token)
    $token = $Token.Trim()
    if (-not $token) { return $null }
    if ($token -notmatch '^[a-zA-Z][a-zA-Z0-9+.-]*://') {
        $token = "http://$token"
    }
    $uri = $null
    if (-not [Uri]::TryCreate($token, [UriKind]::Absolute, [ref]$uri)) {
        throw "Cannot parse proxy address: $Token"
    }
    if ($uri.Host -eq '') {
        throw "Proxy address has no host: $Token"
    }
    return $uri.AbsoluteUri.TrimEnd('/')
}

function Get-SystemProxy {
    $reg = Get-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
    $enabled = ($reg.ProxyEnable -eq 1)
    $raw = [string]$reg.ProxyServer
    $result = [pscustomobject]@{
        Enabled = $enabled -and -not [string]::IsNullOrWhiteSpace($raw)
        Raw     = $raw
        Http    = $null
        Https   = $null
    }
    if (-not $result.Enabled) {
        return $result
    }

    $httpToken = $null
    $httpsToken = $null
    if ($raw -match '(?:^|;)\s*https=([^;]+)') { $httpsToken = $Matches[1] }
    if ($raw -match '(?:^|;)\s*http=([^;]+)') { $httpToken = $Matches[1] }
    if (-not $httpToken -and $raw -notmatch '=') {
        $httpToken = $raw
    }
    if (-not $httpsToken) { $httpsToken = $httpToken }
    if (-not $httpToken) { $httpToken = $httpsToken }
    if (-not $httpToken) {
        throw "System proxy is enabled, but ProxyServer is not a usable address: $raw"
    }

    $result.Http = Convert-ProxyToken $httpToken
    $result.Https = Convert-ProxyToken $httpsToken
    return $result
}

function Show-ProxyOffNotice {
    Add-Type -AssemblyName System.Windows.Forms
    [void][System.Windows.Forms.MessageBox]::Show(
        "系统代理是关的，这次仍会直接启动。`r`n账号页面可能打不开。`r`n请先打开 VPN 的系统代理，完全退出 Codex 后再用这个图标启动。",
        'Codex',
        [System.Windows.Forms.MessageBoxButtons]::OK,
        [System.Windows.Forms.MessageBoxIcon]::Warning)
}

function Format-ProxyForDisplay {
    param([string]$UriText)
    if (-not $UriText) { return '' }
    $uri = [Uri]$UriText
    $port = if ($uri.Port -gt 0) { ":$($uri.Port)" } else { '' }
    if ($uri.UserInfo) {
        return "$($uri.Scheme)://***@$($uri.Host)$port"
    }
    return "$($uri.Scheme)://$($uri.Host)$port"
}

function Resolve-LaunchTarget {
    $presets = Get-PresetMap
    if ($Preset) {
        if (-not $presets.ContainsKey($Preset)) {
            $known = ($presets.Keys | Sort-Object) -join ', '
            throw "Unknown preset '$Preset'. Known presets: $known"
        }
        return (Expand-TargetPath $presets[$Preset].target)
    }
    if (-not $TargetArgs -or $TargetArgs.Count -eq 0) {
        throw "Pass a program path, or -Preset <name>."
    }
    return (Expand-TargetPath $TargetArgs[0])
}

function Start-WithProxy {
    param(
        [string]$FilePath,
        [string[]]$Arguments,
        [switch]$KeepShell
    )
    if (-not (Test-Path -LiteralPath $FilePath)) {
        throw "Program not found: $FilePath"
    }

    $proxy = Get-SystemProxy
    if ($proxy.Enabled) {
        Write-Host ("Using system proxy {0}" -f (Format-ProxyForDisplay $proxy.Https))
    }
    else {
        Write-Warning 'System proxy is off. Starting the program with a direct connection.'
        if (-not $KeepShell) {
            Show-ProxyOffNotice
        }
    }

    if ($KeepShell) {
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = Join-Path $env:SystemRoot 'System32\cmd.exe'
        $psi.Arguments = '/k echo HTTP(S)_PROXY and NODE_USE_ENV_PROXY are set for this window only. Close the window to drop them.'
        $psi.UseShellExecute = $false
        if ($proxy.Enabled) {
            $psi.EnvironmentVariables['HTTP_PROXY'] = $proxy.Http
            $psi.EnvironmentVariables['HTTPS_PROXY'] = $proxy.Https
            $psi.EnvironmentVariables['http_proxy'] = $proxy.Http
            $psi.EnvironmentVariables['https_proxy'] = $proxy.Https
            $psi.EnvironmentVariables['NO_PROXY'] = $Script:NoProxy
            $psi.EnvironmentVariables['no_proxy'] = $Script:NoProxy
            $psi.EnvironmentVariables['NODE_USE_ENV_PROXY'] = '1'
        }
        [System.Diagnostics.Process]::Start($psi) | Out-Null
        return
    }

    $argText = ''
    if ($Arguments -and $Arguments.Count -gt 0) {
        $argText = ($Arguments | ForEach-Object {
            if ($_ -match '[\s"]') { '"{0}"' -f ($_ -replace '"', '""') } else { $_ }
        }) -join ' '
    }

    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add('@echo off')
    if ($proxy.Enabled) {
        $lines.Add("set HTTP_PROXY=$($proxy.Http)")
        $lines.Add("set HTTPS_PROXY=$($proxy.Https)")
        $lines.Add("set http_proxy=$($proxy.Http)")
        $lines.Add("set https_proxy=$($proxy.Https)")
        $lines.Add("set NO_PROXY=$Script:NoProxy")
        $lines.Add("set no_proxy=$Script:NoProxy")
        $lines.Add('set NODE_USE_ENV_PROXY=1')
    }
    $lines.Add(('start "" "{0}" {1}' -f $FilePath, $argText))

    $temp = Join-Path ([IO.Path]::GetTempPath()) ("proxy-launch-{0}.cmd" -f [guid]::NewGuid().ToString('n'))
    [IO.File]::WriteAllLines($temp, $lines, [Text.Encoding]::ASCII)
    try {
        $proc = Start-Process -FilePath $temp -PassThru -WindowStyle Hidden
        if ($proc) { $null = $proc.WaitForExit() }
    }
    finally {
        Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue
    }
}

function New-ShortcutCmd {
    param(
        [string]$FilePath,
        [string]$Destination
    )
    $launcher = Join-Path $PSScriptRoot 'proxy-launch.ps1'
    $presetArg = ''
    $targetArg = '"{0}"' -f $FilePath
    if ($Preset) {
        $presetArg = '-Preset {0}' -f $Preset
        $targetArg = ''
    }
    $invoke = 'powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "{0}" launch {1} {2}' -f $launcher, $presetArg, $targetArg
    $content = @('@echo off', $invoke.Trim())
    $parent = Split-Path -Parent $Destination
    if ($parent -and -not (Test-Path -LiteralPath $parent)) {
        New-Item -ItemType Directory -Path $parent | Out-Null
    }
    [IO.File]::WriteAllLines($Destination, $content, [Text.Encoding]::ASCII)
    Write-Host "Wrote $Destination"
}

switch ($Command) {
    'status' {
        $proxy = Get-SystemProxy
        if ($proxy.Enabled) {
            Write-Host ("System proxy: on  {0}" -f (Format-ProxyForDisplay $proxy.Https))
            if ($proxy.Http -ne $proxy.Https) {
                Write-Host ("HTTP proxy:       {0}" -f (Format-ProxyForDisplay $proxy.Http))
            }
        }
        else {
            Write-Host 'System proxy: off'
        }
        Write-Host 'Presets:'
        $presets = Get-PresetMap
        if ($presets.Count -eq 0) {
            Write-Host '  (none)'
        }
        foreach ($name in ($presets.Keys | Sort-Object)) {
            Write-Host ("  {0}  {1}" -f $name, $presets[$name].description)
        }
    }
    'launch' {
        $path = Resolve-LaunchTarget
        $extra = @()
        if (-not $Preset -and $TargetArgs.Count -gt 1) {
            $extra = $TargetArgs[1..($TargetArgs.Count - 1)]
        }
        elseif ($Preset -and $TargetArgs) {
            $extra = $TargetArgs
        }
        Start-WithProxy -FilePath $path -Arguments $extra
    }
    'shell' {
        $cmd = Join-Path $env:SystemRoot 'System32\cmd.exe'
        Start-WithProxy -FilePath $cmd -KeepShell
    }
    'shortcut' {
        if (-not $Out) { throw 'shortcut requires -Out <path.cmd>.' }
        if (-not $Preset) { Resolve-LaunchTarget | Out-Null }
        New-ShortcutCmd -FilePath $(if ($Preset) { '' } else { Resolve-LaunchTarget }) -Destination $Out
    }
}
