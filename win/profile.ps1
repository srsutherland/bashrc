# profile.ps1 -- Windows PowerShell 5.1 and PowerShell 7
# Keep this file ASCII-only: 5.1 reads BOM-less files as ANSI.

# Must come before any other statement in the file
using namespace System.Security.Principal

$__IsAllUsersProfile = $PSCommandPath -like "$PSHOME\*"

# ---------------------------------------------------------------------------
# Elevation check
# ---------------------------------------------------------------------------
function Test-Elevated {
    try {
        $id = [WindowsIdentity]::GetCurrent()
        [WindowsPrincipal]::new($id).IsInRole([WindowsBuiltInRole]::Administrator)
    } catch { $false }
}
$global:__IsAdmin = Test-Elevated

# ---------------------------------------------------------------------------
# Interactive terminal check
# ---------------------------------------------------------------------------
$global:__IsInteractive = (
    $Host.Name -eq 'ConsoleHost' -and 
    [Environment]::UserInteractive -and
    -not ([Environment]::GetCommandLineArgs() -match '^-noni')
)

# ---------------------------------------------------------------------------
# Line editing (PSReadLine, console host only)
# ---------------------------------------------------------------------------
if ($__IsInteractive) {
    Import-Module PSReadLine -ErrorAction SilentlyContinue
    $__psrl = Get-Module PSReadLine
}
if ($__psrl) {
    if (-not $__IsAllUsersProfile) {
        Set-PSReadLineKeyHandler -Key Tab       -Function MenuComplete
        # Up/Down search history for lines starting with what's already typed
        Set-PSReadLineKeyHandler -Key UpArrow   -Function HistorySearchBackward
        Set-PSReadLineKeyHandler -Key DownArrow -Function HistorySearchForward
        Set-PSReadLineOption -HistorySearchCursorMovesToEnd
    }
    # Prompt below is two lines; lets PSReadLine redraw it correctly
    Set-PSReadLineOption -ExtraPromptLineCount 1
    # Part of the prompt PSReadLine turns red on a syntax error
    Set-PSReadLineOption -PromptText $(if ($__IsAdmin) { '# ' } else { '> ' })

    # PSReadLine 2.0.0 (bundled with 5.1) writes every line to the history file.
    # 2.0.4+ skips lines with these words by default; replicate that on older versions.
    # (On 2.0.0, a skipped line is also left out of Up-arrow history for the session.)
    if ($__psrl.Version -lt [version]'2.0.4') {
        Set-PSReadLineOption -AddToHistoryHandler {
            param([string]$line)
            $line -notmatch 'password|asplaintext|token|apikey|secret'
        }
    }
}

# ---------------------------------------------------------------------------
# Navigation
# ---------------------------------------------------------------------------
# cd.. is built in; these go further up
function cd...  { Set-Location ..\.. }
function cd.... { Set-Location ..\..\.. }

# Downloads, honoring folder redirection
function cdd {
    $ddir = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders' `
          -ErrorAction SilentlyContinue).'{374DE290-123F-4565-9164-39C4925E467B}'
    if (-not $ddir) { $ddir = "$HOME\Downloads" }
    Set-Location -LiteralPath $ddir
}

# ---------------------------------------------------------------------------
# Hashes
# ---------------------------------------------------------------------------
function md5    { Get-FileHash -Algorithm MD5    @args } # Throws if FIPS
function sha1   { Get-FileHash -Algorithm SHA1   @args }
function sha256 { Get-FileHash -Algorithm SHA256 @args }

# ---------------------------------------------------------------------------
# Elevation
#   admin            -> new elevated shell in the current folder
#   admin <command>  -> run <command> elevated; window stays open
# Uses the same shell that's running (powershell.exe or pwsh.exe).
# Args containing spaces are single-quoted; avoid double quotes in <command>.
# ---------------------------------------------------------------------------
function global:admin {
    $exe = (Get-Process -Id $PID).Path
    $cmd = ''
    if ($PWD.Provider.Name -eq 'FileSystem') {
        $cmd = "Set-Location -LiteralPath '$($PWD.ProviderPath -replace "'", "''")'; "
    }
    if ($args.Count -gt 0) {
        $cmd += ($args | ForEach-Object {
            $a = "$_"
            if ($a -match '\s') { "'" + ($a -replace "'", "''") + "'" } else { $a }
        }) -join ' '
    }
    $argList = @('-NoExit')
    if ($cmd) { $argList += '-Command', $cmd }
    Start-Process $exe -Verb RunAs -ArgumentList $argList
}

if (-not $__IsAllUsersProfile) {
    $__builtinSudo = Get-Command sudo.exe -CommandType Application -ErrorAction SilentlyContinue
    if (-not $__builtinSudo) {
        Set-Alias -Name su   -Value admin -Scope Global
        Set-Alias -Name sudo -Value admin -Scope Global
    }
}

