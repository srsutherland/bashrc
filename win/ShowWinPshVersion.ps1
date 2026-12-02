function Show-Version {
    $cv  = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    $os  = $cv.ProductName
    # ProductName still says "Windows 10" on Windows 11; build 22000+ is Win11
    if ([int]$cv.CurrentBuild -ge 22000) { $os = $os -replace 'Windows 10', 'Windows 11' }
    $rel = if ($cv.DisplayVersion) { $cv.DisplayVersion } else { $cv.ReleaseId }

    "PowerShell $($PSVersionTable.PSVersion) ($($PSVersionTable.PSEdition))"
    "$os $rel (build $($cv.CurrentBuild).$($cv.UBR))"
}