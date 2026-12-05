param(
    [string]$Java = "java",
    [string]$Bob = ".local/bob.jar"
)
$ErrorActionPreference = "Stop"
Push-Location (Split-Path -Parent $PSScriptRoot)
try {
    $Bob = (Resolve-Path -LiteralPath $Bob).Path
    & $Java -jar $Bob --platform x86_64-win32 --variant release --archive `
        --output .local/release-build --bundle-output dist/windows-0.7.0 build bundle
    if ($LASTEXITCODE -ne 0) {
        throw "Defold Bob exited with code $LASTEXITCODE"
    }

    $bundle = "dist/windows-0.7.0/Urban Flow TD"
    Copy-Item -LiteralPath "assets/OFL-GolosText.txt" -Destination $bundle
    Compress-Archive -LiteralPath $bundle -DestinationPath "dist/Urban-Flow-TD-Windows-x64.zip" -Force
} finally {
    Pop-Location
}
