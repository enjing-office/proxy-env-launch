#Requires -Version 5.1
<#
.SYNOPSIS
  ScopeProxy: launch a Windows program with the current system proxy.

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

    [string]$Out,

    [string]$NoProxy = 'localhost,127.0.0.1,::1'
)

$ErrorActionPreference = 'Stop'
$Script:Version = '1.1.0'
$Script:NoProxy = if ($null -eq $NoProxy) { '' } else { $NoProxy.Trim() }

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
        throw "System proxy is enabled, but ProxyServer is not a usable HTTP(S) address: $raw"
    }

    $result.Http = Convert-ProxyToken $httpToken
    $result.Https = Convert-ProxyToken $httpsToken
    return $result
}

function Show-ProxyOffNotice {
    Add-Type -AssemblyName System.Windows.Forms
    $message = "系统代理是关的，这次仍会直接启动。" + [Environment]::NewLine +
        "账号页面可能打不开。" + [Environment]::NewLine +
        "请先打开 VPN 的系统代理，完全退出目标程序后再启动。"
    [void][System.Windows.Forms.MessageBox]::Show(
        $message,
        'ScopeProxy',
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

function ConvertTo-WindowsArgument {
    param([AllowEmptyString()][string]$Argument)

    if ($null -eq $Argument) { $Argument = '' }
    if ($Argument.Length -gt 0 -and $Argument -notmatch '[\s"]') {
        return $Argument
    }

    # Quote according to the Windows C-runtime command-line parsing rules.
    # Backslashes immediately before a quote are doubled; trailing backslashes
    # are doubled so they do not escape the closing quote.
    $builder = New-Object System.Text.StringBuilder
    [void]$builder.Append('"')
    $backslashCount = 0

    foreach ($character in $Argument.ToCharArray()) {
        if ($character -eq [char]'\') {
            $backslashCount++
            continue
        }

        if ($character -eq [char]'"') {
            if ($backslashCount -gt 0) {
                [void]$builder.Append(('\' * (2 * $backslashCount)))
            }
            [void]$builder.Append('\')
            [void]$builder.Append('"')
        }
        else {
            if ($backslashCount -gt 0) {
                [void]$builder.Append(('\' * $backslashCount))
            }
            [void]$builder.Append($character)
        }
        $backslashCount = 0
    }

    if ($backslashCount -gt 0) {
        [void]$builder.Append(('\' * (2 * $backslashCount)))
    }
    [void]$builder.Append('"')
    return $builder.ToString()
}

function Set-ProcessProxyEnvironment {
    param(
        [System.Diagnostics.ProcessStartInfo]$StartInfo,
        [pscustomobject]$Proxy,
        [string]$BypassList
    )

    $environment = $StartInfo.EnvironmentVariables

    # Remove inherited proxy settings first. This prevents an old user-level
    # environment variable from silently overriding the current system choice.
    $proxyVariableNames = @(
        'HTTP_PROXY', 'HTTPS_PROXY', 'http_proxy', 'https_proxy',
        'ALL_PROXY', 'all_proxy', 'FTP_PROXY', 'ftp_proxy',
        'NO_PROXY', 'no_proxy', 'NODE_USE_ENV_PROXY'
    )
    foreach ($name in $proxyVariableNames) {
        $environment.Remove($name)
    }

    if ($Proxy.Enabled) {
        $environment['HTTP_PROXY'] = $Proxy.Http
        $environment['HTTPS_PROXY'] = $Proxy.Https
        $environment['http_proxy'] = $Proxy.Http
        $environment['https_proxy'] = $Proxy.Https
        if (-not [string]::IsNullOrWhiteSpace($BypassList)) {
            $environment['NO_PROXY'] = $BypassList
            $environment['no_proxy'] = $BypassList
        }
        $environment['NODE_USE_ENV_PROXY'] = '1'
    }
}

function Start-WithProxy {
    param(
        [string]$FilePath,
        [string[]]$Arguments,
        [switch]$KeepShell
    )

    if (-not $KeepShell -and -not (Test-Path -LiteralPath $FilePath -PathType Leaf)) {
        throw "Program not found or not a file: $FilePath. Check the path or update presets.json."
    }

    $proxy = Get-SystemProxy
    if ($proxy.Enabled) {
        Write-Host ("Using system proxy {0}" -f (Format-ProxyForDisplay $proxy.Https))
    }
    else {
        Write-Warning 'System proxy is off. Inherited proxy environment variables will be cleared; starting directly.'
        if (-not $KeepShell) {
            Show-ProxyOffNotice
        }
    }

    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.UseShellExecute = $false

    if ($KeepShell) {
        $psi.FileName = Join-Path $env:SystemRoot 'System32\cmd.exe'
        $psi.Arguments = '/k echo Proxy environment is configured for this window only. Close the window to discard it.'
    }
    else {
        $psi.FileName = $FilePath
        if ($Arguments -and $Arguments.Count -gt 0) {
            $argText = ($Arguments | ForEach-Object {
                ConvertTo-WindowsArgument -Argument $_
            }) -join ' '
            $psi.Arguments = $argText
        }
    }

    Set-ProcessProxyEnvironment -StartInfo $psi -Proxy $proxy -BypassList $Script:NoProxy
    [System.Diagnostics.Process]::Start($psi) | Out-Null
}

function ConvertTo-PowerShellLiteral {
    param([string]$Value)
    return "'" + $Value.Replace("'", "''") + "'"
}

function New-ShortcutCmd {
    param(
        [string]$FilePath,
        [string]$Destination
    )

    $launcher = Join-Path $PSScriptRoot 'proxy-launch.ps1'
    $invoke = '& ' + (ConvertTo-PowerShellLiteral $launcher) + ' launch'
    if ($Preset) {
        $invoke += ' -Preset ' + (ConvertTo-PowerShellLiteral $Preset)
    }
    else {
        $invoke += ' ' + (ConvertTo-PowerShellLiteral $FilePath)
    }
    $invoke += ' -NoProxy ' + (ConvertTo-PowerShellLiteral $Script:NoProxy)

    # EncodedCommand keeps paths, quotes, Unicode, and CMD metacharacters out
    # of the generated .cmd command line.
    $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($invoke))
    $content = @(
        '@echo off',
        ('powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -EncodedCommand ' + $encoded)
    )

    $parent = Split-Path -Parent $Destination
    if ($parent -and -not (Test-Path -LiteralPath $parent)) {
        New-Item -ItemType Directory -Path $parent | Out-Null
    }
    [IO.File]::WriteAllLines($Destination, $content, [Text.Encoding]::ASCII)
    Write-Host "Wrote $Destination"
}

switch ($Command) {
    'status' {
        Write-Host ("ScopeProxy v{0}" -f $Script:Version)
        Write-Host 'Your Proxy. Your Scope.'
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
        Write-Host ("NO_PROXY: {0}" -f $(if ($Script:NoProxy) { $Script:NoProxy } else { '(empty)' }))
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
        $shortcutTarget = Resolve-LaunchTarget
        if (-not (Test-Path -LiteralPath $shortcutTarget -PathType Leaf)) {
            throw "Program not found or not a file: $shortcutTarget. Check the path or update presets.json."
        }
        New-ShortcutCmd -FilePath $shortcutTarget -Destination $Out
    }
}
