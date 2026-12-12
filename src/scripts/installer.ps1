######################################################
# Arturo
# Programming Language + Bytecode VM compiler
# (c) 2019-2026 Yanis Zafirópulos
#
# @file: installer.ps1
######################################################

################################################
# CONSTANTS
################################################

$BASE_URL = "https://arturo-lang.io"
$INSTALL_DIR = "$env:USERPROFILE\.arturo"
$BIN_DIR = "$INSTALL_DIR\bin"
$TMP_DIR = ""

$VERSION_TYPE = "%<[channel]>%"

# where the files are: "" (stable), "latest/" or "test/"
# (and "", if the script hasn't been preprocessed)
$BASE_PATH = "%<[basePath]>%"
if ($BASE_PATH.StartsWith("%<")) { $BASE_PATH = "" }

# with UI (webview, dialogs, clipboard) or not:
# the default is without (i.e. no dependencies at all)
$WITH_UI = $null

# Parse arguments
foreach ($arg in $args) {
    if ($arg -eq "--ui") {
        $WITH_UI = $true
    }
    if ($arg -eq "--mini" -or $arg -eq "-m") {
        # older releases' name for it
        $WITH_UI = $false
    }
}

################################################
# COLORS
################################################

function Write-Color {
    param(
        [string]$Text,
        [string]$Color = "White"
    )
    Write-Host $Text -ForegroundColor $Color -NoNewline
}

function Write-ColorLine {
    param(
        [string]$Text,
        [string]$Color = "White"
    )
    Write-Host $Text -ForegroundColor $Color
}

function Write-Error-Custom {
    param([string]$Message)
    Write-ColorLine " X $Message" "Red"
    # (not `exit`: run through `iex`, that would close the whole session -
    # `Main` takes care of it)
    throw [System.OperationCanceledException]::new($Message)
}

function Write-Info {
    param([string]$Message)
    Write-ColorLine "      $Message" "DarkGray"
}

function Write-Info-NoNewline {
    param([string]$Message)
    Write-Color "      $Message" "DarkGray"
}

function Write-Section {
    param([string]$Message)
    Write-Host " "
    Write-Color " * " "Magenta"
    Write-ColorLine $Message "White"
}

################################################
# UTILITIES
################################################

function Test-Command {
    param([string]$Command)
    try {
        Get-Command $Command -ErrorAction Stop | Out-Null
        return $true
    } catch {
        return $false
    }
}

function Get-WebContent {
    param(
        [string]$Url,
        [string]$OutFile
    )
    
    try {
        if ($OutFile) {
            Invoke-WebRequest -Uri $Url -OutFile $OutFile -UseBasicParsing
        } else {
            # Use Invoke-RestMethod for plain text to avoid encoding issues
            $content = Invoke-RestMethod -Uri $Url
            return $content.Trim()
        }
    } catch {
        throw "Download failed: $_"
    }
}

function Show-Header {
    Write-ColorLine "              _                    " "Green"
    Write-ColorLine "             | |                   " "Green"
    Write-ColorLine "    __ _ _ __| |_ _   _ _ __ ___   " "Green"
    Write-ColorLine "   / _`` | '__| __| | | | '__/ _ \  " "Green"
    Write-ColorLine "  | (_| | |  | |_| |_| | | | (_) | " "Green"
    Write-ColorLine "   \__,_|_|   \__|\__,_|_|  \___/  " "Green"
    Write-ColorLine "   (c)2019-2026 Yanis Zafiropulos" "Green"
    Write-ColorLine " " "Cyan"
    Write-ColorLine "=======================================================" "Cyan"
    Write-ColorLine " > Installer" "Cyan"
    Write-ColorLine "=======================================================" "Cyan"
}

