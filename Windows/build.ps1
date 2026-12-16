$ErrorActionPreference = 'Stop'
Set-Location "$PSScriptRoot/.."
swift build -c release --product mytrill -Xlinker /SUBSYSTEM:WINDOWS -Xlinker /ENTRY:mainCRTStartup
if ($LASTEXITCODE) { throw 'Swift build failed' }
$bin = swift build -c release --show-bin-path
$runtime = Split-Path (where.exe swiftCore.dll | Select-Object -First 1)
$stage = Join-Path $PWD 'build/mytrill-windows-x64'
New-Item -ItemType Directory -Force $stage | Out-Null
Copy-Item "$bin/mytrill.exe" $stage
Copy-Item "$runtime/*.dll" $stage
Copy-Item README.md $stage
$vswhere = "${env:ProgramFiles(x86)}/Microsoft Visual Studio/Installer/vswhere.exe"
if (Test-Path $vswhere) {
    $vs = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    $crt = Get-Item "$vs/VC/Redist/MSVC/*/x64/Microsoft.VC*.CRT" | Sort-Object FullName -Descending | Select-Object -First 1
    if ($crt) { Copy-Item "$crt/*.dll" $stage }
}
$oldPath = $env:PATH
try {
    $env:PATH = "$env:SystemRoot\System32;$env:SystemRoot"
    $process = Start-Process "$stage/mytrill.exe" -ArgumentList '--smoke' -PassThru -WorkingDirectory $stage
    if (-not $process.WaitForExit(30000)) {
        $process.Kill()
        throw 'Smoke test timed out'
    }
    if ($process.ExitCode -ne 0) { throw "Smoke test failed ($($process.ExitCode))" }
    Write-Host 'Window, preferences, 32 alternating hits and results passed'
} finally {
    $env:PATH = $oldPath
}
