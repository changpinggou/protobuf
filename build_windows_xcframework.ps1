# protobuf-lite Windows static library build script
# Run with: .\build_windows_xcframework.ps1
# To build specific platform: .\build_windows_xcframework.ps1 -Platform x64 -Configuration Release

param(
    [string]$Platform = "x64",
    [string]$Configuration = "Release"
)

$ErrorActionPreference = "Stop"

# Set working directory
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$ProtobufRoot = $ScriptDir
$BuildDir = Join-Path $ProtobufRoot "build-windows"
$OutputDir = Join-Path $ProtobufRoot "protobuflite-windows-static-cpp"

# Clean old builds
if (Test-Path $BuildDir) { Remove-Item -Recurse -Force $BuildDir }
if (Test-Path $OutputDir) { Remove-Item -Recurse -Force $OutputDir }

# Create output directories
$OutputLibs = Join-Path $OutputDir "libs"
New-Item -ItemType Directory -Path (Join-Path $OutputLibs "x64\Debug") -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $OutputLibs "x64\Release") -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $OutputLibs "x86\Debug") -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $OutputLibs "x86\Release") -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $OutputDir "include") -Force | Out-Null

# Check CMake
$CMake = Get-Command cmake -ErrorAction SilentlyContinue
if (-not $CMake) {
    Write-Host "Error: CMake not found" -ForegroundColor Red
    exit 1
}

Write-Host "Using CMake: $($CMake.Source)"

# Check Visual Studio
$VSWhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
$VSPath = ""
if (Test-Path $VSWhere) {
    $VSPath = & $VSWhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
}

$Architectures = @("x64", "x86")
$BuildTypes = @("Debug", "Release")

foreach ($Arch in $Architectures) {
    foreach ($BuildType in $BuildTypes) {
        Write-Host "==========================================" -ForegroundColor Cyan
        Write-Host "Building Windows $Arch $BuildType..." -ForegroundColor Cyan
        Write-Host "==========================================" -ForegroundColor Cyan

        $ArchBuildDir = Join-Path $BuildDir "${Arch}_${BuildType}"
        New-Item -ItemType Directory -Path $ArchBuildDir -Force | Out-Null

        # Configure with CMake
        $Generator = "Visual Studio 16 2019"
        $ArchFlag = if ($Arch -eq "x64") { "x64" } else { "Win32" }

        $CMakeArgs = @(
            "-S", $ProtobufRoot,
            "-B", $ArchBuildDir,
            "-G", $Generator,
            "-A", $ArchFlag,
            "-DCMAKE_BUILD_TYPE=$BuildType",
            "-DCMAKE_INSTALL_PREFIX=$(Join-Path $OutputDir "temp_install")",
            "-Dprotobuf_BUILD_SHARED_LIBS=OFF",
            "-Dprotobuf_BUILD_TESTS=OFF",
            "-Dprotobuf_BUILD_CONFORMANCE=OFF",
            "-Dprotobuf_BUILD_EXAMPLES=OFF",
            "-Dprotobuf_BUILD_LIBPROTOC=OFF",
            "-Dprotobuf_DISABLE_RTTI=OFF"
        )

        Write-Host "Running CMake configure..."
        cmake @CMakeArgs
        if ($LASTEXITCODE -ne 0) { exit 1 }

        # Build
        Write-Host "Building..."
        cmake --build $ArchBuildDir --config $BuildType -j (Get-CimInstance Win32_ComputerSystem).NumberOfProcessors
        if ($LASTEXITCODE -ne 0) { exit 1 }

        # Install
        Write-Host "Installing..."
        cmake --install $ArchBuildDir --config $BuildType
        if ($LASTEXITCODE -ne 0) { exit 1 }

        # Copy library
        $LibPattern = Join-Path $ArchBuildDir "$BuildType\libprotobuf-lite*.lib"
        $LibFiles = Get-ChildItem -Path $LibPattern -ErrorAction SilentlyContinue

        if ($LibFiles) {
            $DestLib = Join-Path $OutputLibs "$Arch\$BuildType\libprotobuf-lite.lib"
            Copy-Item $LibFiles[0].FullName -Destination $DestLib -Force
            Write-Host "Copied: $($LibFiles[0].Name) -> $DestLib" -ForegroundColor Green
        } else {
            Write-Host "Warning: No libprotobuf-lite found for $Arch $BuildType" -ForegroundColor Yellow
        }
    }
}

Write-Host ""
Write-Host "==========================================" -ForegroundColor Cyan
Write-Host "Copying headers..." -ForegroundColor Cyan
Write-Host "==========================================" -ForegroundColor Cyan

# Copy headers
$TempInstallInclude = Join-Path $OutputDir "temp_install\include"
if (Test-Path $TempInstallInclude) {
    Copy-Item -Path "$TempInstallInclude\*" -Destination (Join-Path $OutputDir "include") -Recurse -Force
    Write-Host "Copied headers to $OutputDir\include" -ForegroundColor Green
}

# Clean temp install
$TempInstall = Join-Path $OutputDir "temp_install"
if (Test-Path $TempInstall) { Remove-Item -Recurse -Force $TempInstall }

Write-Host ""
Write-Host "==========================================" -ForegroundColor Cyan
Write-Host "Build complete!" -ForegroundColor Green
Write-Host "Output: $OutputDir" -ForegroundColor Green
Write-Host "==========================================" -ForegroundColor Cyan

# List output
Write-Host ""
Write-Host "Output structure:" -ForegroundColor Cyan
Get-ChildItem -Path $OutputDir -Recurse -File | ForEach-Object { $_.FullName.Replace($OutputDir, "") }

Write-Host ""
Write-Host "==========================================" -ForegroundColor Cyan
Write-Host "Zipping and Uploading..." -ForegroundColor Cyan
Write-Host "==========================================" -ForegroundColor Cyan

# Call Python script for zip and upload
Set-Location $ProtobufRoot
python "$ProtobufRoot\protobuf_upload.py" --platform windows

Write-Host ""
Write-Host "==========================================" -ForegroundColor Green
Write-Host "All done!" -ForegroundColor Green
Write-Host "==========================================" -ForegroundColor Cyan
