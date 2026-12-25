# Launch Arkham Host or an extracted Linux offline distribution.
$ErrorActionPreference = 'Stop'
$rebuild = $false
$managerArgs = @()
$hasDataDir = $false
$offline = $null
$distribution = $null
$linuxUser = $null
$action = $null
for ($i = 0; $i -lt $args.Count; $i++) {
    $option = $args[$i]
    switch ($option) {
        { $_ -in '--offline', '--distribution', '--user' } {
            $i++
            if ($i -ge $args.Count -or [string]::IsNullOrWhiteSpace($args[$i]) -or $args[$i] -like '-*') {
                throw "Missing value for $option."
            }
            switch ($option) {
                '--offline' {
                    if ($offline) { throw 'Supply only one package directory.' }
                    $offline = (Get-Item -LiteralPath $args[$i]).FullName
                }
                '--distribution' {
                    if ($distribution) { throw 'Supply only one distribution.' }
                    $distribution = $args[$i]
                }
                '--user' {
                    if ($linuxUser) { throw 'Supply only one Linux user.' }
                    $linuxUser = $args[$i]
                }
            }
        }
        { $_ -in '--status', '--stop', '--update' } {
            if ($action) { throw 'Choose one offline action.' }
            $action = $option.ToLowerInvariant()
        }
        '--rebuild' { $rebuild = $true }
        '--no-browser' { $managerArgs += '--no-browser' }
        '--data-dir' {
            $i++
            if ($hasDataDir -or $i -ge $args.Count -or $args[$i] -notmatch '^[a-zA-Z]:[\\/]') {
                throw 'Supply one absolute local path after --data-dir.'
            }
            $hasDataDir = $true
            $managerArgs += @('--data-dir', $args[$i])
        }
        '--help' {
            Write-Output 'Host panel: ./Start-Host.ps1 [--rebuild] [--no-browser] [--data-dir ABSOLUTE_PATH]'
            Write-Output 'Offline: ./Start-Host.ps1 [--offline DIRECTORY] [--distribution NAME] [--user NAME] [--no-browser | --status | --stop | --update]'
            Write-Output 'Omit --offline DIRECTORY inside the extracted package.'
            exit 0
        }
        default { throw "Unknown option: $option. Use --help for usage." }
    }
}

if (!$offline -and (Test-Path -LiteralPath "$PSScriptRoot/game/start.sh" -PathType Leaf)) {
    $offline = $PSScriptRoot
}
if ($offline) {
    if ($rebuild -or $hasDataDir) { throw '--rebuild and --data-dir require the Docker host panel.' }
    if ($action -and $managerArgs.Count) { throw '--no-browser is only valid when starting the game.' }
    foreach ($file in 'start-host.sh', 'game/start.sh', 'game/update.sh') {
        if (!(Test-Path -LiteralPath (Join-Path $offline $file) -PathType Leaf)) {
            throw "Missing $file. Select the extracted offline package directory."
        }
    }
    $wsl = Get-Command wsl.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (!$wsl) {
        throw 'Install WSL 2 and set up Ubuntu before starting the offline package.'
    }
    $wslArgs = @()
    if ($distribution) { $wslArgs += @('--distribution', $distribution) }
    if (!$linuxUser) {
        # Prefer the account used by older packages so existing saves remain visible.
        $legacy = & $wsl.Source @wslArgs --exec getent passwd arkham
        if ($LASTEXITCODE -eq 0 -and $legacy -match '^arkham:') { $linuxUser = 'arkham' }
    }
    if ($linuxUser) { $wslArgs += @('--user', $linuxUser) }
    if ($action) { $managerArgs += $action }
    & $wsl.Source @wslArgs --cd $offline --exec bash ./start-host.sh @managerArgs
    exit $LASTEXITCODE
}
if ($action -or $distribution -or $linuxUser) { throw 'Select a package with --offline DIRECTORY.' }

Push-Location -LiteralPath $PSScriptRoot
try {
    $manager = Join-Path $PSScriptRoot 'backend/arkham-host/bin/arkham-host.exe'
    # Image selection and invitation policy must match the checkout.
    if (Test-Path -LiteralPath $manager -PathType Leaf) {
        $built = (Get-Item -LiteralPath $manager).LastWriteTimeUtc
        foreach ($source in 'Images.hs', 'Controller.hs', 'Tunnel.hs', 'Verify.hs') {
            $path = "backend/arkham-host/src/$source"
            if ((Test-Path -LiteralPath $path -PathType Leaf) -and (Get-Item -LiteralPath $path).LastWriteTimeUtc -gt $built) {
                $rebuild = $true
            }
        }
    }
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
        $previousEncoding = [Console]::OutputEncoding
        try {
            # Stack diagnostics can contain characters outside the Windows code page.
            [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
            stack.exe build --copy-bins --local-bin-path bin
            if ($LASTEXITCODE -ne 0) { throw 'Host manager build failed.' }
        } finally {
            [Console]::OutputEncoding = $previousEncoding
            Pop-Location
        }
    }
    & $manager @managerArgs
    exit $LASTEXITCODE
} finally { Pop-Location }
