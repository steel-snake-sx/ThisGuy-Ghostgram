#!/usr/bin/env python3
"""Verify the independent unsigned IPA on the runner or after downloading it."""

import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath
import plistlib
import re
import stat
import struct
import zipfile


EXTENSIONS = {"BroadcastUpload", "NotificationContent", "NotificationService", "Share", "SiriIntents", "Widget"}
EXCLUDED = {"embedded.mobileprovision", "masterSideloadFix.dylib", "GGXrayCore.framework", "GhostgramTelegramAPI.plist"}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def verify_device_executable(archive, name, kind=2, xray_allowed=False):
    entry = archive.getinfo(name)
    require(not stat.S_ISLNK(entry.external_attr >> 16), f"{name}: executable is a symlink")
    with archive.open(entry) as executable:
        header = executable.read(32)
        require(len(header) == 32, f"{name}: missing Mach-O header")
        magic, cpu, _, filetype, count, size, _, _ = struct.unpack("<8I", header)
        require((magic, cpu, filetype) == (0xFEEDFACF, 0x0100000C, kind), f"{name}: wrong Mach-O type or architecture")
        require(size <= min(entry.file_size - 32, 1024 * 1024), f"{name}: invalid load-command region")
        commands = executable.read(size)
    if not xray_allowed:
        require(b"GGXrayCore.framework" not in commands, f"{name}: Xray must be loaded on demand")
    offset = 0
    platforms = []
    for _ in range(count):
        require(offset + 8 <= len(commands), f"{name}: truncated load command")
        command, length = struct.unpack_from("<2I", commands, offset)
        require(8 <= length <= len(commands) - offset and length % 8 == 0, f"{name}: invalid load command")
        if command == 0x32:  # LC_BUILD_VERSION
            require(length >= 24, f"{name}: truncated platform command")
            platforms.append(struct.unpack_from("<I", commands, offset + 8)[0])
        if kind == 2:
            require(command != 0x1D, f"{name}: expected an unsigned executable")
        offset += length
    require(offset == size and platforms == [2], f"{name}: expected iOS device platform")


