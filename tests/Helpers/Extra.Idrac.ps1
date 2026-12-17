# The stand-in for the iDRAC of a server that becomes a node (entry 27 of chapter 2): what its Redfish service
# answers, in the shape in which a real iDRAC 9 with a BOSS-S1 card answers. No test reaches a real iDRAC: the one
# function that sends a request is replaced, and so are the read of the certificate and the typing of the
# password. Fictional names only. ASCII only.

# One M.2 drive of the boot card.
function global:New-HVIdracDrive {
    param([int]$Slot)
    return @{ Slot = $Slot; Model = 'EXAMPLE M2 240'; Health = 'OK'; Predicted = $false; Raid = 'Online'; Bytes = 240057409536 }
}

# The iDRAC of server $Number of the plan (service tag ABC1231, ABC1232 ...): a healthy server that is on, with the
# settings a node needs, and a BOSS-S1 card whose two drives are a mirror that is whole. A test changes what it needs.
function global:Set-HVIdrac {
    param([int]$Number = 1)
    $bios = [ordered]@{ BootMode = 'Uefi'; SecureBoot = 'Enabled'; TpmSecurity = 'On'; TpmInfo = 'Type: 2.0-NTC'; ProcVirtualization = 'Enabled' }
    $volume = @{ Name = 'VD_R1_1'; RAIDType = 'RAID1'; VolumeType = 'Mirrored'; Raid = 'Online'; Health = 'OK'; Drives = 2; Bytes = 239990276096
        Operations = @() }
    $global:HVIdrac = @{ Tag = "ABC123$Number"; RootTag = "ABC123$Number"; Model = 'Server R1'; Health = 'OK'; Power = 'On'; Firmware = '7.00.00.181'
        Refuse = $false; Cert = @{ Seen = ('AB' * 32); Errors = 'RemoteCertificateChainErrors' }; Pinned = ''; Bios = $bios; BiosFails = $false
        Card = 'BOSS-S1'; CardId = 'AHCI.Slot.2-1'; CardFirmware = '2.5.13.3024'; Drives = @((New-HVIdracDrive -Slot 0), (New-HVIdracDrive -Slot 1))
        Volume = $volume; Asked = [System.Collections.Generic.List[string]]::new(); Users = [System.Collections.Generic.List[string]]::new()
        SignedOut = 0; PasswordsAsked = 0 }
}

# The pages of the boot card: the card, its drives, its list of volumes and its volume. Returns the link to the card.
function global:Add-HVIdracCard {
    param($Pages)
    $w = $global:HVIdrac
    $card = "/redfish/v1/Systems/System.Embedded.1/Storage/$($w.CardId)"
    $links = @()
    foreach ($d in @($w.Drives)) {
        $id = "Disk.Direct.$($d.Slot)-$($d.Slot):$($w.CardId)"
        $links += @{ '@odata.id' = "$card/Drives/$id" }
        $Pages["$card/Drives/$id"] = @{ '@odata.id' = "$card/Drives/$id"; Id = $id; Name = "SSD $($d.Slot)"; Model = $d.Model; MediaType = 'SSD'
            Protocol = 'SATA'; CapacityBytes = $d.Bytes; Status = @{ Health = $d.Health; State = 'Enabled' }; FailurePredicted = $d.Predicted
            HotspareType = 'None'; Oem = @{ Dell = @{ DellPhysicalDisk = @{ RaidStatus = $d.Raid } } }; Links = @{ Volumes = @() } }
    }
    $first = @{ Model = $w.Card; FirmwareVersion = $w.CardFirmware; SupportedRAIDTypes = @('RAID1') }
    $Pages[$card] = @{ Id = $w.CardId; Name = $w.Card; StorageControllers = @($first); Drives = $links }
    $volumes = @()
    if ($w.Volume) {
        $v = $w.Volume
        $path = "$card/Volumes/Disk.Virtual.0:$($w.CardId)"
        $volumes += @{ '@odata.id' = $path }
        $Pages[$path] = @{ '@odata.id' = $path; Id = "Disk.Virtual.0:$($w.CardId)"; Name = $v.Name; RAIDType = $v.RAIDType; VolumeType = $v.VolumeType
            CapacityBytes = $v.Bytes; Status = @{ Health = $v.Health; State = 'Enabled' }; Operations = @($v.Operations)
            Oem = @{ Dell = @{ DellVolume = @{ RaidStatus = $v.Raid; VirtualDiskTargetID = 0 } } }
            Links = @{ Drives = @($links | Select-Object -First ([int]$v.Drives)) } }
    }
    $Pages["$card/Volumes"] = @{ Members = $volumes; '@Redfish.OperationApplyTimeSupport' = @{ SupportedValues = @('OnReset') } }
    return @{ '@odata.id' = $card }
}

