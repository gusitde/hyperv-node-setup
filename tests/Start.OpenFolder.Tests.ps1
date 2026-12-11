# Who may change a file or a folder (Start/Folder.ps1). Get-ItemOwner and Get-ItemTrustFindings
# with stand-in permission lists (Get-Acl exists only on Windows); Get-OpenFolderWriters on a real folder of the temp folder,
# with every file, sub folder and hidden file in it, the findings of each item given by the world; Assert-FolderOwner, the
# folder that a step does not use. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Bob = 'S-1-5-21-1-2-3-1105'
    $script:Users = 'S-1-5-32-545'
    $script:Admins = 'S-1-5-32-544'
    $script:Full = 0x1F01FF
    $script:ReadRun = 0x1200A9
    # A file in the wizard's folder of the test, with the folders it needs; returns its full path.
    function script:Add-WizardFile {
        param([string]$Relative)
        $path = Join-Path $script:Dir $Relative
        $null = [System.IO.Directory]::CreateDirectory((Split-Path -Parent $path))
        [System.IO.File]::WriteAllText($path, 'x')
        return $path
    }
}
AfterAll {
    foreach ($n in 'Get-ItemTrustFindingsReal', 'Get-ItemOwnerReal', 'Get-OpenFolderWritersReal', 'Assert-FolderOwnerReal') {
        Remove-Item "function:global:$n" -ErrorAction SilentlyContinue
    }
    Restore-HVEnvironment
}

Describe 'Get-ItemTrustFindings: one file or folder' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Import-HVRealFunction -Name 'Get-ItemTrustFindings'
        $global:SecAcl = $null
        Mock Get-Acl { if ($null -eq $global:SecAcl) { throw 'Attempted to perform an unauthorized operation.' }; $global:SecAcl }
        Mock Test-PathThere { $true } # the paths here are names only: Get-Acl is the stand-in
    }

    It 'owner and entries of trusted accounts only (administrators, the system, users who only read): nothing' {
        $rules = @((New-SecAce $script:Admins $script:Full), (New-SecAce 'S-1-5-18' $script:Full), (New-SecAce $script:Users $script:ReadRun))
        $global:SecAcl = New-SecAcl -Owner $script:Admins -Rules $rules
        @(Get-ItemTrustFindingsReal -Path 'x' -Self '') | Should -Be @()
    }
    It 'an owner that is not trusted: the owner, named, with "owns"' {
        $global:SecAcl = New-SecAcl -Owner $script:Bob -Rules @((New-SecAce $script:Admins $script:Full))
        @(Get-ItemTrustFindingsReal -Path 'x' -Self '') | Should -Be @('CORP\bob owns')
    }
    It 'entries that let accounts that are not trusted write: each account once, with "may write to"' {
        $rules = @((New-SecAce $script:Users 0x2), (New-SecAce $script:Users 0x301BF), (New-SecAce 'S-1-1-0' 0x10000000))
        $global:SecAcl = New-SecAcl -Owner $script:Admins -Rules ($rules + @(New-SecAce $script:Admins $script:Full))
        @(Get-ItemTrustFindingsReal -Path 'x' -Self '') | Should -Be @('BUILTIN\Users may write to', 'Everyone may write to')
    }
    It 'an owner and an entry: the owner first' {
        $global:SecAcl = New-SecAcl -Owner $script:Bob -Rules @((New-SecAce $script:Users 0x4))
        @(Get-ItemTrustFindingsReal -Path 'x' -Self '') | Should -Be @('CORP\bob owns', 'BUILTIN\Users may write to')
    }
    It 'an account that Windows cannot name is shown by its number' {
        $global:SecAcl = New-SecAcl -Owner 'S-1-5-21-9-9-9-1234' -Rules @((New-SecAce 'S-1-5-21-9-9-9-1235' $script:Full))
        @(Get-ItemTrustFindingsReal -Path 'x' -Self '') | Should -Be @('S-1-5-21-9-9-9-1234 owns', 'S-1-5-21-9-9-9-1235 may write to')
    }
    It 'a deny entry and an entry that only reads, of an account that is not trusted: nothing' {
        $global:SecAcl = New-SecAcl -Owner $script:Admins -Rules @((New-SecAce $script:Bob $script:Full 'Deny'), (New-SecAce $script:Bob $script:ReadRun))
        @(Get-ItemTrustFindingsReal -Path 'x' -Self '') | Should -Be @()
    }
    It 'the account that runs the wizard may own and write; the built-in Administrator (-500) may own' {
        $global:SecAcl = New-SecAcl -Owner $script:Bob -Rules @((New-SecAce $script:Bob $script:Full))
        @(Get-ItemTrustFindingsReal -Path 'x' -Self $script:Bob) | Should -Be @()
        $global:SecAcl = New-SecAcl -Owner 'S-1-5-21-1-2-3-500'
        @(Get-ItemTrustFindingsReal -Path 'x' -Self '') | Should -Be @()
    }
    It 'a list that names no owner: only the entries count' {
        $global:SecAcl = New-SecAcl -Rules @((New-SecAce $script:Users 0x2))
        @(Get-ItemTrustFindingsReal -Path 'x' -Self '') | Should -Be @('BUILTIN\Users may write to')
    }
    It 'permissions that cannot be read: nothing, and no error' {
        { Get-ItemTrustFindingsReal -Path 'x' -Self '' } | Should -Not -Throw
        @(Get-ItemTrustFindingsReal -Path 'x' -Self '') | Should -Be @()
    }
    It 'without -Self it asks for the account that runs the wizard' {
        Mock Get-SelfSid { $script:Bob }
        $global:SecAcl = New-SecAcl -Owner $script:Bob
        @(Get-ItemTrustFindingsReal -Path 'x') | Should -Be @()
        Should -Invoke Get-SelfSid -Times 1 -Exactly
    }
}