# ---------------------------------------------------------------------------
# Utilities
# ---------------------------------------------------------------------------
function Show-Version {
    $cv  = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    $os  = $cv.ProductName
    # ProductName still says "Windows 10" on Windows 11; build 22000+ is Win11
    if ([int]$cv.CurrentBuild -ge 22000) { $os = $os -replace 'Windows 10', 'Windows 11' }
    $rel = if ($cv.DisplayVersion) { $cv.DisplayVersion } else { $cv.ReleaseId }

    "PowerShell $($PSVersionTable.PSVersion) ($($PSVersionTable.PSEdition))"
    "$os $rel (build $($cv.CurrentBuild).$($cv.UBR))"
}

function Get-SoftwareVersion {
<#
.SYNOPSIS
  Installed software from the Uninstall registry keys (HKLM 64-bit, HKLM 32-bit, HKCU).
.EXAMPLE
  Get-SoftwareVersion acrobat
.EXAMPLE
  Get-SoftwareVersion 'Adobe*' | ft Name,Version,Arch,ProductCode -a
#>
    [CmdletBinding()]
    param([Parameter(Position = 0)][string]$Name = '*')

    if ($Name -notmatch '[*?]') { $Name = "*$Name*" }
    if (-not [Environment]::Is64BitProcess) {
        Write-Warning '32-bit PowerShell: 64-bit entries are hidden. Use 64-bit PowerShell.'
    }
    $u = 'Microsoft\Windows\CurrentVersion\Uninstall'
    $roots = @(
        @{ Key = "HKLM:\SOFTWARE\$u";             Scope = 'Machine'; Arch = 'x64' }
        @{ Key = "HKLM:\SOFTWARE\WOW6432Node\$u"; Scope = 'Machine'; Arch = 'x86' }
        @{ Key = "HKCU:\SOFTWARE\$u";             Scope = 'User';    Arch = ''    }
    )

    $out = foreach ($r in $roots) {
        if (-not (Test-Path $r.Key)) { continue }
        Get-ItemProperty "$($r.Key)\*" -ea 0 |
          Where-Object { $_.DisplayName -and $_.DisplayName -like $Name } |
          ForEach-Object {
            [pscustomobject]@{
                Name            = $_.DisplayName
                Version         = $_.DisplayVersion
                Arch            = $r.Arch
                Scope           = $r.Scope
                ProductCode     = $(if ($_.PSChildName -match '^\{[0-9A-F-]{36}\}$') { $_.PSChildName })
                Publisher       = $_.Publisher
                InstallDate     = $_.InstallDate
                InstallLocation = $_.InstallLocation
                InstallSource   = $_.InstallSource
                UninstallString = $_.UninstallString
                KeyName         = $_.PSChildName
            }
          }
    }
    $out | Sort-Object Name, Arch
}

