# Security (C17 of 2.0.1): the ISO of step 1.7. The real Copy-IsoToDataVolume on real files in a temp folder: a file of the same name and
# the same size but other content (one byte changed at the start, in the middle, at the end) is refused with the old error text; the
# same content is kept and says that it compared; no file is copied. After the second review: the same content is kept only when
# nobody but the administrators can change it, an ISO folder of another owner is not used, the copy goes to a name nobody can
# foresee, and a copy that cannot be given its name is removed again. After the third review: an ISO given at its place on the data
# volume gets the same owner and permission checks before it is used. Owners and findings come from the world. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    function script:New-SecIsoBytes { param([int]$Size = 3MB) $b = [byte[]]::new($Size); for ($i = 0; $i -lt $Size; $i += 997) { $b[$i] = 7 }; return , $b }
    function script:Invoke-SecCopy {
        $out = @{ Used = ''; Error = '' }
        $ErrorActionPreference = 'Stop'  # as Start-HyperVNode sets it (Start/Entry.ps1)
        try { $out.Used = Copy-IsoToDataVolumeReal -Cfg $script:Cfg -Source $script:Source }
        catch { $out.Error = "$($_.Exception.Message)" }
        return $out
    }
    # The error of an ISO folder of CORP\bob.
    function script:Get-SecFolderFail {
        return ("The folder $script:Dst is there already and its owner is CORP\bob, not the administrators group, the system or the " +
            'account that runs the wizard: nothing is put into it. Remove the folder, or have an administrator take it over, then ' +
            'choose phase 1 again.')
    }
    function script:Write-SecIso {
        param([string]$Path, [byte[]]$Bytes, [int]$Flip = -1)
        $copy = [byte[]]$Bytes.Clone()
        if ($Flip -ge 0) { $copy[$Flip] = [byte]($copy[$Flip] -bxor 0xFF) }
        [System.IO.File]::WriteAllBytes($Path, $copy)
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'Copy-IsoToDataVolume against a file that was put there first' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Import-HVRealFunction -Name 'Copy-IsoToDataVolume'
        $root = Join-Path ([System.IO.Path]::GetTempPath()) ('hviso-' + [guid]::NewGuid().ToString('N'))
        $script:Src = Join-Path $root 'src'; $script:Dst = Join-Path $root 'V-ISO'; $script:Root = $root
        $null = [System.IO.Directory]::CreateDirectory($script:Src)
        $null = [System.IO.Directory]::CreateDirectory($script:Dst)
        $script:Bytes = New-SecIsoBytes
        $script:Source = Join-Path $script:Src 'WS2022.iso'
        $script:Target = Join-Path $script:Dst 'WS2022.iso'
        Write-SecIso -Path $script:Source -Bytes $script:Bytes
        $script:Cfg = [pscustomobject]@{ IsoDir = $script:Dst }
        $script:Err = "A different file named $script:Target already exists. Rename or remove it, then choose phase 1 again."
        Clear-HVRun
    }
    AfterEach { if ([System.IO.Directory]::Exists($script:Root)) { [System.IO.Directory]::Delete($script:Root, $true) } }
    AfterAll { Remove-Item 'function:global:Copy-IsoToDataVolumeReal' -ErrorAction SilentlyContinue }

    It 'same name, same size, one byte different at <Where> (<At>): refused with the old error text, the planted file stays' -ForEach @(
        @{ Where = 'the first byte'; At = 0 }, @{ Where = 'the second block'; At = 4097 }, @{ Where = 'beyond the first megabyte'; At = 2MB + 5 }
        @{ Where = 'the middle'; At = 1.5MB }, @{ Where = 'the last byte'; At = (3MB - 1) }) {
        Write-SecIso -Path $script:Target -Bytes $script:Bytes -Flip ([int]$At)
        $before = (Get-FileHash -LiteralPath $script:Target).Hash
        (Invoke-SecCopy).Error | Should -BeExactly $script:Err
        (Get-FileHash -LiteralPath $script:Target).Hash | Should -Be $before
        @(Get-ChildItem -LiteralPath $script:Dst).Count | Should -Be 1 -Because 'no partial file and no other file'
    }
    It 'same name, same size, all zeros against content: refused' {
        [System.IO.File]::WriteAllBytes($script:Target, [byte[]]::new(3MB))
        (Invoke-SecCopy).Error | Should -BeExactly $script:Err
    }
    It 'same name, other size: refused with the same error text and no comparison is announced' {
        [System.IO.File]::WriteAllBytes($script:Target, [byte[]]::new(3MB + 1))
        (Invoke-SecCopy).Error | Should -BeExactly $script:Err
        (Get-HVLineMatch 'its content is compared').Count | Should -Be 0
    }
    It 'same name, same size, same content: kept, with one INFO line before the comparison, and nothing is copied' {
        Write-SecIso -Path $script:Target -Bytes $script:Bytes
        $stamp = (Get-Item -LiteralPath $script:Target).LastWriteTimeUtc
        Start-Sleep -Milliseconds 60
        $used = (Invoke-SecCopy).Used
        $used | Should -Be $script:Target
        (Get-HVLineMatch ("^INFO A file named " + [regex]::Escape($script:Target) + ' is there already: its content is compared with the ISO')).Count |
            Should -Be 1
        (Get-Item -LiteralPath $script:Target).LastWriteTimeUtc | Should -Be $stamp
        @(Get-ChildItem -LiteralPath $script:Dst).Count | Should -Be 1
        (Get-HVLineMatch '^INFO Copying the ISO').Count | Should -Be 0
    }
    It 'no file is there: the ISO is copied and the copy has the content of the source' {
        $used = Copy-IsoToDataVolumeReal -Cfg $script:Cfg -Source $script:Source
        (Get-FileHash -LiteralPath $used).Hash | Should -Be (Get-FileHash -LiteralPath $script:Source).Hash
        (Get-HVLineMatch '^INFO Copying the ISO').Count | Should -Be 1
        @(Get-ChildItem -LiteralPath $script:Dst -Filter '*.partial').Count | Should -Be 0
    }
    It 'a planted half copy under the old name <name>.partial is neither written into nor used: the copy has the content of the source' {
        $planted = $script:Target + '.partial'
        Write-SecIso -Path $planted -Bytes $script:Bytes -Flip 10
        $before = (Get-FileHash -LiteralPath $planted).Hash
        $used = Copy-IsoToDataVolumeReal -Cfg $script:Cfg -Source $script:Source
        (Get-FileHash -LiteralPath $used).Hash | Should -Be (Get-FileHash -LiteralPath $script:Source).Hash
        (Get-FileHash -LiteralPath $planted).Hash | Should -Be $before -Because 'the copy went to a name nobody could foresee'
        @(Get-ChildItem -LiteralPath $script:Dst | ForEach-Object { $_.Name } | Sort-Object) | Should -Be @('WS2022.iso', 'WS2022.iso.partial')
    }
    It 'the copy is made under a name nobody can foresee: the name of the ISO, a part of a new GUID, then .partial' {
        Mock Rename-Item { $global:SecPartial = "$LiteralPath" }
        $global:SecPartial = ''
        $null = Invoke-SecCopy
        [System.IO.Path]::GetFileName($global:SecPartial) | Should -Match '\AWS2022\.iso\.[0-9a-f]{12}\.partial\z'
        $first = $global:SecPartial
        Remove-Item -LiteralPath $first -Force
        $null = Invoke-SecCopy
        $global:SecPartial | Should -Not -Be $first -Because 'each copy gets a new name'
    }
    It 'a copy that cannot be given its name is removed again, also when the run does not stop on errors by itself' {
        $null = [System.IO.Directory]::CreateDirectory($script:Target)
        $ErrorActionPreference = 'Continue'
        $out = @{ Error = '' }
        try { $null = Copy-IsoToDataVolumeReal -Cfg $script:Cfg -Source $script:Source } catch { $out.Error = "$($_.Exception.Message)" }
        $out.Error | Should -Match ('\AThe copy of the ISO could not be given its name ' + [regex]::Escape($script:Target) + ' \(')
        $out.Error | Should -Match '\)\. The copy was removed again\.\z'
        @(Get-ChildItem -LiteralPath $script:Dst -Filter '*.partial').Count | Should -Be 0
    }
    It 'the same ISO, but accounts other than the trusted ones can change it (<Says>): refused with that reason, the file stays' -ForEach @(
        @{ Says = 'its owner'; Found = @('CORP\bob owns'); Shown = 'CORP\bob owns it' }
        @{ Says = 'an entry'; Found = @('BUILTIN\Users may write to'); Shown = 'BUILTIN\Users may write to it' }
        @{ Says = 'both'; Found = @('CORP\bob owns', 'Everyone may write to'); Shown = 'CORP\bob owns it; Everyone may write to it' }
    ) {
        Write-SecIso -Path $script:Target -Bytes $script:Bytes
        $global:HVWorld.Untrusted = @{ $script:Target = $Found }
        $said = "The file $script:Target is the same ISO, but accounts other than the administrators group, the system and the account " +
            "that runs the wizard can change it ($Shown). Remove it, then choose phase 1 again: the ISO is copied again."
        (Invoke-SecCopy).Error | Should -BeExactly $said
        Test-Path -LiteralPath $script:Target | Should -BeTrue
        @(Get-ChildItem -LiteralPath $script:Dst).Count | Should -Be 1 -Because 'nothing was copied'
    }
    It 'a different file that others can change: refused with the old text (it is not the same ISO)' {
        Write-SecIso -Path $script:Target -Bytes $script:Bytes -Flip 3
        $global:HVWorld.Untrusted = @{ $script:Target = @('CORP\bob owns') }
        (Invoke-SecCopy).Error | Should -BeExactly $script:Err
    }
    It 'the ISO folder of an owner that is not an administrator: refused before anything is read, copied or compared' {
        $global:HVWorld.Owners = @{ $script:Dst = [pscustomobject]@{ Sid = 'S-1-5-21-1-2-3-1105'; Name = 'CORP\bob' } }
        (Invoke-SecCopy).Error | Should -BeExactly (Get-SecFolderFail)
        @(Get-ChildItem -LiteralPath $script:Dst).Count | Should -Be 0
        (Get-HVLineMatch '^INFO ').Count | Should -Be 0
    }
    It 'the ISO folder of the administrators, with the same ISO of the administrators in it: kept, nothing copied' {
        Write-SecIso -Path $script:Target -Bytes $script:Bytes
        $global:HVWorld.Owners = @{ $script:Dst = [pscustomobject]@{ Sid = 'S-1-5-32-544'; Name = 'BUILTIN\Administrators' } }
        (Invoke-SecCopy).Used | Should -Be $script:Target
        (Get-HVLineMatch '^INFO Copying the ISO').Count | Should -Be 0
    }
    It 'a folder with the name of the ISO is not taken for it: nothing is returned and the folder stays' {
        $null = [System.IO.Directory]::CreateDirectory($script:Target)
        (Invoke-SecCopy).Error | Should -Not -BeNullOrEmpty
        Test-Path -LiteralPath $script:Target -PathType Container | Should -BeTrue
    }
    It 'a source that is the target itself is returned without a comparison, after the owner and permission checks' {
        Write-SecIso -Path $script:Target -Bytes $script:Bytes
        $script:Source = $script:Target
        $used = Copy-IsoToDataVolumeReal -Cfg $script:Cfg -Source $script:Target
        $used | Should -Be $script:Target
        Should -Invoke Get-ItemOwner -Times 1 -Exactly -ParameterFilter { "$Path" -eq $script:Dst }
        Should -Invoke Get-ItemTrustFindings -Times 1 -Exactly -ParameterFilter { "$Path" -eq $script:Target }
        (Get-HVLineMatch '^INFO ').Count | Should -Be 0
    }
    It 'an ISO given at its place (<Case>) that others can change (<Says>): refused before it is used, the file stays' -ForEach @(
        @{ Case = 'the same letters'; Upper = $false; Says = 'its owner'; Found = @('CORP\bob owns'); Shown = 'CORP\bob owns it' }
        @{ Case = 'the folder in other letters'; Upper = $true; Says = 'its owner'; Found = @('CORP\bob owns'); Shown = 'CORP\bob owns it' }
        @{ Case = 'the same letters'; Upper = $false; Says = 'an entry'; Found = @('BUILTIN\Users may write to')
            Shown = 'BUILTIN\Users may write to it' }
    ) {
        Write-SecIso -Path $script:Target -Bytes $script:Bytes
        $global:HVWorld.Untrusted = @{ $script:Target = $Found }
        $script:Source = $script:Target
        if ($Upper) { $script:Source = Join-Path $script:Dst.ToUpperInvariant() 'WS2022.iso' }
        $said = "The ISO $script:Target was given at its place on the data volume, but accounts other than the administrators group, " +
            "the system and the account that runs the wizard can change it ($Shown). Remove it, give the ISO from a folder that only " +
            'administrators can change, then choose phase 1 again: the ISO is copied again.'
        (Invoke-SecCopy).Error | Should -BeExactly $said
        Test-Path -LiteralPath $script:Target | Should -BeTrue
        @(Get-ChildItem -LiteralPath $script:Dst).Count | Should -Be 1 -Because 'nothing was copied'
        (Get-HVLineMatch '^INFO ').Count | Should -Be 0
    }
    It 'an ISO given at its place in an ISO folder of CORP\bob: refused with the folder and its owner' {
        Write-SecIso -Path $script:Target -Bytes $script:Bytes
        $script:Source = $script:Target
        $global:HVWorld.Owners = @{ $script:Dst = [pscustomobject]@{ Sid = 'S-1-5-21-1-2-3-1105'; Name = 'CORP\bob' } }
        (Invoke-SecCopy).Error | Should -BeExactly (Get-SecFolderFail)
    }
    It 'Test-SameFileContent: <Label>' -ForEach @(@{ Label = 'one byte apart'; Flip = 5; Want = $false }, @{ Label = 'the same'; Flip = -1; Want = $true }) {
        $other = Join-Path $script:Dst 'other.iso'
        Write-SecIso -Path $other -Bytes $script:Bytes -Flip $Flip
        Test-SameFileContent -One $script:Source -Other $other | Should -Be $Want
    }
}

Describe 'The text of step 1.7' {
    It 'says that a copy that is there already is kept when it is the same file' {
        $text = [System.IO.File]::ReadAllText((Join-Path $global:HVRoot 'HyperVNode/Phases/SetupStepsVM.ps1'))
        $text | Should -Match ([regex]::Escape('A copy that is there already is kept when it is the same file.'))
        $text | Should -Not -Match 'kept when its size is the same|same size is kept'
    }
}
