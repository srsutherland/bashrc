# aliases.ps1 -- dot-sourced at the end of profile.ps1 (same folder)
# Keep this file ASCII-only: 5.1 reads BOM-less files as ANSI.
#
# PowerShell aliases can't carry arguments, so anything beyond a plain rename
# is a function. Load time matters on 5.1: avoid Get-Command and external
# programs at load time (a Get-Command miss is ~50ms); define wrappers
# unconditionally and let them fail at call time if the tool isn't installed.
#
# Reload after editing:  . $AliasesPath

$global:AliasesPath = $PSCommandPath

# ---------------------------------------------------------------------------
# Listing (ls / dir are already Get-ChildItem)
# ---------------------------------------------------------------------------
function l     { Get-ChildItem @args | Format-Wide -AutoSize }          # ls -CF
function la    { Get-ChildItem -Force @args | Format-Wide -AutoSize }   # ls -A
function ll    { Get-ChildItem -Force @args }                           # ls -AlF
function l.    {                                                        # dotfiles + Hidden
    Get-ChildItem -Force @args | Where-Object { 
        $_.Name -like '.*' -or
        $_.Attributes -band [IO.FileAttributes]::Hidden 
    }
}
function ld    { Get-ChildItem -Directory @args }                       # dirs only
function ls..  { Get-ChildItem .. @args }

# Symlinks/junctions -> targets
function llink {
    Get-ChildItem -Force @args | Where-Object LinkType |
        Format-Table Name, LinkType, Target -AutoSize
}

# ---------------------------------------------------------------------------
# Navigation (cd.., cd..., cd...., cdd are in profile.ps1)
# ---------------------------------------------------------------------------
function ..   { Set-Location .. }
function ...  { Set-Location ..\.. }
function .... { Set-Location ..\..\.. }

function mkd([Parameter(Mandatory)][string]$Path) {
    Set-Location -LiteralPath (New-Item -ItemType Directory -Force -Path $Path).FullName
}

Set-Alias -Name pu -Value Push-Location
Set-Alias -Name po -Value Pop-Location

# ---------------------------------------------------------------------------
# Linux habits: print the PowerShell equivalent, then run it
# ---------------------------------------------------------------------------
function head([Parameter(Mandatory)][string]$Path, [Alias('n')][int]$Lines = 10) {
    Write-Host "Get-Content $Path -TotalCount $Lines" -ForegroundColor DarkGray
    Get-Content -LiteralPath $Path -TotalCount $Lines
}
function tail([Parameter(Mandatory)][string]$Path, [Alias('n')][int]$Lines = 10) {
    Write-Host "Get-Content $Path -Tail $Lines" -ForegroundColor DarkGray
    Get-Content -LiteralPath $Path -Tail $Lines
}

# ---------------------------------------------------------------------------
# Git
# ---------------------------------------------------------------------------
function gits {
    git cherry -v 2>$null
    if ($LASTEXITCODE) { 'Could not find remote branch' }
    git status -s
}
function gita {
    git status -s
    if ((Read-Host 'Add all? [y/N]') -match '^[Yy]') { git add .; git status -s }
}
function gitm { git commit -m @args }
function gitc { git commit @args }

# ---------------------------------------------------------------------------
# Text
#   'Hello' | rot13      rot13 'Hello'      Get-Content f.txt | rot47
# ---------------------------------------------------------------------------
function rot13 {
    param([Parameter(ValueFromPipeline)][string]$Text)
    process {
        -join $(foreach ($c in $Text.ToCharArray()) {
            $i = [int]$c
            if     ($i -ge 65 -and $i -le 90)  { [char](65 + ($i - 65 + 13) % 26) }
            elseif ($i -ge 97 -and $i -le 122) { [char](97 + ($i - 97 + 13) % 26) }
            else { $c }
        })
    }
}
function rot47 {
    param([Parameter(ValueFromPipeline)][string]$Text)
    process {
        -join $(foreach ($c in $Text.ToCharArray()) {
            $i = [int]$c
            if ($i -ge 33 -and $i -le 126) { [char](33 + ($i - 33 + 47) % 94) } else { $c }
        })
    }
}

# grep PATH entries / saved command history (all sessions, via PSReadLine)
function grepath($Pattern) { $env:Path -split ';' | Where-Object { $_ -match $Pattern } }
function greph   { Select-String -Path (Get-PSReadLineOption).HistorySavePath -Pattern $args[0] }

# ---------------------------------------------------------------------------
# Network (curl.exe, not 5.1's curl alias for Invoke-WebRequest)
# ---------------------------------------------------------------------------
function myip { curl.exe -s icanhazip.com }
function ip4  { curl.exe -s -4 icanhazip.com }
function ip6  { curl.exe -s -6 icanhazip.com }
Set-Alias -Name myip4 -Value ip4
Set-Alias -Name myip6 -Value ip6

# ---------------------------------------------------------------------------
# Media
# ---------------------------------------------------------------------------
function ffmpeg { ffmpeg.exe -hide_banner @args }
function ytdl   { yt-dlp -4 @args }

# ---------------------------------------------------------------------------
# Machine-local aliases (untracked): local_aliases.ps1 in this folder
# ---------------------------------------------------------------------------
$__localAliases = Join-Path $PSScriptRoot 'local_aliases.ps1'
if (Test-Path -LiteralPath $__localAliases) {
    try { . $__localAliases } catch { Write-Warning "local_aliases.ps1: $_" }
}
Remove-Variable -Name __localAliases -ErrorAction SilentlyContinue
