#!/bin/bash

# 设置工作目录
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROTOBUF_ROOT="${SCRIPT_DIR}"
BUILD_DIR="${PROTOBUF_ROOT}/build-macos"
OUTPUT_DIR="${PROTOBUF_ROOT}/protobuflite-mac-static-cpp"
INSTALL_DIR="${PROTOBUF_ROOT}/install-macos"

# macOS 部署目标
MACOS_MIN_VERSION="10.15"

# 清理旧构建
rm -rf "${BUILD_DIR}"
rm -rf "${OUTPUT_DIR}"
rm -rf "${INSTALL_DIR}"

# 创建输出目录
mkdir -p "${OUTPUT_DIR}/include"
mkdir -p "${OUTPUT_DIR}/libs"

# macOS 架构列表
ARCHS=("arm64" "x86_64")

# 检查 Xcode 是否安装
if ! command -v xcodebuild &> /dev/null; then
    echo "Error: Xcode not found. Please install Xcode."
    exit 1
fi

# 获取 Xcode SDK 路径
XCODE_SDK=$(xcrun --sdk macosx --show-sdk-path)

if [ -z "$XCODE_SDK" ]; then
    echo "Error: Could not find macOS SDK"
    exit 1
fi

echo "Using macOS SDK: $XCODE_SDK"

# 编译 macOS 架构
for ARCH in "${ARCHS[@]}"; do
    echo "=========================================="
    echo "Building macOS ${ARCH}..."
    echo "=========================================="

    ARCH_BUILD_DIR="${BUILD_DIR}/${ARCH}"
    mkdir -p "${ARCH_BUILD_DIR}"

    # 配置 CMake
    cmake -S "${PROTOBUF_ROOT}" -B "${ARCH_BUILD_DIR}" \
        -G "Unix Makefiles" \
        -DCMAKE_SYSTEM_NAME=Darwin \
        -DCMAKE_SYSTEM_VERSION="${MACOS_MIN_VERSION}" \
        -DCMAKE_OSX_ARCHITECTURES="${ARCH}" \
        -DCMAKE_OSX_SYSROOT="${XCODE_SDK}" \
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

echo ""
echo "=========================================="
echo "Creating Universal Library..."
echo "=========================================="

# 收集每个架构的库文件路径
ARM64_LIB=""
X86_64_LIB=""

ARM64_LIB=$(find "${BUILD_DIR}/arm64" -name "libprotobuf-lite.a" -type f 2>/dev/null | head -1)
X86_64_LIB=$(find "${BUILD_DIR}/x86_64" -name "libprotobuf-lite.a" -type f 2>/dev/null | head -1)

echo "macOS ARM64 lib: ${ARM64_LIB}"
echo "macOS x86_64 lib: ${X86_64_LIB}"

# 合并两个架构的库
if [ -n "${ARM64_LIB}" ] && [ -n "${X86_64_LIB}" ] && [ -f "${ARM64_LIB}" ] && [ -f "${X86_64_LIB}" ]; then
    UNIVERSAL_LIB="${OUTPUT_DIR}/libs/libprotobuf-lite.a"
    lipo -create "${ARM64_LIB}" "${X86_64_LIB}" -output "${UNIVERSAL_LIB}"
    echo "Created universal library: ${UNIVERSAL_LIB}"
    lipo -info "${UNIVERSAL_LIB}"
else
    echo "ERROR: One or more libraries not found!"
    exit 1
fi

# 复制头文件
if [ -d "${INSTALL_DIR}/include" ]; then
    cp -r "${INSTALL_DIR}/include/"* "${OUTPUT_DIR}/include/"
    echo "Copied headers to ${OUTPUT_DIR}/include"
fi

echo ""
echo "=========================================="
echo "Build complete!"
echo "Output: ${OUTPUT_DIR}"
echo "=========================================="

# 列出输出文件结构
echo ""
echo "Output structure:"
find "${OUTPUT_DIR}" -type f -o -type d

echo ""
echo "=========================================="
echo "Zipping and Uploading..."
echo "=========================================="

# 调用 Python 脚本进行压缩和上传
cd "${PROTOBUF_ROOT}"
python3 "${PROTOBUF_ROOT}/protobuf_upload.py" --platform macos

echo ""
echo "=========================================="
echo "All done!"
echo "=========================================="

# 列出输出文件
ls -la "${OUTPUT_DIR}/"
ls -la "${OUTPUT_DIR}/include/" | head -10
ls -la "${OUTPUT_DIR}/libs/"