# Every page of the iDRAC, by its path: the start page, the server, its BIOS, its storage controllers (one for the
# data drives, and the boot card when the server has one).
function global:Get-HVIdracPages {
    $w = $global:HVIdrac
    $sys = '/redfish/v1/Systems/System.Embedded.1'
    $sessions = @{ Sessions = @{ '@odata.id' = '/redfish/v1/SessionService/Sessions' } }
    $pages = @{ '/redfish/v1' = @{ RedfishVersion = '1.17.0'; Oem = @{ Dell = @{ ServiceTag = $w.RootTag } }; Links = $sessions }
        '/redfish/v1/Systems' = @{ Members = @(@{ '@odata.id' = $sys }) }
        '/redfish/v1/Managers' = @{ Members = @(@{ '@odata.id' = '/redfish/v1/Managers/iDRAC.Embedded.1' }) }
        '/redfish/v1/Managers/iDRAC.Embedded.1' = @{ FirmwareVersion = $w.Firmware } }
    $pages[$sys] = @{ Model = $w.Model; Manufacturer = 'Example Inc.'; SKU = $w.Tag; PowerState = $w.Power; Status = @{ Health = $w.Health } }
    if (-not $w.BiosFails) { $pages["$sys/Bios"] = @{ Attributes = $w.Bios } }
    $members = @(@{ '@odata.id' = "$sys/Storage/HBA.Slot.1-1" })
    $pages["$sys/Storage/HBA.Slot.1-1"] = @{ Id = 'HBA.Slot.1-1'; Name = 'Example HBA'; StorageControllers = @(@{ Model = 'Example HBA' }); Drives = @() }
    if ($w.Card) { $members += (Add-HVIdracCard -Pages $pages) }
    $pages["$sys/Storage"] = @{ Members = $members }
    return $pages
}

# What the iDRAC answers to one request. Only the start page answers without the key of a session, as on a real
# iDRAC. Of a sign-in the user name is kept, never the password.
function global:Get-HVIdracAnswer {
    param($Session, [string]$Method, [string]$Path, $Body)
    $w = $global:HVIdrac
    if (-not $Method) { $Method = 'GET' }
    $w.Asked.Add("$Method $Path")
    $answer = @{ Status = 404; Json = $null; Location = ''; Token = ''; Text = '' }
    if ($Method -eq 'POST' -and $Path -eq '/redfish/v1/SessionService/Sessions') {
        $w.Users.Add("$($Body.UserName)")
        $answer.Status = 401
        if (-not $w.Refuse) { $answer.Status = 201; $answer.Location = '/redfish/v1/SessionService/Sessions/7'; $answer.Token = 'key-of-the-test' }
        return $answer
    }
    if ($Path -ne '/redfish/v1' -and -not $Session.Token) { $answer.Status = 401; return $answer }
    if ($Method -eq 'DELETE') { $w.SignedOut++; $answer.Status = 200; return $answer }
    $page = (Get-HVIdracPages)[$Path]
    if (-not $page) { return $answer }
    $answer.Status = 200
    $answer.Json = ($page | ConvertTo-Json -Depth 12 | ConvertFrom-Json)
    return $answer
}

# The mocks: the certificate, the typed password and every request answer from the stand-in above.
function global:Install-HVIdracMocks {
    Mock Enable-IdracTls { }
    Mock Read-IdracCertificate { $global:HVIdrac.Cert }
    Mock Set-CertPinAllowed { $global:HVIdrac.Pinned = "$Print" }
    Mock Read-IdracPassword { $global:HVIdrac.PasswordsAsked++; ConvertTo-SecureString -String 'a-word-of-the-test' -AsPlainText -Force }
    Mock Invoke-IdracRequest { Get-HVIdracAnswer -Session $Session -Method $Method -Path $Path -Body $Body }
}