Describe 'Get-ItemOwner: the owner of a file or folder' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Import-HVRealFunction -Name 'Get-ItemOwner'
        $global:SecAcl = $null
        Mock Get-Acl { if ($null -eq $global:SecAcl) { throw 'Cannot find path because it does not exist.' }; $global:SecAcl }
        Mock Test-PathThere { $true } # the paths here are names only: Get-Acl is the stand-in
    }

    It 'gives the number and the name of the owner' {
        $global:SecAcl = New-SecAcl -Owner $script:Bob
        $owner = Get-ItemOwnerReal -Path 'V:\ISO'
        $owner.Sid | Should -Be $script:Bob
        $owner.Name | Should -Be 'CORP\bob'
    }
    It 'gives nothing for an item that is not there or cannot be read, and for a list without an owner' {
        Get-ItemOwnerReal -Path 'V:\ISO' | Should -BeNullOrEmpty
        $global:SecAcl = New-SecAcl
        Get-ItemOwnerReal -Path 'V:\ISO' | Should -BeNullOrEmpty
    }
}

Describe 'Get-OpenFolderWriters: the folder and everything in it' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Import-HVRealFunction -Name 'Get-OpenFolderWriters'
        $script:Dir = Join-Path (Get-HVFolder) 'wizard'
        $null = [System.IO.Directory]::CreateDirectory($script:Dir)
        $null = Add-WizardFile 'Setup-HyperVNode.ps1'
        $null = Add-WizardFile ([System.IO.Path]::Combine('HyperVNode', 'Core', 'Names.ps1'))
        $global:HVWorld.Untrusted = @{}
    }

    It 'nothing found: empty' {
        @(Get-OpenFolderWritersReal -Path $script:Dir) | Should -Be @()
    }
    It 'the folder itself: who and what, then "the folder itself"' {
        $global:HVWorld.Untrusted[$script:Dir] = @('BUILTIN\Users may write to', 'CORP\bob owns')
        @(Get-OpenFolderWritersReal -Path $script:Dir) | Should -Be @('BUILTIN\Users may write to the folder itself', 'CORP\bob owns the folder itself')
    }
    It 'a file, a sub folder and a file in it: each named relative to the folder' {
        $names = [System.IO.Path]::Combine('HyperVNode', 'Core', 'Names.ps1')
        $global:HVWorld.Untrusted[(Join-Path $script:Dir $names)] = @('CORP\bob may write to')
        $global:HVWorld.Untrusted[(Join-Path $script:Dir 'HyperVNode')] = @('CORP\bob owns')
        $global:HVWorld.Untrusted[(Add-WizardFile 'HyperV-Node.answers.json')] = @('CORP\bob owns')
        $found = @(Get-OpenFolderWritersReal -Path $script:Dir)
        $found.Count | Should -Be 3
        $found | Should -Contain "CORP\bob may write to $names"
        $found | Should -Contain 'CORP\bob owns HyperVNode'
        $found | Should -Contain 'CORP\bob owns HyperV-Node.answers.json'
    }
    It 'a hidden file and a file in a hidden folder are looked at too' {
        $global:HVWorld.Untrusted[(Add-WizardFile '.planted.json')] = @('CORP\bob owns')
        $inHidden = [System.IO.Path]::Combine('.hid', 'x.ps1')
        $global:HVWorld.Untrusted[(Add-WizardFile $inHidden)] = @('CORP\bob owns')
        $found = @(Get-OpenFolderWritersReal -Path $script:Dir)
        $found | Should -Contain 'CORP\bob owns .planted.json'
        $found | Should -Contain "CORP\bob owns $inHidden"
    }
    It 'more than eight findings: the first eight, then one text with how many more' {
        foreach ($i in 1..11) { $global:HVWorld.Untrusted[(Add-WizardFile "log$i.log")] = @('CORP\bob owns') }
        $found = @(Get-OpenFolderWritersReal -Path $script:Dir)
        $found.Count | Should -Be 9
        @($found[0..7] | Where-Object { $_ -match '^CORP\\bob owns log\d+\.log$' }).Count | Should -Be 8
        $found[8] | Should -Be 'and 3 more'
    }
    It 'exactly eight findings: all eight, no "more"' {
        foreach ($i in 1..8) { $global:HVWorld.Untrusted[(Add-WizardFile "log$i.log")] = @('CORP\bob owns') }
        $found = @(Get-OpenFolderWritersReal -Path $script:Dir)
        $found.Count | Should -Be 8
        $found | Should -Not -Contain 'and 0 more'
    }
    It 'a folder that leads elsewhere (a link) is looked at, but not entered' {
        $elsewhere = Join-Path (Get-HVFolder) 'elsewhere'
        $null = [System.IO.Directory]::CreateDirectory($elsewhere)
        [System.IO.File]::WriteAllText((Join-Path $elsewhere 'inside.txt'), 'x')
        $link = Join-Path $script:Dir 'link'
        $null = [System.IO.Directory]::CreateSymbolicLink($link, $elsewhere)
        $global:HVWorld.Untrusted[$link] = @('CORP\bob owns')
        $global:HVWorld.Untrusted[(Join-Path $link 'inside.txt')] = @('CORP\bob owns')
        @(Get-OpenFolderWritersReal -Path $script:Dir) | Should -Be @('CORP\bob owns link')
    }
    It 'permissions that cannot be read anywhere: nothing is found (the real check, Get-Acl refused)' {
        Import-HVRealFunction -Name 'Get-ItemTrustFindings'
        Mock Get-ItemTrustFindings { Get-ItemTrustFindingsReal -Path $Path -Self $Self }
        Mock Get-Acl { throw 'Attempted to perform an unauthorized operation.' }
        @(Get-OpenFolderWritersReal -Path $script:Dir) | Should -Be @()
        Should -Invoke Get-Acl -Times 5 -Exactly -Because 'the folder and its four entries (a file, two folders, a file in them) were tried'
    }
    It 'a folder that cannot be listed: nothing is found, nothing throws' {
        $global:HVWorld.Untrusted[$script:Dir] = @('CORP\bob owns')
        Mock Get-ChildItem { throw 'Access to the path is denied.' }
        { Get-OpenFolderWritersReal -Path $script:Dir } | Should -Not -Throw
        @(Get-OpenFolderWritersReal -Path $script:Dir) | Should -Be @()
    }
}