function Show-Footer {
    Write-ColorLine " " "Cyan"
    Write-ColorLine "=======================================================" "Cyan"
    Write-ColorLine " > Quick setup" "Cyan"
    Write-ColorLine "=======================================================" "Cyan"
    Write-ColorLine " " "White"
    Write-ColorLine "   Arturo has been successfully installed!" "White"
    Write-ColorLine "  " "White"
    Write-ColorLine "   To be able to run it from anywhere," "White"
    Write-ColorLine "   update your `$PATH:" "White"
    Write-ColorLine "       `$env:PATH = `"`$env:USERPROFILE\.arturo\bin;`$env:PATH`"" "DarkGray"
    Write-ColorLine "  " "White"
    Write-ColorLine "   Add it to your PowerShell profile" "White"
    Write-ColorLine "   to set it automatically on every session." "White"
    Write-ColorLine "  " "White"
    
    if ($script:MISSING_PACKAGES) {
        Write-ColorLine "   Missing dependencies:" "White"
        Write-ColorLine "       $script:MISSING_PACKAGES" "DarkGray"
        Write-ColorLine "  " "White"
    }
    
    Write-ColorLine "   Rock on!" "White"
    Write-ColorLine " " "White"
}

################################################
# DETECTION
################################################

function Detect-System {
    # Determine OS and Architecture
    $script:OS = "windows"
    
    if (-not [Environment]::Is64BitOperatingSystem) {
        Write-Error-Custom "32-bit Windows is not supported"
    }

    # PROCESSOR_ARCHITEW6432 holds the real one, if we're running emulated
    $cpu = if ($env:PROCESSOR_ARCHITEW6432) { $env:PROCESSOR_ARCHITEW6432 } else { $env:PROCESSOR_ARCHITECTURE }
    if ($cpu -ne "ARM64") {
        # an x64 PowerShell on ARM64 may still say AMD64: ask the CPU itself (12 = ARM64)
        try { if ((Get-CimInstance Win32_Processor -ErrorAction Stop | Select-Object -First 1).Architecture -eq 12) { $cpu = "ARM64" } } catch {}
    }
    $script:ARCH = if ($cpu -eq "ARM64") { "arm64" } else { "amd64" }
    
    # Determine shell
    $script:SHELL_RC = "`$PROFILE (PowerShell profile)"
    
    # Check for download capability (PowerShell has Invoke-WebRequest built-in)
    $script:DOWNLOAD_TOOL = "Invoke-WebRequest"
    
    Write-Info "os: $script:OS"
    Write-Info "arch: $script:ARCH"
    Write-Info "shell: PowerShell"
    Write-Info "downloader: $script:DOWNLOAD_TOOL"
}

################################################
# DEPENDENCIES
################################################

function Check-Dependencies {
    # Windows binaries are self-contained: even the ones with UI
    # only need WebView2 - which comes with Windows itself
    $script:MISSING_PACKAGES = ""
}

function Test-Url {
    param([string]$Url)
    try {
        Invoke-WebRequest -Uri $Url -Method Head -UseBasicParsing | Out-Null
        return $true
    } catch {
        return $false
    }
}

################################################
# DOWNLOAD & INSTALL
################################################

function Get-Version {
    $path = $BASE_PATH
    $version_url = "$BASE_URL/${path}files/VERSION"
    
    try {
        $script:VERSION = (Get-WebContent -Url $version_url).Trim()
        Write-Info "version: $script:VERSION"
    } catch {
        Write-Error-Custom "Could not fetch version information"
    }
}

