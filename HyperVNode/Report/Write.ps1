# Writes the report page and the VM list.

function Get-ReportTemplatePath {
    $dir = Get-ScriptFolder
    if (-not $dir) { return '' }
    return (Join-Path $dir 'REPORT-TEMPLATE.html')
}

# Writes the report page: the template next to the script, with the data put in. Returns its path.
function Write-SizingReport {
    param($Data)
    $template = Get-ReportTemplatePath
    if (-not $template -or -not (Test-Path -LiteralPath $template -PathType Leaf)) {
        Write-Line 'WARN' 'REPORT-TEMPLATE.html is not next to the script (it is in the zip): the report page was not written.'
        return ''
    }
    $out = Get-OutputPath -Name 'HyperV-Node.report.html'
    try {
        # The data sits inside the page as JSON: every < is written as its escape, so that no VM name can end the block.
        $json = (ConvertTo-Json -InputObject $Data -Depth 8 -Compress).Replace('<', '\u003c')
        $html = (Get-Content -LiteralPath $template -Raw -Encoding UTF8).Replace('"__REPORT_DATA__"', $json)
        Set-Content -LiteralPath $out -Value $html -Encoding UTF8 -ErrorAction Stop
        return $out
    }
    catch { Write-Line 'WARN' "The report page could not be written ($($_.Exception.Message))."; return '' }
}

# A value as a cell of the VM list. A text that a spreadsheet could work out as a formula gets an
# apostrophe in front, so that it stays a text: a VM is named by whoever manages it on the cluster,
# and this list is made to be opened in Excel. Such a text starts with a tab or a line break, or its
# first character that is not a space is one of = + - @ or their wide forms (U+FF1D, U+FF0B, U+FF0D,
# U+FF20). A cell that is a dash alone stays as it is: the scan writes it for "nothing to compare with".
function ConvertTo-ListCell {
    param($Value)
    if ($Value -isnot [string] -or $Value -eq '-') { return $Value }
    if ($Value -match '\A[\t\r\n]|\A\s*[=+\-@\uFF1D\uFF0B\uFF0D\uFF20]') { return "'" + $Value }
    return $Value
}

# One VM row as a row of the list: the same columns in the same order, every text made safe.
function ConvertTo-ListRow {
    param($Row)
    $out = [ordered]@{}
    foreach ($p in $Row.PSObject.Properties) { $out["$($p.Name)"] = ConvertTo-ListCell -Value $p.Value }
    return [pscustomobject]$out
}

function Save-VMList {
    param([object[]]$Rows)
    $csv = Get-OutputPath -Name 'HyperV-Node.vms.csv'
    # -UseCulture: the list separator of this server's language, so that Excel here opens the file in columns
    $how = @{ LiteralPath = $csv; NoTypeInformation = $true; UseCulture = $true; Encoding = 'UTF8'; ErrorAction = 'Stop' }
    try { @($Rows | ForEach-Object { ConvertTo-ListRow -Row $_ }) | Export-Csv @how -WarningAction SilentlyContinue; return $csv }
    catch { Write-Line 'WARN' "The VM list could not be saved ($($_.Exception.Message))."; return '' }
}
