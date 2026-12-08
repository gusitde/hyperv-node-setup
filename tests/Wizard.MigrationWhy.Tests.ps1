# The question about the migration network: its Why text warns that a move is not encrypted (version 2.0.1) and is shown under the question.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'MigrationNetwork: the Why text of the setting' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraSettings
        $script:Spec = @($script:Settings | Where-Object { $_.Key -eq 'MigrationNetwork' })[0]
    }

    It 'the setting says what a subnet and Enter do, then that a move is not encrypted and to name a network kept for it' {
        $script:Spec.Why | Should -Be ('With a subnet, a move uses only the network cards in it. With Enter, Hyper-V takes any network that reaches ' +
            'the other host. A move sends the memory and the disks of a VM as they are (not encrypted, unless SMB encryption is on): ' +
            'name a network kept for it where you can.')
    }
    It 'the first sentence is still there and the second is added after it' {
        $sentences = @($script:Spec.Why -split '(?<=\.) ')
        $sentences.Count | Should -Be 3
        $sentences[0] | Should -Be 'With a subnet, a move uses only the network cards in it.'
        $sentences[2] | Should -Match '^A move sends the memory and the disks of a VM as they are \(not encrypted, unless SMB encryption is on\): '
    }
    It 'the question shows the Why text once, under the question, before the answer is asked' {
        $iso = New-HVIso -Dir $TestDrive
        $cfg = New-HVQuestionsCfg
        Enable-HVMarking
        $null = Invoke-HVQuestionsRun -Cfg $cfg -Answers (New-HVAnswerList @{ SwitchName = 'ExtSw'; IsoPath = $iso })
        $ask = 'Subnet for the live-migration traffic, e.g. 10.10.50.0/24 \(Enter = any network\)'
        (Get-HVConsoleMatch $ask).Count | Should -Be 1
        $why = @($global:HVConsole | Where-Object { $_ -match 'not encrypted, unless SMB encryption is on' })
        $why.Count | Should -Be 1
        $why[0].Trim() | Should -Be $script:Spec.Why
        $all = @($global:HVConsole)
        [array]::FindIndex($all, [Predicate[string]] { param($l) $l -match 'not encrypted' }) |
            Should -BeGreaterThan ([array]::FindIndex($all, [Predicate[string]] { param($l) $l -match 'Subnet for the live-migration' }))
    }
}
