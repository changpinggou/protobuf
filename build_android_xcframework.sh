#!/bin/bash

# 设置工作目录
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROTOBUF_ROOT="${SCRIPT_DIR}"
BUILD_DIR="${PROTOBUF_ROOT}/build-android"
OUTPUT_DIR="${PROTOBUF_ROOT}/protobuflite-android-static-cpp"
INSTALL_DIR="${PROTOBUF_ROOT}/install-android"

# Android 部署目标
ANDROID_MIN_SDK=21

# 清理旧构建
rm -rf "${BUILD_DIR}"
rm -rf "${OUTPUT_DIR}"
rm -rf "${INSTALL_DIR}"

# 创建输出目录
mkdir -p "${OUTPUT_DIR}/libs"

# Android 架构列表
ARCHS=("arm64-v8a" "armeabi-v7a" "x86" "x86_64")

# Android NDK 路径（需要设置 ANDROID_NDK_HOME 环境变量）
if [ -z "$ANDROID_NDK_HOME" ]; then
    # 尝试自动查找 NDK
    if [ -d "/opt/android-ndk" ]; then
        ANDROID_NDK_HOME="/opt/android-ndk"
    elif [ -d "$HOME/Android/Sdk/ndk" ]; then
        ANDROID_NDK_HOME="$HOME/Android/Sdk/ndk"
    elif [ -d "/usr/local/android-ndk" ]; then
        ANDROID_NDK_HOME="/usr/local/android-ndk"
    else
        echo "Error: ANDROID_NDK_HOME not set and no NDK found in default locations"
        echo "Please set ANDROID_NDK_HOME to your Android NDK path"
        exit 1
    fi
fi

# 查找最新的 NDK 版本
NDK_VERSION=$(ls -d ${ANDROID_NDK_HOME}/21.* 2>/dev/null | sort -V | tail -1)
if [ -z "$NDK_VERSION" ]; then
    NDK_VERSION=$(ls -d ${ANDROID_NDK_HOME}/22.* 2>/dev/null | sort -V | tail -1)
fi
if [ -z "$NDK_VERSION" ]; then
    NDK_VERSION=$(ls -d ${ANDROID_NDK_HOME}/23.* 2>/dev/null | sort -V | tail -1)
fi
if [ -z "$NDK_VERSION" ]; then
    NDK_VERSION="${ANDROID_NDK_HOME}"
fi

echo "Using Android NDK: ${NDK_VERSION}"
echo "Using Android NDK Home: ${ANDROID_NDK_HOME}"

# 获取 Toolchain 路径
TOOLCHAIN="${NDK_VERSION}/toolchains/llvm/prebuilt/darwin-x86_64"
if [ ! -d "$TOOLCHAIN" ]; then
    TOOLCHAIN="${ANDROID_NDK_HOME}/toolchains/llvm/prebuilt/darwin-x86_64"
fi
if [ ! -d "$TOOLCHAIN" ]; then
    TOOLCHAIN="${ANDROID_NDK_HOME}/toolchains/llvm/prebuilt/linux-x86_64"
fi

if [ ! -d "$TOOLCHAIN" ]; then
    echo "Error: Could not find toolchain"
    exit 1
fi

echo "Using Toolchain: ${TOOLCHAIN}"

# 编译每个架构
for ARCH in "${ARCHS[@]}"; do
    echo "=========================================="
    echo "Building for Android ${ARCH}..."
    echo "=========================================="

    ARCH_BUILD_DIR="${BUILD_DIR}/${ARCH}"
    mkdir -p "${ARCH_BUILD_DIR}"

    # 根据架构设置 CMake 参数
    case "${ARCH}" in
        arm64-v8a)
            ANDROID_ABI="arm64-v8a"
            CMAKE_TARGET="aarch64-linux-android"
            ;;
        armeabi-v7a)
            ANDROID_ABI="armeabi-v7a"
            CMAKE_TARGET="arm-linux-androideabi"
            ;;
        x86)
            ANDROID_ABI="x86"
            CMAKE_TARGET="i686-linux-android"
            ;;
        x86_64)
            ANDROID_ABI="x86_64"
            CMAKE_TARGET="x86_64-linux-android"
            ;;
    esac

    # 配置 CMake
    cmake -S "${PROTOBUF_ROOT}" -B "${ARCH_BUILD_DIR}" \
        -G "Unix Makefiles" \
        -DCMAKE_TOOLCHAIN_FILE="${NDK_VERSION}/build/cmake/android.toolchain.cmake" \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX="${INSTALL_DIR}" \
        -DANDROID_ABI="${ANDROID_ABI}" \
        -DANDROID_NDK="${NDK_VERSION}" \
        -DANDROID_NATIVE_API_LEVEL="${ANDROID_MIN_SDK}" \
        -DANDROID_STL=c++_shared \
        -Dprotobuf_BUILD_SHARED_LIBS=OFF \
        -Dprotobuf_BUILD_TESTS=OFF \
        -Dprotobuf_BUILD_CONFORMANCE=OFF \
        -Dprotobuf_BUILD_EXAMPLES=OFF \
        -Dprotobuf_BUILD_LIBPROTOC=OFF \
        -Dprotobuf_DISABLE_RTTI=OFF

    # 编译
    cmake --build "${ARCH_BUILD_DIR}" --config Release -j$(sysctl -n hw.ncpu)

    # 安装
    cmake --install "${ARCH_BUILD_DIR}" --config Release

    # 复制库文件到输出目录
    mkdir -p "${OUTPUT_DIR}/libs/${ARCH}"
    cp "${ARCH_BUILD_DIR}/libprotobuf-lite.a" "${OUTPUT_DIR}/libs/${ARCH}/"
done

echo ""
echo "=========================================="
echo "Copying headers..."
echo "=========================================="

# 复制头文件
mkdir -p "${OUTPUT_DIR}/include"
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
python3 "${PROTOBUF_ROOT}/protobuf_upload.py" --platform android

echo ""
echo "=========================================="
echo "All done!"
echo "=========================================="
