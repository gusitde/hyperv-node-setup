# Helpers of the settings and questions tests (Settings.*, Wizard.*, Start.Settings). ASCII only.

# The settings of a run that has no file and no saved answers: the source is 'questions', so the wizard asks.
# Built the way a run builds them (Resolve-Config), so that the object has Given and FromSaved.
function global:New-HVQuestionsCfg {
    param([hashtable]$Bound = @{})
    return (Resolve-Config -Bound $Bound).Cfg
}

# The keys of the settings in the order that phase 1 asks them on a host where Hyper-V runs and the data
# volume is still to be made (the place is marked with keys, the ports too, the ISO is typed). VMInstallOS
# (step 1.9) is asked after the ISO, for a Windows guest only.
function global:Get-HVAskOrder {
    return @('DriveLetter', 'VolumeLabel', 'MigrationNetwork', 'MaxMigrations', 'SwitchName', 'VMName', 'CpuCount',
        'MemoryGB', 'DiskGB', 'GuestOS', 'VMVlanId', 'TargetVersion', 'IsoPath', 'VMInstallOS')
}

# The typed answers of phase 1 in that order: Enter for every key, the value of -Typed where one is given.
# VMInstallOS is answered n unless -Typed gives it: step 1.9 is left out, as in New-HVCfg; it is not asked
# (and not in the list) when -Typed makes the guest Linux. -Skip leaves out the keys that the command line gave.
function global:New-HVAnswerList {
    param([hashtable]$Typed = @{}, [string[]]$Skip = @())
    $list = @()
    $own = @{ VMInstallOS = 'n' }
    foreach ($key in (Get-HVAskOrder)) {
        if ($Skip -contains $key -or ($key -eq 'VMInstallOS' -and "$($Typed['GuestOS'])" -eq 'Linux')) { continue }
        if ($Typed.ContainsKey($key)) { $list += [string]$Typed[$key] } elseif ($own.ContainsKey($key)) { $list += $own[$key] } else { $list += '' }
    }
    return $list
}

# Runs phase 1 with the questions: the typed answers first, then yes to everything that is left (the go
# question and one question for each step). Returns the exit code.
function global:Invoke-HVQuestionsRun {
    param($Cfg, [string[]]$Answers)
    Set-HVAnswers $Answers
    Set-HVDefaultAnswer 'yes'
    return (Get-HVExit (Invoke-PhaseSetup -Cfg $Cfg))
}

# A saved answers file of another computer, in the place where the product looks for it.
function global:Write-HVAnswersFile {
    param([hashtable]$Values, [string]$Computer = '', [string]$Tag = '')
    $o = [ordered]@{ _computer = $Computer; _serviceTag = $Tag }
    foreach ($k in $Values.Keys) { $o[$k] = $Values[$k] }
    ($o | ConvertTo-Json -Depth 3) | Set-Content -LiteralPath $global:HVAnswersPath -Encoding UTF8
}

# What is in the saved answers file now, as an object.
function global:Read-HVAnswersFile {
    return (Get-Content -LiteralPath $global:HVAnswersPath -Raw | ConvertFrom-Json)
}

# Extra mocks of these tests, called in BeforeEach after Install-HVMocks.
function global:Install-HVMocksExtraSettings {
    # Phase 2 is not what these tests are about: the question of the cluster must never be reached from phase 1.
    Mock Request-WizardCluster { Add-HVCall 'Request-WizardCluster'; 0 }
}
