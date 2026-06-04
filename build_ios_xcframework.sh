#!/bin/bash

# 设置工作目录
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROTOBUF_ROOT="${SCRIPT_DIR}"
BUILD_DIR="${PROTOBUF_ROOT}/build-ios"
OUTPUT_DIR="${PROTOBUF_ROOT}/ios-xcframework"
INSTALL_DIR="${PROTOBUF_ROOT}/install"

# iOS 部署目标
IOS_MIN_VERSION="12.0"

# 清理旧构建
rm -rf "${BUILD_DIR}"
rm -rf "${OUTPUT_DIR}"
rm -rf "${INSTALL_DIR}"

# 创建输出目录
mkdir -p "${OUTPUT_DIR}"

# iOS 架构列表
ARCHS=("arm64" "arm64-simulator" "x86_64")

# 检查 Xcode 是否安装
if ! command -v xcodebuild &> /dev/null; then
    echo "Error: Xcode not found. Please install Xcode."
    exit 1
fi

# 获取 Xcode SDK 路径
XCODE_SDK=$(xcrun --sdk iphoneos --show-sdk-path)
XCODE_SIM_SDK=$(xcrun --sdk iphonesimulator --show-sdk-path)

if [ -z "$XCODE_SDK" ]; then
    echo "Error: Could not find iOS SDK"
    exit 1
fi

echo "Using iOS SDK: $XCODE_SDK"
echo "Using Simulator SDK: $XCODE_SIM_SDK"

# 编译 iOS 设备架构
for ARCH in "${ARCHS[@]}"; do
    echo "=========================================="
    echo "Building iOS ${ARCH}..."
    echo "=========================================="

    ARCH_BUILD_DIR="${BUILD_DIR}/${ARCH}"
    mkdir -p "${ARCH_BUILD_DIR}"

    # 确定是设备还是模拟器
    if [ "${ARCH}" = "arm64" ]; then
        SDK_PATH="${XCODE_SDK}"
    elif [ "${ARCH}" = "arm64-simulator" ]; then
        SDK_PATH="${XCODE_SIM_SDK}"
    else
        SDK_PATH="${XCODE_SIM_SDK}"
    fi

    # 配置 CMake
    # arm64-simulator 需要使用 arm64 作为架构
    CMAKE_ARCH="${ARCH}"
    if [ "${ARCH}" = "arm64-simulator" ]; then
        CMAKE_ARCH="arm64"
    fi

    cmake -S "${PROTOBUF_ROOT}" -B "${ARCH_BUILD_DIR}" \
        -G "Unix Makefiles" \
        -DCMAKE_SYSTEM_NAME=iOS \
        -DCMAKE_SYSTEM_VERSION="${IOS_MIN_VERSION}" \
        -DCMAKE_OSX_ARCHITECTURES="${CMAKE_ARCH}" \
        -DCMAKE_OSX_SYSROOT="${SDK_PATH}" \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX="${INSTALL_DIR}" \
        -Dprotobuf_BUILD_SHARED_LIBS=OFF \
        -Dprotobuf_BUILD_TESTS=OFF \
        -Dprotobuf_BUILD_CONFORMANCE=OFF \
        -Dprotobuf_BUILD_EXAMPLES=OFF \
        -Dprotobuf_BUILD_LIBPROTOC=OFF \
        -Dprotobuf_DISABLE_RTTI=OFF

    # 编译
    cmake --build "${ARCH_BUILD_DIR}" --config Release -j$(sysctl -n hw.ncpu)

    # 安装（库和头文件）
    cmake --install "${ARCH_BUILD_DIR}" --config Release
done

# 编译 Mac Catalyst 架构
echo "=========================================="
echo "Building Mac Catalyst arm64..."
echo "=========================================="
CATALYST_ARM64_BUILD_DIR="${BUILD_DIR}/catalyst-arm64"
mkdir -p "${CATALYST_ARM64_BUILD_DIR}"

cmake -S "${PROTOBUF_ROOT}" -B "${CATALYST_ARM64_BUILD_DIR}" \
    -G "Unix Makefiles" \
    -DCMAKE_SYSTEM_NAME=iOS \
    -DCMAKE_SYSTEM_VERSION=13.1 \
    -DCMAKE_OSX_ARCHITECTURES="arm64" \
    -DCMAKE_OSX_SYSROOT="macosx" \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX="${INSTALL_DIR}" \
    -Dprotobuf_BUILD_SHARED_LIBS=OFF \
    -Dprotobuf_BUILD_TESTS=OFF \
    -Dprotobuf_BUILD_CONFORMANCE=OFF \
    -Dprotobuf_BUILD_EXAMPLES=OFF \
    -Dprotobuf_BUILD_LIBPROTOC=OFF \
    -Dprotobuf_DISABLE_RTTI=OFF \
    -DCMAKE_OSX_DEPLOYMENT_TARGET=13.1

