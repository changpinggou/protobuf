# protobuf-lite Android static library build script
# Run with: .\build_android_xcframework.ps1
# Requires: ANDROID_NDK_HOME or ANDROID_HOME environment variable

$ErrorActionPreference = "Stop"

# Set working directory
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$ProtobufRoot = $ScriptDir
$BuildDir = Join-Path $ProtobufRoot "build-android"
$OutputDir = Join-Path $ProtobufRoot "protobuflite-android-static-cpp"
$InstallDir = Join-Path $ProtobufRoot "install-android"

# Android deployment target
$AndroidMinSdk = 21

# Clean old builds
if (Test-Path $BuildDir) { Remove-Item -Recurse -Force $BuildDir }
if (Test-Path $OutputDir) { Remove-Item -Recurse -Force $OutputDir }
if (Test-Path $InstallDir) { Remove-Item -Recurse -Force $InstallDir }

# Create output directory
$OutputLibs = Join-Path $OutputDir "libs"
New-Item -ItemType Directory -Path $OutputLibs -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $OutputDir "include") -Force | Out-Null

# Android architecture list
$Architectures = @("arm64-v8a", "armeabi-v7a", "x86", "x86_64")

# Check CMake
$CMake = Get-Command cmake -ErrorAction SilentlyContinue
if (-not $CMake) {
    Write-Host "Error: CMake not found" -ForegroundColor Red
    exit 1
}
Write-Host "Using CMake: $($CMake.Source)" -ForegroundColor Cyan

# Android NDK path
$AndroidNdkHome = $env:ANDROID_NDK_HOME

if ([string]::IsNullOrEmpty($AndroidNdkHome)) {
    # Try to find NDK automatically from ANDROID_HOME or ANDROID_SDK_ROOT
    $AndroidSdkRoot = $env:ANDROID_HOME
    if ([string]::IsNullOrEmpty($AndroidSdkRoot)) {
        $AndroidSdkRoot = $env:ANDROID_SDK_ROOT
    }

    if (-not [string]::IsNullOrEmpty($AndroidSdkRoot)) {
        $NdkPath = Join-Path $AndroidSdkRoot "ndk"
        if (Test-Path $NdkPath) {
            # Find the latest NDK version
            $LatestNdk = Get-ChildItem -Path $NdkPath -Directory -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -match '^\d+\.' } |
                Sort-Object Name -Descending |
                Select-Object -First 1
            if ($LatestNdk) {
                $AndroidNdkHome = $LatestNdk.FullName
            }
        }
    }

    if ([string]::IsNullOrEmpty($AndroidNdkHome)) {
        # Try other common paths
        $PossiblePaths = @(
            "C:\Android\Sdk\ndk",
            "C:\Android\ndk",
            "${env:ProgramFiles}\Android\Sdk\ndk",
            "${env:USERPROFILE}\Android\Sdk\ndk"
        )

        foreach ($path in $PossiblePaths) {
            if (Test-Path $path) {
                $LatestNdk = Get-ChildItem -Path $path -Directory -ErrorAction SilentlyContinue |
                    Where-Object { $_.Name -match '^\d+\.' } |
                    Sort-Object Name -Descending |
                    Select-Object -First 1
                if ($LatestNdk) {
                    $AndroidNdkHome = $LatestNdk.FullName
                    break
                }
            }
        }
    }

    if ([string]::IsNullOrEmpty($AndroidNdkHome)) {
        Write-Host "Error: ANDROID_NDK_HOME not set and no NDK found in default locations" -ForegroundColor Red
        Write-Host "Please set ANDROID_NDK_HOME to your Android NDK path" -ForegroundColor Yellow
        exit 1
    }
}

Write-Host "Using Android NDK Home: $AndroidNdkHome" -ForegroundColor Cyan

# Find the latest NDK version (if AndroidNdkHome points to ndk folder, not a specific version)
$NDKVersion = $AndroidNdkHome

# Check if AndroidNdkHome is the ndk folder (contains version subdirs), not a specific version
$NdkDir = Get-ChildItem -Path $AndroidNdkHome -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^\d+\.' }
if ($NdkDir -and $NdkDir[0].Name -ne (Split-Path $AndroidNdkHome -Leaf)) {
    $NDKVersion = $NdkDir[0].FullName
}

Write-Host "Using Android NDK: $NDKVersion" -ForegroundColor Cyan

# Check for Ninja - download if needed
$NinjaPath = $null
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$NinjaDir = Join-Path $ScriptDir "ninja"
$NinjaExe = Join-Path $NinjaDir "ninja.exe"

if (-not (Test-Path $NinjaExe)) {
    Write-Host "Downloading Ninja..." -ForegroundColor Cyan
    New-Item -ItemType Directory -Path $NinjaDir -Force | Out-Null

    # Download ninja for Windows
    $NinjaZip = Join-Path $ScriptDir "ninja-win.zip"
    $NinjaUrl = "https://github.com/ninja-build/ninja/releases/download/v1.11.1/ninja-win.zip"

    try {
        Invoke-WebRequest -Uri $NinjaUrl -OutFile $NinjaZip -UseBasicParsing
        Expand-Archive -Path $NinjaZip -DestinationPath $NinjaDir -Force
        Remove-Item $NinjaZip -Force
        Write-Host "Ninja downloaded and extracted" -ForegroundColor Green
    } catch {
        Write-Host "Warning: Failed to download Ninja: $_" -ForegroundColor Yellow
    }
}

if (Test-Path $NinjaExe) {
    $NinjaPath = $NinjaExe
    $Generator = "Ninja"
    $BuildTool = $NinjaPath
    Write-Host "Using Ninja: $NinjaPath" -ForegroundColor Cyan
} else {
    Write-Host "Error: Ninja not found and could not be downloaded" -ForegroundColor Red
    exit 1
}

