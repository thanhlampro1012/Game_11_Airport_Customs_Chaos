[CmdletBinding()]
param(
    [string]$Luau = $env:LUAU_CLI,
    [switch]$OpenStudio,
    [string]$Studio
)
$ErrorActionPreference = 'Stop'
Push-Location (Split-Path -Parent $PSScriptRoot)
try {
    function Invoke-AirportCheck([string]$File, [string[]]$Options = @()) {
        & python -B $File @Options
        if ($LASTEXITCODE -ne 0) { throw "$File failed ($LASTEXITCODE)" }
    }
    Invoke-AirportCheck 'tools/build_roblox_artifacts.py'
    Invoke-AirportCheck 'tools/verify_project.py'
    Invoke-AirportCheck 'tools/test_release.py'
    Invoke-AirportCheck 'tools/test_comprehensive_audit.py'
    if (-not $Luau) {
        $cli = Get-Command luau -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($cli) { $Luau = $cli.Source }
    }
    if ($Luau) {
        Invoke-AirportCheck 'tools/test_security_fuzz.py' @('--luau', $Luau)
        Invoke-AirportCheck 'tools/test_playtest.py' @('--luau', $Luau)
    } elseif (-not $OpenStudio) {
        throw 'Luau CLI required. Set LUAU_CLI or use -Luau <path>.'
    } else {
        Write-Warning 'Luau CLI missing. Skipping offline Luau tests for Studio launch.'
    }
    if ($OpenStudio) {
        if (-not $Studio) {
            $root = Join-Path $env:LOCALAPPDATA 'Roblox\Versions'
            if (Test-Path -LiteralPath $root) {
                $Studio = Get-ChildItem -Path "$root\*\RobloxStudioBeta.exe" -File |
                    Sort-Object LastWriteTime -Descending | Select-Object -First 1 -ExpandProperty FullName
            }
        }
        if (-not $Studio -or -not (Test-Path -LiteralPath $Studio -PathType Leaf)) {
            throw 'Roblox Studio missing. Install via https://create.roblox.com/docs/studio/setup or use -Studio <path>.'
        }
        $place = (Resolve-Path -LiteralPath 'Game_11_Airport_Customs_Chaos_MVP.rbxlx').Path
        Start-Process -FilePath $Studio -ArgumentList @('--task', 'EditFile', '--localPlaceFile', ('"' + $place + '"'))
    }
} finally {
    Pop-Location
}
