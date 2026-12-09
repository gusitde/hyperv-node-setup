# Way 1, the system of the test VM: whether the wizard installs it, which edition of the ISO, the
# computer name and the address. Asked only for a Windows guest whose disk is still to fill.

# Has the edition marked in the list the ISO holds. An edition named in the settings is kept when
# the ISO holds it. Returns 0, 1 (the ISO could not be read, or no usable answer) or 2 (cancelled).
function Request-WizardImage {
    param($Cfg)
    try { $images = @(Get-IsoImages -Cfg $Cfg -Iso "$($Cfg.IsoPath)") }
    catch { Write-Line 'FAIL' "The editions of the ISO could not be read: $(("$($_.Exception.Message)" -split "`r?`n")[0])"; return 1 }
    if (@($images | Where-Object { $_.Name -eq "$($Cfg.VMImageName)" }).Count -gt 0 -and $Cfg.Given -contains 'VMImageName') { return 0 }
    if ($images.Count -eq 0) { Write-Line 'FAIL' 'The ISO holds no edition.'; return 1 }
    $options = @($images | ForEach-Object { "$($_.Name) ($(Format-Size $_.Bytes) on the disk)" }) + @('None: cancel')
    $pick = Read-Choice -Question 'Which edition of the ISO does the test VM get?' -Options $options
    if ($pick -lt 0) { return 1 }
    if ($pick -ge $images.Count) { return 2 }
    $Cfg.VMImageName = $images[$pick].Name
    return 0
}

# The address: dhcp, or a fixed one with its gateway and DNS servers. Returns 0, 1 or 2.
function Request-WizardAddress {
    param($Cfg)
    $c = Get-WizardCode (Request-Setting $Cfg 'VMAddress'); if ($c) { return $c }
    if ("$($Cfg.VMAddress)" -eq 'dhcp') { return 0 }
    foreach ($k in 'VMGateway', 'VMDns') { $c = Get-WizardCode (Request-Setting $Cfg $k); if ($c) { return $c } }
    return 0
}

# The questions of step 1.9. Returns 0, 1 or 2 like Invoke-Wizard.
function Request-WizardGuest {
    param($Cfg)
    if ("$($Cfg.GuestOS)" -ne 'Windows') { return 0 }
    $c = Get-WizardCode (Request-Setting $Cfg 'VMInstallOS'); if ($c) { return $c }
    if (-not $Cfg.VMInstallOS) { return 0 }
    $c = Request-WizardImage -Cfg $Cfg; if ($c) { return $c }
    if (-not $Cfg.VMComputerName) { $Cfg.VMComputerName = Get-GuestDefaultName -VMName $Cfg.VMName }
    $c = Get-WizardCode (Request-Setting $Cfg 'VMComputerName'); if ($c) { return $c }
    return (Request-WizardAddress -Cfg $Cfg)
}