function Download-Arturo {
    $path = $BASE_PATH
    $ARTIFACT_NAME = "arturo-$script:VERSION-$script:OS-$script:ARCH"

    # current releases: nothing for builds without UI, -ui for the ones with
    # older ones: nothing for full builds (with UI), -mini for the rest
    # (& for those, full builds are still the default)
    $withUI = $WITH_UI
    if (Test-Url "$BASE_URL/${path}files/${ARTIFACT_NAME}-ui.zip") {
        if ($withUI -eq $true) { $ARTIFACT_NAME = "$ARTIFACT_NAME-ui" }
        else { $withUI = $false }
    } else {
        if ($withUI -eq $false) { $ARTIFACT_NAME = "$ARTIFACT_NAME-mini" }
        else { $withUI = $true }
    }
    Write-Info "ui: $(if ($withUI) { 'yes' } else { 'no' })"
    
    # Create temporary directory
    $script:TMP_DIR = Join-Path $env:TEMP "arturo-install-$(Get-Random)"
    New-Item -ItemType Directory -Path $script:TMP_DIR -Force | Out-Null
    
    $url = "$BASE_URL/${path}files/${ARTIFACT_NAME}.zip"
    
    Write-Info-NoNewline "archive: ${path}files/${ARTIFACT_NAME}.zip"
    Write-Host " "
    
    $zipPath = Join-Path $script:TMP_DIR "arturo.zip"
    
    try {
        Get-WebContent -Url $url -OutFile $zipPath
    } catch {
        if ($script:ARCH -eq "arm64") {
            # no arm64 build for this version? the amd64 one runs fine under emulation
            Write-Info "no arm64 build available: falling back to amd64"
            $script:ARCH = "amd64"
            Cleanup
            Download-Arturo
            return
        }
        Write-Error-Custom "Download failed. Something went wrong, please check your connection."
    }
    
    # Extract archive
    try {
        Expand-Archive -Path $zipPath -DestinationPath $script:TMP_DIR -Force
    } catch {
        Write-Error-Custom "Failed to extract archive"
    }
}

function Install-Arturo {
    Write-Info "into: $BIN_DIR"
    
    # Create installation directory
    if (-not (Test-Path $BIN_DIR)) {
        try {
            New-Item -ItemType Directory -Path $BIN_DIR -Force | Out-Null
        } catch {
            Write-Error-Custom "Could not create installation directory"
        }
    }
    
    # Copy files
    $filesToCopy = @(
        @{ Source = "arturo.exe"; Required = $true }
    )
    
    $foundBinary = $false
    
    foreach ($file in $filesToCopy) {
        $sourcePath = Join-Path $script:TMP_DIR $file.Source
        if (Test-Path $sourcePath) {
            try {
                Copy-Item -Path $sourcePath -Destination $BIN_DIR -Force
                if ($file.Source -eq "arturo.exe") {
                    $foundBinary = $true
                }
            } catch {
                Write-Error-Custom "Failed to copy $($file.Source) (is Arturo still running?)"
            }
        } elseif ($file.Required) {
            Write-Error-Custom "$($file.Source) not found in archive"
        }
    }
    
    # Copy DLL files if present
    $dllFiles = Get-ChildItem -Path $script:TMP_DIR -Filter "*.dll" -ErrorAction SilentlyContinue
    if ($dllFiles) {
        foreach ($dll in $dllFiles) {
            try {
                Copy-Item -Path $dll.FullName -Destination $BIN_DIR -Force
            } catch {
                Write-Error-Custom "Failed to copy DLL files (is Arturo still running?)"
            }
        }
    }
    
    if (-not $foundBinary) {
        Write-Error-Custom "Binary not found in archive"
    }
}

function Cleanup {
    if ($script:TMP_DIR -and (Test-Path $script:TMP_DIR)) {
        try {
            Remove-Item -Path $script:TMP_DIR -Recurse -Force -ErrorAction SilentlyContinue
        } catch {
            # Ignore cleanup errors
        }
    }
}

################################################
# MAIN
################################################

function Main {
    # (here & not on top: run through `iex`, the script shares the
    # user's own scope - and it would stay like this for them, too)
    $ErrorActionPreference = "Stop"

    # (with a progress bar, Windows PowerShell's downloads are really slow)
    $ProgressPreference = "SilentlyContinue"

    $failed = $false
    try {
        Show-Header
        
        Write-Section "Checking environment..."
        Detect-System
        
        Write-Section "Resolving version..."
        Get-Version
        
        Write-Section "Downloading..."
        Download-Arturo
        
        Write-Section "Checking dependencies..."
        Check-Dependencies
        
        Write-Section "Installing..."
        Install-Arturo
        
        Write-Section "Done!"
        Show-Footer
    } catch [System.OperationCanceledException] {
        # (we've already said what went wrong)
        $failed = $true
    } finally {
        Cleanup
    }

    # an exit code, only if we're running from a file:
    # otherwise, it would be the user's session that's gone
    if ($failed -and $PSCommandPath) { exit 1 }
}

# Run main function
Main