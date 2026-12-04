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
