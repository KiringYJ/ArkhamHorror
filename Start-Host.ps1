# Launch the private host panel from a checkout or a prebuilt bundle.
$ErrorActionPreference = 'Stop'
$rebuild = $false
$managerArgs = @()
foreach ($option in $args) {
    switch ($option) {
        '--rebuild' { $rebuild = $true }
        '--no-browser' { $managerArgs = @('--no-browser') }
        '--help' { Write-Output 'Usage: ./Start-Host.ps1 [--rebuild] [--no-browser]'; exit 0 }
        default { throw "Unknown option: $option. Use --help for usage." }
    }
}

Push-Location -LiteralPath $PSScriptRoot
try {
    $manager = Join-Path $PSScriptRoot 'backend/arkham-host/bin/arkham-host.exe'
    $missing = @('index.html', 'panel.js', 'panel.css', 'mark.svg') |
        Where-Object { -not (Test-Path -LiteralPath "frontend/dist-host/$_" -PathType Leaf) }
    if ($rebuild -or $missing) {
        Write-Output 'Building the Vue host panel...'
        Push-Location -LiteralPath 'frontend'
        try {
            if (-not (Test-Path -LiteralPath 'node_modules/.bin/vite.cmd' -PathType Leaf)) {
                npm.cmd ci
                if ($LASTEXITCODE -ne 0) { throw 'Failed to install frontend dependencies.' }
            }
            npm.cmd run build:host
            if ($LASTEXITCODE -ne 0) { throw 'Host panel build failed.' }
        } finally { Pop-Location }
    }
    if ($rebuild -or -not (Test-Path -LiteralPath $manager -PathType Leaf)) {
        Write-Output 'Building the Haskell host manager...'
        Push-Location -LiteralPath 'backend/arkham-host'
        try {
            stack.exe build --copy-bins --local-bin-path bin
            if ($LASTEXITCODE -ne 0) { throw 'Host manager build failed.' }
        } finally { Pop-Location }
    }
    & $manager @managerArgs
    exit $LASTEXITCODE
} finally { Pop-Location }