Describe 'Assert-FolderOwner: a folder that a step does not use' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        $global:HVWorld.Owners = @{}
        Mock Get-SelfSid { 'S-1-5-21-1-2-3-1001' }
    }

    It 'a folder of CORP\bob: refused with the folder, its owner and what to do' {
        $global:HVWorld.Owners['V:\ISO'] = [pscustomobject]@{ Sid = $script:Bob; Name = 'CORP\bob' }
        $said = 'The folder V:\ISO is there already and its owner is CORP\bob, not the administrators group, the system or the account ' +
            'that runs the wizard: nothing is put into it. Remove the folder, or have an administrator take it over, then choose phase 1 again.'
        { Assert-FolderOwner -Path 'V:\ISO' } | Should -Throw -ExpectedMessage $said
    }
    It 'a folder owned by <Says>: used' -ForEach @(
        @{ Says = 'the administrators'; Sid = 'S-1-5-32-544' }, @{ Says = 'the system'; Sid = 'S-1-5-18' }
        @{ Says = 'the built-in Administrator'; Sid = 'S-1-5-21-1-2-3-500' }, @{ Says = 'the account that runs the wizard'; Sid = 'S-1-5-21-1-2-3-1001' }
        @{ Says = 'the domain admins'; Sid = 'S-1-5-21-7-8-9-512' }
    ) {
        $global:HVWorld.Owners['V:\ISO'] = [pscustomobject]@{ Sid = $Sid; Name = $Says }
        { Assert-FolderOwner -Path 'V:\ISO' } | Should -Not -Throw
    }
    It 'a folder that is not there, or whose owner cannot be read: used' {
        { Assert-FolderOwner -Path 'V:\ISO' } | Should -Not -Throw
    }
    It 'entries that let users make folders inside do not count: only the owner is read' {
        $global:HVWorld.Untrusted = @{ 'V:\ISO' = @('BUILTIN\Users may write to') }
        $global:HVWorld.Owners['V:\ISO'] = [pscustomobject]@{ Sid = 'S-1-5-32-544'; Name = 'BUILTIN\Administrators' }
        { Assert-FolderOwner -Path 'V:\ISO' } | Should -Not -Throw
        Should -Invoke Get-ItemTrustFindings -Times 0 -Exactly
    }
}
