# Run the full Scintilla GT3 test suite.
# Usage (from the repo root):
#   powershell -ExecutionPolicy Bypass -File tools\run_all_tests.ps1
# Add -Quiet to only print the summary.

param(
    [switch]$Quiet
)

$ErrorActionPreference = 'Continue'
$failed = @()
$pyPass = 0
$jsPass = 0

$pythonTests = Get-ChildItem -Path (Join-Path $PSScriptRoot '.') -Filter 'test_*.py' | Sort-Object Name
foreach ($test in $pythonTests) {
    if (-not $Quiet) { "== python $($test.Name) ==" }
    if ($Quiet) {
        python $test.FullName > $null 2>&1
    } else {
        python $test.FullName
    }
    if ($LASTEXITCODE -ne 0) {
        $failed += "python: $($test.Name)"
        if ($Quiet) { "FAIL  python $($test.Name)" }
    } else {
        $pyPass++
    }
}

$jsTests = Get-ChildItem -Path (Join-Path $PSScriptRoot '.') -Filter 'test_*.js' | Sort-Object Name
foreach ($test in $jsTests) {
    if (-not $Quiet) { "== node $($test.Name) ==" }
    if ($Quiet) {
        node $test.FullName > $null 2>&1
    } else {
        node $test.FullName
    }
    if ($LASTEXITCODE -ne 0) {
        $failed += "node: $($test.Name)"
        if ($Quiet) { "FAIL  node $($test.Name)" }
    } else {
        $jsPass++
    }
}

$luaFiles = @(
    'lua/common/gt3/nativeRacecraft.lua',
    'lua/common/gt3/raceSoloBattle.lua',
    'lua/vehicle/gt3/nativeAi.lua',
    'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/script.lua'
)
if (-not $Quiet) { "== lua syntax ==" }
node (Join-Path $PSScriptRoot 'check_lua_syntax.js') @luaFiles
if ($LASTEXITCODE -ne 0) {
    $failed += 'lua syntax'
}

""
"Python tests passed: $pyPass / $($pythonTests.Count)"
"Node tests passed:   $jsPass / $($jsTests.Count)"
"Lua syntax checked:  $($luaFiles.Count) files"

if ($failed.Count -gt 0) {
    ""
    "FAILED:"
    $failed | ForEach-Object { "  - $_" }
    exit 1
}

""
"ALL TESTS PASSED"