# Find Toolchain path
$Toolchain = Join-Path $NDKVersion "toolchains\llvm\prebuilt\windows-x86_64"
if (-not (Test-Path $Toolchain)) {
    $Toolchain = Join-Path $NDKVersion "toolchains\llvm\prebuilt\darwin-x86_64"
}
if (-not (Test-Path $Toolchain)) {
    $Toolchain = Join-Path $NDKVersion "toolchains\llvm\prebuilt\linux-x86_64"
}

if (-not (Test-Path $Toolchain)) {
    Write-Host "Error: Could not find toolchain" -ForegroundColor Red
    exit 1
}

Write-Host "Using Toolchain: $Toolchain" -ForegroundColor Cyan

# Build each architecture
foreach ($Arch in $Architectures) {
    Write-Host "==========================================" -ForegroundColor Cyan
    Write-Host "Building for Android ${Arch}..." -ForegroundColor Cyan
    Write-Host "==========================================" -ForegroundColor Cyan

    $ArchBuildDir = Join-Path $BuildDir $Arch
    New-Item -ItemType Directory -Path $ArchBuildDir -Force | Out-Null

    # Set CMake parameters based on architecture
    switch ($Arch) {
        "arm64-v8a" {
            $AndroidAbi = "arm64-v8a"
            $CMAKE_TARGET = "aarch64-linux-android"
        }
        "armeabi-v7a" {
            $AndroidAbi = "armeabi-v7a"
            $CMAKE_TARGET = "arm-linux-androideabi"
        }
        "x86" {
            $AndroidAbi = "x86"
            $CMAKE_TARGET = "i686-linux-android"
        }
        "x86_64" {
            $AndroidAbi = "x86_64"
            $CMAKE_TARGET = "x86_64-linux-android"
        }
    }

    # Configure CMake - use forward slashes for toolchain file path
    $ToolchainFile = Join-Path $NDKVersion "build\cmake\android.toolchain.cmake"
    $ToolchainFile = $ToolchainFile -replace '\\', '/'

    Write-Host "Toolchain file: $ToolchainFile"

    $CMakeArgs = @(
        "-S", $ProtobufRoot,
        "-B", $ArchBuildDir,
        "-G", $Generator
    )

    # Add Ninja path if available
    if ($BuildTool) {
        $CMakeArgs += "-DCMAKE_MAKE_PROGRAM=$BuildTool"
    }

    $CMakeArgs += @(
        "-DCMAKE_TOOLCHAIN_FILE=$ToolchainFile",
        "-DCMAKE_BUILD_TYPE=Release",
        "-DCMAKE_INSTALL_PREFIX=$InstallDir",
        "-DANDROID_ABI=$AndroidAbi",
        "-DANDROID_NDK=$NDKVersion",
        "-DANDROID_NATIVE_API_LEVEL=$AndroidMinSdk",
        "-DANDROID_STL=c++_shared",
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
    cmake --build $ArchBuildDir --config Release -j (Get-CimInstance Win32_ComputerSystem).NumberOfProcessors
    if ($LASTEXITCODE -ne 0) { exit 1 }

    # Install
    Write-Host "Installing..."
    cmake --install $ArchBuildDir --config Release
    if ($LASTEXITCODE -ne 0) { exit 1 }

    # Copy library to output directory
    $ArchOutputDir = Join-Path $OutputLibs $Arch
    New-Item -ItemType Directory -Path $ArchOutputDir -Force | Out-Null

    $LibPattern = Join-Path $ArchBuildDir "libprotobuf-lite.a"
    if (Test-Path $LibPattern) {
        $DestLib = Join-Path $ArchOutputDir "libprotobuf-lite.a"
        Copy-Item $LibPattern -Destination $DestLib -Force
        Write-Host "Copied: $LibPattern -> $DestLib" -ForegroundColor Green
    } else {
        Write-Host "Warning: No libprotobuf-lite found for $Arch" -ForegroundColor Yellow
    }
}

Write-Host ""
Write-Host "==========================================" -ForegroundColor Cyan
Write-Host "Copying headers..." -ForegroundColor Cyan
Write-Host "==========================================" -ForegroundColor Cyan

# Copy headers
$TempInstallInclude = Join-Path $InstallDir "include"
if (Test-Path $TempInstallInclude) {
    Copy-Item -Path "$TempInstallInclude\*" -Destination (Join-Path $OutputDir "include") -Recurse -Force
    Write-Host "Copied headers to $OutputDir\include" -ForegroundColor Green
}

# Clean temp install
if (Test-Path $InstallDir) { Remove-Item -Recurse -Force $InstallDir }

Write-Host ""
Write-Host "==========================================" -ForegroundColor Cyan
Write-Host "Build complete!" -ForegroundColor Green
Write-Host "Output: $OutputDir" -ForegroundColor Green
Write-Host "==========================================" -ForegroundColor Cyan

# List output structure
Write-Host ""
Write-Host "Output structure:" -ForegroundColor Cyan
Get-ChildItem -Path $OutputDir -Recurse -File | ForEach-Object { $_.FullName.Replace($OutputDir, "") }

Write-Host ""
Write-Host "==========================================" -ForegroundColor Cyan
Write-Host "Zipping and Uploading..." -ForegroundColor Cyan
Write-Host "==========================================" -ForegroundColor Cyan

# Call Python script for zip and upload
Set-Location $ProtobufRoot
python "$ProtobufRoot\protobuf_upload.py" --platform android

Write-Host ""
Write-Host "==========================================" -ForegroundColor Green
Write-Host "All done!" -ForegroundColor Green
Write-Host "==========================================" -ForegroundColor Cyan
