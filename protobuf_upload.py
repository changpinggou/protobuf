#!/usr/bin/env python3
# coding: utf-8
# Copyright 2021 ZEGO. All rights reserved.

import os
import sys
import zipfile
from typing import List
from zegopy.builder.zego_artifactory import ZegoArtifactory
import json
import time
import argparse

script_path = os.path.dirname(os.path.realpath(__file__))

class Artifactory:
    def __init__(self, target_os: str) -> None:
        self.oss_project_name = "rtc_private" #chat_engine 指定目录
        self.oss_group_name = "public" #chat_engine 指定目录
        self.proj_name = "zegoqueue" #zegoliveroom
        self.target_os = target_os #ios

    def set_version(self, version: str):
         self.sem_ver = version

    def set_token(self, userName:str, passWord:str):
        self.user_name = userName
        self.pass_word = passWord

    def upload(self, artifact: str) -> str:
        #artifact 上传的压缩文件, 要求上传前,把需要的文件压缩成一个压缩包
        """Upload artifact to artifactory.

        Args:
            artifact (str): Full local path of the artifact to be upload

        Returns:
            str: Artifactory destination URL
        """

        print('\n[*] Start uploading "{0}"'.format(artifact))
        # e.g. 'migu/ios/3.8.8/FILE_NAME'
        artifact_name = 'native/{proj}/{target_os}/{name}'.format(
            proj=self.proj_name,
            target_os=self.target_os,
            name=artifact.split(os.sep)[-1],
        )

        print('\n[*] upload artifact_name "{0}"'.format(artifact_name))
        artifactory = ZegoArtifactory()
        artifactory.set_raise_exception(True)
        artifactory.set_auth(username="", password="")

        artifactory.set_version(self.sem_ver)

        url = artifactory.upload(self.oss_project_name, self.oss_group_name, artifact_name, artifact)
        print('\n[*] download url "{0}"'.format(url))
        return url

def _write_zip_content(src_file, zip_fh, name_in_zip, verbose=True):
    if os.path.islink(src_file):
        if verbose:
            print('>> zip link "{}"'.format(name_in_zip))
        _zipLink = zipfile.ZipInfo(name_in_zip)
        _zipLink.create_system = 3
        # long type of hex val of '0xA1ED0000L',
        # say, symlink attr magic...
        _zipLink.external_attr = 2716663808
        zip_fh.writestr(_zipLink, os.readlink(src_file))
    else:
        if verbose:
            print('>> zip file "{}"'.format(name_in_zip))
        zip_fh.write(src_file, name_in_zip)

def zip_folder(source_folder, dest_folder, zip_name,
    exclude_file_names: List[str]=['.DS_Store'], append_dir_link: bool=True, verbose=True):
    def _is_exclude_file(fname):
        if exclude_file_names is None or len(exclude_file_names) == 0:
            return False

        for exclude_name in exclude_file_names:
            if fname.endswith(exclude_name):
                return True
        return False

    if not os.path.exists(source_folder):
        print('[*] [ZipUtil] SRC Folder: "{}" does not exist!'.format(source_folder))
        return False

    if not os.path.exists(dest_folder):
        os.makedirs(dest_folder)

    filelist = []
    if os.path.isfile(source_folder) or os.path.islink(source_folder):
        filelist.append(source_folder)
    else:
        for root, dirs, files in os.walk(source_folder):
            for name in files:
                if _is_exclude_file(name):
                    continue
                filelist.append(os.path.join(root, name))
            if append_dir_link:
                # Folder soft links are also added to the package list (compatible with macOS framework)
                for name in dirs:
                    if os.path.islink(os.path.join(root, name)):
                        filelist.append(os.path.join(root, name))
            if len(files) == 0:
                filelist.append(root)

    zip_file = os.path.realpath(os.path.join(dest_folder, zip_name))
    f = zipfile.ZipFile(zip_file, 'w', zipfile.ZIP_DEFLATED)
    for tar in filelist:
        basename = os.path.split(source_folder)[-1]
        arcname = tar[len(source_folder):]
        filename = basename + arcname
        _write_zip_content(tar, f, filename, verbose=verbose)

    f.close()

    return True


def save_url_to_json(url: str, platform: str):
    """保存 URL 和 artifact 路径到 JSON 文件（同key覆盖，不同key追加）"""
    json_file_path = os.path.join(script_path, "zego_artifactory_record.json")

    # 读取现有数据（如有则追加）
    data = {}
    if os.path.exists(json_file_path):
        try:
            with open(json_file_path, 'r', encoding='utf-8') as f:
                data = json.load(f)
        except (json.JSONDecodeError, FileNotFoundError):
            data = {}

    # 覆盖或新增该 platform 的 URL
    data[platform] = url

    # 写入 JSON 文件
    with open(json_file_path, 'w', encoding='utf-8') as f:
        json.dump(data, f, indent=4, ensure_ascii=False)

    print(f'\n[*] 已保存 URL 到: {json_file_path}')
    print(f'[*] 当前记录: {platform} -> {url}')

if __name__ == '__main__':
    parser = argparse.ArgumentParser(description='Upload protobuf to artifactory')
    parser.add_argument('--platform', type=str, default='ios', choices=['ios', 'android', 'windows', 'macos'],
                        help='Target platform (ios, android, macos or windows)')
    args = parser.parse_args()

    version = time.strftime('%y%m%d%H%M%S')
    # version = "2.12.0"
    # New an instance
    artifactory = Artifactory(args.platform)
    artifactory.set_version(version)

    # 根据平台设置压缩包名称和路径
    if args.platform == 'ios':
        zip_file = "protobuflite-ios-static-cpp.zip"
        zipSrcPath = os.path.join(script_path, "ios-xcframework", "protobuflite-ios-static-cpp")
    elif args.platform == 'android':
        zip_file = "protobuflite-android-static-cpp.zip"
        zipSrcPath = os.path.join(script_path, "protobuflite-android-static-cpp")
    elif args.platform == 'windows':
        zip_file = "protobuflite-windows-static-cpp.zip"
        zipSrcPath = os.path.join(script_path, "protobuflite-windows-static-cpp")
    elif args.platform == 'macos': # macos
        zip_file = "protobuflite-mac-static-cpp.zip"
        zipSrcPath = os.path.join(script_path, "protobuflite-mac-static-cpp")

    zipDstPath = os.path.join(script_path)

    zipFinalPath = os.path.join(zipDstPath, zip_file)
    result = zip_folder(zipSrcPath, zipDstPath, zip_file)

    print('[*] [ZipUtil] zip_folder SRC Folder: "{}"  DST Folder: "{}", result:"{}"'.format(zipSrcPath, zipDstPath, result))

    if not result:
        sys.exit(1)

    url = artifactory.upload(zipFinalPath)

    # 保存 URL 到 JSON 文件
    save_url_to_json(url, args.platform)