function Get-MsiInfo {
<#
.SYNOPSIS
  Reads an .msi or .msp without installing it.
  .msi : name, version, product/upgrade code, platform, languages.
  .msp : name, patch code, and for each target product: product code, version before -> after.
.EXAMPLE
  Get-MsiInfo .\Patch.msp
.EXAMPLE
  (Get-MsiInfo .\Patch.msp).Targets | ft -a
.EXAMPLE
  dir C:\Temp\*.ms? | Get-MsiInfo | ft Type,Name,Version,Path -a
#>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('FullName')][string[]]$Path
    )
    begin {
        $wi = New-Object -ComObject WindowsInstaller.Installer
        function First { @($args | Where-Object { $_ })[0] }   # first non-empty value
    }
    process {
        foreach ($p in $Path) {
            $f = (Resolve-Path -LiteralPath $p -ErrorAction SilentlyContinue).ProviderPath
            if (-not $f) { Write-Error "Not found: $p"; continue }
            $ext = [IO.Path]::GetExtension($f).ToLower()
            $si = $db = $v = $null
            try {
                $si = $wi.SummaryInformation($f, 0)

                if ($ext -eq '.msp') {
                    # Per-target applicability, as Windows Installer itself evaluates it
                    $x = [xml]$wi.ExtractPatchXMLData($f)
                    $targets = foreach ($t in $x.MsiPatch.TargetProduct) {
                        [pscustomobject]@{
                            ProductCode    = $t['TargetProductCode'].InnerText
                            TargetVersion  = $t['TargetVersion'].InnerText
                            Comparison     = $t['TargetVersion'].GetAttribute('ComparisonType')
                            UpdatedVersion = $(if ($t['UpdatedVersion']) { $t['UpdatedVersion'].InnerText })
                            Language       = $t['TargetLanguage'].InnerText
                            UpgradeCode    = $t['UpgradeCode'].InnerText
                        }
                    }
                    # Optional MsiPatchMetadata table (DisplayName, Description, ...)
                    $meta = @{}
                    $db = $wi.OpenDatabase($f, 32)          # 32 = open as patch file, read-only
                    if ($db.TablePersistent('MsiPatchMetadata') -eq 1) {
                        $v = $db.OpenView('SELECT `Property`,`Value` FROM `MsiPatchMetadata`')
                        [void]$v.Execute()
                        while ($r = $v.Fetch()) { $meta[$r.StringData(1)] = $r.StringData(2) }
                        [void]$v.Close()
                    }
                    # Revision Number = patch code, then codes of patches this one obsoletes
                    $codes = [regex]::Matches($si.Property(9), '\{[0-9A-F-]{36}\}', 'IgnoreCase') | ForEach-Object Value

                    [pscustomobject]@{
                        Type           = 'Patch'
                        Name           = First $meta['DisplayName'] $si.Property(3) $si.Property(2)
                        Version        = ($targets.UpdatedVersion | Sort-Object -Unique) -join ', '
                        Manufacturer   = First $meta['ManufacturerName'] $si.Property(4)
                        Description    = $meta['Description']
                        Classification = $meta['Classification']
                        PatchCode      = $codes | Select-Object -First 1
                        Obsoletes      = @($codes | Select-Object -Skip 1)
                        TargetProducts = @($targets.ProductCode | Sort-Object -Unique)
                        Targets        = $targets
                        Created        = $si.Property(12)
                        Path           = $f
                    }
                }
                elseif ($ext -eq '.msi') {
                    $prop = @{}
                    $db = $wi.OpenDatabase($f, 0)           # 0 = read-only
                    $v = $db.OpenView('SELECT `Property`,`Value` FROM `Property`')
                    [void]$v.Execute()
                    while ($r = $v.Fetch()) { $prop[$r.StringData(1)] = $r.StringData(2) }
                    [void]$v.Close()
                    $tpl = $si.Property(7) -split ';', 2    # "x64;1033,1036" ; blank platform = x86

                    [pscustomobject]@{
                        Type         = 'Package'
                        Name         = $prop['ProductName']
                        Version      = $prop['ProductVersion']
                        Manufacturer = $prop['Manufacturer']
                        ProductCode  = $prop['ProductCode']
                        UpgradeCode  = $prop['UpgradeCode']
                        Platform     = First $tpl[0] 'x86'
                        Languages    = $tpl[1]
                        PackageCode  = $si.Property(9)
                        Created      = $si.Property(12)
                        Path         = $f
                    }
                }
                else { Write-Error "Not an .msi or .msp: $f" }
            }
            finally {
                foreach ($o in $v, $db, $si) {
                    if ($o) { [void][Runtime.InteropServices.Marshal]::ReleaseComObject($o) }
                }
            }
        }
    }
    end { [void][Runtime.InteropServices.Marshal]::ReleaseComObject($wi) }
}

# ---------------------------------------------------------------------------
# Prompt
#   [HH:mm:ss]  user@HOST ~\path (branch) [failed] [3.2s]
#   >                                   ('#' when elevated)
#
# Customize via $PromptOpts, e.g.:
#   $PromptOpts.ShowTime  = $false
#   $PromptOpts.PathColor = 'Blue'
#   $PromptOpts                          -> show current settings
#   $PromptOpts = [PromptOpts]::new()    -> reset to defaults
# ---------------------------------------------------------------------------

class PromptOpts {
    [bool]   $ShowTime       = $true
    [string] $TimeFormat     = 'HH:mm:ss'
    [bool]   $ShowUser       = $true
    [bool]   $ShowGitBranch  = $true
    [bool]   $ShowStatus     = $true    # [failed] / [failed, exit N]
    [bool]   $ShowDuration   = $true
    [double] $MinDurationSec = 2        # only show duration at/above this
    [bool]   $SetWindowTitle = $true

    [ConsoleColor] $TimeColor     = 'DarkGray'
    [ConsoleColor] $UserColor     = 'Cyan'
    [ConsoleColor] $AdminColor    = 'Red'
    [ConsoleColor] $PathColor     = 'Green'
    [ConsoleColor] $BranchColor   = 'Magenta'
    [ConsoleColor] $ErrorColor    = 'Red'
    [ConsoleColor] $DurationColor = 'Yellow'
}

$global:PromptOpts = [PromptOpts]::new()
# When deployed, disable git branches in elevated prompts by default
if ($__IsAllUsersProfile -and $__IsAdmin) {
    $global:PromptOpts.ShowGitBranch = $false
}

function Write-PromptText {
    param(
        [Parameter(Position = 0)] [Alias('text')]  $Object,
        [Alias('color')] [ConsoleColor] $ForegroundColor
    )
    Write-Host -NoNewline @PSBoundParameters
}