def verify(path, bundle_id, build, with_bark_and_xray=False, with_vless_ui=False, with_share_store=False):
    with zipfile.ZipFile(path) as archive:
        names = archive.namelist()
        require(len(names) == len(set(names)), "Duplicate ZIP entries")
        excluded = EXCLUDED - {"GGXrayCore.framework"} if with_bark_and_xray else EXCLUDED
        require(not any(excluded.intersection(PurePosixPath(name).parts) for name in names), "Unexpected profile, tweak or API override")
        require(archive.testzip() is None, "ZIP CRC check failed")

        apps = [name for name in names if re.fullmatch(r"Payload/[^/]+\.app/Info\.plist", name)]
        require(len(apps) == 1, "Expected exactly one top-level application")
        app = apps[0].removesuffix("/Info.plist")
        app_info = plistlib.loads(archive.read(apps[0]))
        require(app_info.get("CFBundleIdentifier") == bundle_id, "Wrong application identity")
        require(app_info.get("CFBundleDisplayName") == "Ghostgram", "Wrong display name")
        icon = app_info.get("CFBundleIcons", {}).get("CFBundlePrimaryIcon", {})
        require(icon.get("CFBundleIconName") == "AppIconLLC", "Missing primary app icon")
        require(app + "/Base.lproj/LaunchScreen.nib" in names or any(
            name.startswith(app + "/Base.lproj/LaunchScreen.nib/") for name in names
        ), "Missing compiled launch screen")
        if with_bark_and_xray:
            schemes = {scheme for item in app_info.get("CFBundleURLTypes", []) for scheme in item["CFBundleURLSchemes"]}
            require("thisguy" in schemes and "mytg" not in schemes, "Invalid Bark deep-link scheme registration")
            cores = [name for name in names if name.endswith("/GGXrayCore.framework/GGXrayCore")]
            require(cores == [f"{app}/Frameworks/GGXrayCore.framework/GGXrayCore"], "Missing or duplicate Xray core")
            verify_device_executable(archive, cores[0], kind=6, xray_allowed=True)
        if with_vless_ui or with_share_store:
            ui_executable = f"{app}/Frameworks/TelegramUIFramework.framework/TelegramUIFramework"
            verify_device_executable(archive, ui_executable, kind=6)
            ui = archive.read(ui_executable)
        if with_share_store:
            require(b"menu.shareExtension" in ui, "Share opt-in menu missing")
            if int(build) >= 3772:
                for marker in (b"ThisGuy.private-share.v2:", b".thisguy-pair-v2", b".share-v2-sealed", b".thisguy-share-pin-v1"):
                    require(marker in ui, f"Missing protected Share marker: {marker}")
                if int(build) >= 3775:
                    postbox_executable = f"{app}/Frameworks/PostboxFramework.framework/PostboxFramework"
                    core_executable = f"{app}/Frameworks/TelegramCoreFramework.framework/TelegramCoreFramework"
                    verify_device_executable(archive, postbox_executable, kind=6)
                    verify_device_executable(archive, core_executable, kind=6)
                    postbox_bin = archive.read(postbox_executable)
                    core_bin = archive.read(core_executable)
                    require(b"MediaBoxEncryption: restored plaintext in " in postbox_bin,
                            "Missing MediaBox plaintext restoration in PostboxFramework")
                    require(b"enableShareMediaEncryption" not in ui and b"enableShareMediaEncryption" not in core_bin,
                            "iOS MediaBox encryption helper must not be present")
                    if int(build) >= 3776:
                        for marker in (
                            b".thisguy-bark-config-v1.json",
                            b"security.telegramApi",
                            b"networkSpoof.device",
                            b"networkSpoof.geo",
                            b"more.localPremium",
                            b"messageMenu.selectFromAuthor.v2",
                            b"messageMenu.showJson.v2",
                            b"ghostMode.timedUntil.v2",
                            b"vless.localDnsForProxy",
                        ):
                            require(marker in ui, f"Missing 3776 feature marker in TelegramUIFramework: {marker}")
                        mtproto_bin = archive.read(f"{app}/Frameworks/MtProtoKitFramework.framework/MtProtoKitFramework")
                        for core_marker in (b"withUpdatedSystemVersion:", b"useSystemDnsForProxy"):
                            require(core_marker in core_bin or core_marker in mtproto_bin,
                                    f"Missing 3776 marker in TelegramCoreFramework/MtProtoKitFramework: {core_marker}")
                        require(b"localPremium.transformAccountUser" in core_bin,
                                "Missing 3776 marker in TelegramCoreFramework: b'localPremium.transformAccountUser'")
                        for api_marker in (b".thisguy-telegram-api-v1.json", b".thisguy-api-id-v1.json"):
                            require(api_marker in ui or api_marker in archive.read(f"{app}/{app_info['CFBundleExecutable']}"),
                                    f"Missing runtime API override marker: {api_marker}")
            else:
                require(b"ThisGuy.Share.requestedGroup.v1" in ui,
                    "Share storage or its opt-in menu missing")
            if int(build) == 3771:
                require(b"ThisGuy.Share.probe.v1" in ui and b".thisguy-share-pin-v1" in ui,
                        "Share device check or private pin missing")
        if with_vless_ui:
            for marker in ("vless.proxyBypassOnVpn", "VPN · Ghostgram (VLESS)"):
                require(marker.encode() in ui, f"VLESS menu missing from TelegramUIFramework: {marker}")

        targets = {apps[0]: app_info}
        extension_ids = []
        for name in names:
            if re.fullmatch(re.escape(app) + r"/PlugIns/[^/]+\.appex/Info\.plist", name):
                info = plistlib.loads(archive.read(name))
                if with_share_store and info.get("CFBundleIdentifier") == bundle_id + ".Share":
                    share = info["NSExtension"]
                    require(share["NSExtensionPointIdentifier"] == "com.apple.share-services"
                            and share["NSExtensionPrincipalClass"] == "ShareRootController"
                            and share["NSExtensionAttributes"].get("NSExtensionActivationRule"),
                            "Wrong Share extension configuration")
                    binary = archive.read(name.removesuffix("/Info.plist") + "/" + info["CFBundleExecutable"])
                    require(b"ThisGuyShareStore" in binary, "Share controller does not use the shared store")
                    if int(build) >= 3772:
                        require(b"ThisGuyShareVault" in binary, "Share controller does not use the vault")
                targets[name] = info
                extension_ids.append(info.get("CFBundleIdentifier"))
        require(
            len(extension_ids) == len(EXTENSIONS) and set(extension_ids) == {f"{bundle_id}.{suffix}" for suffix in EXTENSIONS},
            "Wrong extension identities",
        )

        for name, info in targets.items():
            require(info.get("CFBundleVersion") == build, f"{name}: wrong build number")
            executable = info.get("CFBundleExecutable", "")
            require(executable and PurePosixPath(executable).name == executable, f"{name}: invalid executable name")
            verify_device_executable(archive, name.removesuffix("/Info.plist") + "/" + executable)

    with path.open("rb") as ipa:
        digest = hashlib.file_digest(ipa, "sha256").hexdigest()
    return {"bundle_id": bundle_id, "build": build, "targets": len(targets), "sha256": digest}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("ipa", type=Path)
    parser.add_argument("--bundle-id", default="io.github.thisguyinc.ghostgram")
    parser.add_argument("--build", default="3762")
    parser.add_argument("--with-bark-and-xray", action="store_true")
    parser.add_argument("--with-vless-ui", action="store_true")
    parser.add_argument("--with-share-store", action="store_true")
    parser.add_argument("--sha256-file", type=Path, help="Compare against the downloaded CI checksum")
    args = parser.parse_args()
    try:
        result = verify(args.ipa, args.bundle_id, args.build, args.with_bark_and_xray, args.with_vless_ui, args.with_share_store)
        if args.sha256_file is not None:
            fields = args.sha256_file.read_text(encoding="ascii").strip().split(maxsplit=1)
            require(fields == [result["sha256"], args.ipa.name], "IPA does not match the CI checksum")
        print(json.dumps(result, indent=2))
    except (ValueError, KeyError, OSError, zipfile.BadZipFile) as error:
        parser.exit(1, f"IPA verification failed: {error}\n")


if __name__ == "__main__":
    main()
