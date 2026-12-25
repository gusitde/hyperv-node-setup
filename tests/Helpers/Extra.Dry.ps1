# Every task of chapter 2 as a dry run, whatever this build has for real: for the tests of what a dry run shows and how it is noted. Without
# it such a test would need a step that has no real task yet, and one day there is none. ASCII only.

# $Like: only the tasks whose id is like one of these; every other task stays what it is in this build. A test that lets the first page load
# chapter 2 has none of its functions yet: the name must be there before it can get a stand-in, and the empty function gives it that.
function global:Install-HVDryMocks {
    param([string[]]$Like = @('*'))
    $global:HVDryLike = @($Like)
    if (-not (Test-Path -LiteralPath 'function:New-ChapterTwoFlowStep')) { function global:New-ChapterTwoFlowStep { param($Data) } }
    Mock New-ChapterTwoFlowStep { New-ChapterTwoStep -Data $Data } -ParameterFilter {
        $id = "$($Data.Id)"
        @($global:HVDryLike | Where-Object { $id -like $_ }).Count -gt 0
    }
}