cmake --build "${CATALYST_ARM64_BUILD_DIR}" --config Release -j$(sysctl -n hw.ncpu)
cmake --install "${CATALYST_ARM64_BUILD_DIR}" --config Release

echo "=========================================="
echo "Building Mac Catalyst x86_64..."
echo "=========================================="
CATALYST_X86_64_BUILD_DIR="${BUILD_DIR}/catalyst-x86_64"
mkdir -p "${CATALYST_X86_64_BUILD_DIR}"

cmake -S "${PROTOBUF_ROOT}" -B "${CATALYST_X86_64_BUILD_DIR}" \
    -G "Unix Makefiles" \
    -DCMAKE_SYSTEM_NAME=iOS \
    -DCMAKE_SYSTEM_VERSION=13.1 \
    -DCMAKE_OSX_ARCHITECTURES="x86_64" \
    -DCMAKE_OSX_SYSROOT="macosx" \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX="${INSTALL_DIR}" \
    -Dprotobuf_BUILD_SHARED_LIBS=OFF \
    -Dprotobuf_BUILD_TESTS=OFF \
    -Dprotobuf_BUILD_CONFORMANCE=OFF \
    -Dprotobuf_BUILD_EXAMPLES=OFF \
    -Dprotobuf_BUILD_LIBPROTOC=OFF \
    -Dprotobuf_DISABLE_RTTI=OFF \
    -DCMAKE_OSX_DEPLOYMENT_TARGET=13.1

cmake --build "${CATALYST_X86_64_BUILD_DIR}" --config Release -j$(sysctl -n hw.ncpu)
cmake --install "${CATALYST_X86_64_BUILD_DIR}" --config Release

echo ""
echo "=========================================="
echo "Creating XCFramework..."
echo "=========================================="

# 从 install 目录复制头文件（备用）
if [ -d "${INSTALL_DIR}/include" ]; then
    echo "Headers found in ${INSTALL_DIR}/include"
fi

# 收集每个架构的库文件路径
ARM64_LIB=""
ARM64_SIM_LIB=""
X86_64_LIB=""
CATALYST_ARM64_LIB=""
CATALYST_X86_64_LIB=""

# iOS
ARM64_LIB=$(find "${BUILD_DIR}/arm64" -name "libprotobuf-lite.a" -type f 2>/dev/null | head -1)
ARM64_SIM_LIB=$(find "${BUILD_DIR}/arm64-simulator" -name "libprotobuf-lite.a" -type f 2>/dev/null | head -1)
X86_64_LIB=$(find "${BUILD_DIR}/x86_64" -name "libprotobuf-lite.a" -type f 2>/dev/null | head -1)

# Mac Catalyst
CATALYST_ARM64_LIB=$(find "${BUILD_DIR}/catalyst-arm64" -name "libprotobuf-lite.a" -type f 2>/dev/null | head -1)
CATALYST_X86_64_LIB=$(find "${BUILD_DIR}/catalyst-x86_64" -name "libprotobuf-lite.a" -type f 2>/dev/null | head -1)

echo "iOS ARM64 lib: ${ARM64_LIB}"
echo "iOS ARM64 Simulator lib: ${ARM64_SIM_LIB}"
echo "iOS x86_64 lib: ${X86_64_LIB}"
echo "Catalyst ARM64 lib: ${CATALYST_ARM64_LIB}"
echo "Catalyst x86_64 lib: ${CATALYST_X86_64_LIB}"

# 手动创建 xcframework 目录结构
XCFRAMEWORK_PATH="${OUTPUT_DIR}/protobuflite-ios-static-cpp/protobuf-lite.xcframework"
rm -rf "${OUTPUT_DIR}/protobuflite-ios-static-cpp"
mkdir -p "${XCFRAMEWORK_PATH}/ios-arm64_armv7"
mkdir -p "${XCFRAMEWORK_PATH}/ios-arm64_x86_64-simulator"
mkdir -p "${XCFRAMEWORK_PATH}/ios-arm64_x86_64-maccatalyst"

# 复制库文件
cp "${ARM64_LIB}" "${XCFRAMEWORK_PATH}/ios-arm64_armv7/libprotobuf-lite.a"