# Replace control characters (ESC, BEL, etc.) so a crafted folder or branch
# name can't inject terminal escape sequences into the prompt.
function Format-SafeCtrlChars([string]$s) { $s -replace '[\x00-\x1F\x7F-\x9F]', '?' }

function Get-PromptPath {
    $p = $PWD.Path -replace '^Microsoft\.PowerShell\.Core\\FileSystem::', ''
    $p -replace ('^' + [regex]::Escape($HOME) + '(?=\\|$)'), '~'
}

# Current git branch read straight from .git\HEAD (no git.exe, no modules).
# Skipped on UNC paths to keep the prompt fast on network shares.
function Get-GitBranch {
    if ($PWD.Provider.Name -ne 'FileSystem') { return }
    $d = $PWD.ProviderPath
    if ($d.StartsWith('\\')) { return }
    $head = $null
    while ($d) {
        $g = Join-Path $d '.git'
        if (Test-Path -LiteralPath $g -PathType Container) { $head = Join-Path $g 'HEAD'; break }
        if (Test-Path -LiteralPath $g -PathType Leaf) {
            # worktree/submodule: .git is a file containing "gitdir: <path>"
            $gd = (Get-Content -LiteralPath $g -TotalCount 1) -replace '^gitdir:\s*', ''
            if ($gd -notmatch '^[A-Za-z]:|^\\\\|^/') { $gd = Join-Path $d $gd }
            $head = Join-Path $gd 'HEAD'; break
        }
        $d = Split-Path $d -Parent
    }
    if (-not $head -or -not (Test-Path -LiteralPath $head)) { return }
    $ref = Get-Content -LiteralPath $head -TotalCount 1
    if ($ref -match '^ref: refs/heads/(.+)$') { 
        $Matches[1] 
    }
    elseif ($ref.Length -ge 7) { # detached HEAD
        $ref.Substring(0, 7)
    }   
}

$global:__LastHistId = -1

function prompt {
    $ok   = $?  # must be first
    $code = $global:LASTEXITCODE

    # Only report status/duration once per command (not on empty Enter)
    $h = Get-History -Count 1
    $isNew = $h -and $h.Id -ne $global:__LastHistId
    if ($isNew) { $global:__LastHistId = $h.Id }

    $o    = $global:PromptOpts
    $time = Get-Date -Format $o.TimeFormat
    $who  = "$env:USERNAME@$env:COMPUTERNAME"
    $path = Format-SafeCtrlChars (Get-PromptPath)

    if ($o.ShowTime) {
        Write-PromptText "[$time] " -color $o.TimeColor
    }
    if ($o.ShowUser) {
        $whoColor = if ($__IsAdmin) { $o.AdminColor } else { $o.UserColor }
        Write-PromptText "$who " -color $whoColor
    }
    Write-PromptText $path -color $o.PathColor

    if ($o.ShowGitBranch) {
        $br = Get-GitBranch
        if ($br) {
            $br = Format-SafeCtrlChars $br
            Write-PromptText " ($br)" -color $o.BranchColor
        }
    }

    if ($isNew) {
        if ($o.ShowStatus -and -not $ok) {
            # Exit code shown only if nonzero; it may be from an earlier native command
            $msg = if ($code) { "failed, exit $code" } else { 'failed' }
            Write-PromptText " [$msg]" -color $o.ErrorColor
        }
        if ($o.ShowDuration) {
            $sec = ($h.EndExecutionTime - $h.StartExecutionTime).TotalSeconds
            if ($sec -ge $o.MinDurationSec) {
                Write-PromptText (' [{0:N1}s]' -f $sec) -color $o.DurationColor
            }
        }
    }
    Write-Host '' # End of line 1

    if ($o.SetWindowTitle) {
        $date = Get-Date -Format 'MM/dd HH:mm:ss'
        try {
            if ($__IsAdmin) {
                $Host.UI.RawUI.WindowTitle = "ADMIN: $path [$date]"
            } else {
                $Host.UI.RawUI.WindowTitle = "$path [$date]"
            }
        } catch { # Guard for non-standard console hosts
            $o.SetWindowTitle = $false
        }
    }

    $global:LASTEXITCODE = $code

    ('>' * $NestedPromptLevel) + $(if ($__IsAdmin) { '# ' } else { '> ' })
}

# ---------------------------------------------------------------------------
# Aliases: aliases.ps1 next to this file, if present.
# Must be dot-sourced (not run with &) so its definitions land in this scope.
# ---------------------------------------------------------------------------
$__aliases = Join-Path $PSScriptRoot 'aliases.ps1'
if (Test-Path -LiteralPath $__aliases) {
    try { . $__aliases } catch { Write-Warning "aliases.ps1: $_" }
}

# Clean up temporary variables
Remove-Variable -Name __IsAllUsersProfile, __aliases -ErrorAction SilentlyContinue