# 合并模拟器库（arm64 + x86_64）
if [ -n "${ARM64_SIM_LIB}" ] && [ -n "${X86_64_LIB}" ] && [ -f "${ARM64_SIM_LIB}" ] && [ -f "${X86_64_LIB}" ]; then
    SIM_TEMP_LIB="${OUTPUT_DIR}/temp-sim-libprotobuf-lite.a"
    lipo -create "${ARM64_SIM_LIB}" "${X86_64_LIB}" -output "${SIM_TEMP_LIB}"
    echo "Created temp Simulator lib: ${SIM_TEMP_LIB}"
    lipo -info "${SIM_TEMP_LIB}"
    cp "${SIM_TEMP_LIB}" "${XCFRAMEWORK_PATH}/ios-arm64_x86_64-simulator/libprotobuf-lite.a"
    rm -f "${SIM_TEMP_LIB}"
    echo "Copied Simulator lib to xcframework"
else
    echo "ERROR: Simulator libs not found! ARM64_SIM: ${ARM64_SIM_LIB}, X86_64: ${X86_64_LIB}"
fi

# 合并 Mac Catalyst 库（先合并到临时目录，再复制到最终位置）
echo "Catalyst ARM64 lib: ${CATALYST_ARM64_LIB}"
echo "Catalyst x86_64 lib: ${CATALYST_X86_64_LIB}"
if [ -n "${CATALYST_ARM64_LIB}" ] && [ -n "${CATALYST_X86_64_LIB}" ] && [ -f "${CATALYST_ARM64_LIB}" ] && [ -f "${CATALYST_X86_64_LIB}" ]; then
    CATALYST_TEMP_LIB="${OUTPUT_DIR}/temp-catalyst-libprotobuf-lite.a"
    lipo -create "${CATALYST_ARM64_LIB}" "${CATALYST_X86_64_LIB}" -output "${CATALYST_TEMP_LIB}"
    echo "Created temp Catalyst lib: ${CATALYST_TEMP_LIB}"
    lipo -info "${CATALYST_TEMP_LIB}"
    cp "${CATALYST_TEMP_LIB}" "${XCFRAMEWORK_PATH}/ios-arm64_x86_64-maccatalyst/libprotobuf-lite.a"
    rm -f "${CATALYST_TEMP_LIB}"
    echo "Copied Catalyst lib to xcframework"
else
    echo "ERROR: Catalyst libs not found!"
fi

# 复制头文件到各目录
if [ -d "${INSTALL_DIR}/include" ]; then
    cp -r "${INSTALL_DIR}/include" "${XCFRAMEWORK_PATH}/ios-arm64_armv7/Headers"
    cp -r "${INSTALL_DIR}/include" "${XCFRAMEWORK_PATH}/ios-arm64_x86_64-simulator/Headers"
    cp -r "${INSTALL_DIR}/include" "${XCFRAMEWORK_PATH}/ios-arm64_x86_64-maccatalyst/Headers"
fi

# 创建 Info.plist
cat > "${XCFRAMEWORK_PATH}/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>libprotobuf-lite</string>
    <key>CFBundleIdentifier</key>
    <string>com.google.protobuf-lite</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>protobuf-lite</string>
    <key>CFBundlePackageType</key>
    <string>FMWK</string>
    <key>CFBundleShortVersionString</key>
    <string>21.7</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>MinimumOSVersion</key>
    <string>12.0</string>
</dict>
</plist>
EOF

# 创建 Modules 目录
mkdir -p "${XCFRAMEWORK_PATH}/ios-arm64_armv7/Modules"
mkdir -p "${XCFRAMEWORK_PATH}/ios-arm64_x86_64-simulator/Modules"
mkdir -p "${XCFRAMEWORK_PATH}/ios-arm64_x86_64-maccatalyst/Modules"

echo ""
echo "=========================================="
echo "Build complete!"
echo "Output: ${OUTPUT_DIR}/protobuflite-ios-static-cpp/protobuf-lite.xcframework"
echo "=========================================="

# 列出输出文件结构
echo ""
echo "XCFramework structure:"
find "${XCFRAMEWORK_PATH}" -type f -o -type d | head -40

echo ""
echo "=========================================="
echo "Zipping and Uploading..."
echo "=========================================="

# 调用 Python 脚本进行压缩和上传
cd "${PROTOBUF_ROOT}"
python3 "${PROTOBUF_ROOT}/protobuf_upload.py" --platform ios

echo ""
echo "=========================================="
echo "All done!"
echo "=========================================="

# 列出输出文件
ls -la "${OUTPUT_DIR}/"
