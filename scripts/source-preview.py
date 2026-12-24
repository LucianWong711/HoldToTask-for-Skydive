#!/usr/bin/env python3
"""Make a local, deterministic, source-only review archive. No Git or network."""
from pathlib import Path
from hashlib import sha256
import re
from zipfile import ZipFile, ZipInfo, ZIP_DEFLATED

root = Path(__file__).resolve().parents[1]
# Additions require explicit review. Do not include local/, settings or logs.
paths = [Path(x) for x in (
    ".gitignore",
    "CONTRIBUTING.md",
    "DESIGN.zh-CN.md",
    "FIELD-TEST.zh-CN.md",
    "Installer/AudioSetup.swift",
    "Installer/BridgeSetup.swift",
    "Installer/Dependencies.swift",
    "Installer/Install.swift",
    "Installer/Session.swift",
    "Installer/Setup.swift",
    "Installer/Start Here.html",
    "LICENSE",
    "Package.swift",
    "README.md",
    "README.en.md",
    "README.zh-CN.md",
    "Resources/Info.plist",
    "SECURITY.md",
    "Sources/HoldToTask/Menu.swift",
    "Sources/HoldToTask/OverlayReader.swift",
    "Sources/HoldToTask/Sidebar.swift",
    "Sources/HoldToTask/Speaker.swift",
    "Sources/HoldToTask/Target.swift",
    "Sources/HoldToTask/main.swift",
    "Sources/RemoteCore/AudioCheck.swift",
    "Sources/RemoteCore/AudioRelay.swift",
    "Sources/RemoteCore/BridgeKeys.swift",
    "Sources/RemoteCore/CaptionProbe.swift",
    "Sources/RemoteCore/Control.swift",
    "Sources/RemoteCore/DormantProbe.swift",
    "Sources/RemoteCore/InputRecovery.swift",
    "Sources/RemoteCore/LauncherSurfaces.swift",
    "Sources/RemoteCore/OverlayChoice.swift",
    "Sources/RemoteCore/ReplyQueue.swift",
    "Sources/RemoteCore/SidebarPolicy.swift",
    "Sources/RemoteCore/SidebarRetry.swift",
    "Sources/RemoteCore/SpokenQuestion.swift",
    "Sources/RemoteCore/SpokenReply.swift",
    "Sources/RemoteCore/Startup.swift",
    "Sources/RemoteCore/TaskFeedback.swift",
    "Sources/RemoteCore/StreamWitness.swift",
    "Sources/RemoteCore/VoiceWake.swift",
    "Sources/RemoteCore/WakePause.swift",
    "Sources/RemoteCore/WakeRoute.swift",
    "THIRD_PARTY_NOTICES.md",
    "Tests/RemoteCoreTests/AudioCheckTests.swift",
    "Tests/RemoteCoreTests/AudioRelayTests.swift",
    "Tests/RemoteCoreTests/BridgeKeysTests.swift",
    "Tests/RemoteCoreTests/CaptionProbeTests.swift",
    "Tests/RemoteCoreTests/ControlTests.swift",
    "Tests/RemoteCoreTests/DormantProbeTests.swift",
    "Tests/RemoteCoreTests/InputRecoveryTests.swift",
    "Tests/RemoteCoreTests/LauncherSurfaceTests.swift",
    "Tests/RemoteCoreTests/OverlayChoiceTests.swift",
    "Tests/RemoteCoreTests/ReplyQueueTests.swift",
    "Tests/RemoteCoreTests/SidebarPolicyTests.swift",
    "Tests/RemoteCoreTests/SidebarRetryTests.swift",
    "Tests/RemoteCoreTests/SpokenQuestionTests.swift",
    "Tests/RemoteCoreTests/SpokenReplyTests.swift",
    "Tests/RemoteCoreTests/StartupTests.swift",
    "Tests/RemoteCoreTests/TaskFeedbackTests.swift",
    "Tests/RemoteCoreTests/StreamTests.swift",
    "Tests/RemoteCoreTests/VoiceWakeTests.swift",
    "Tests/RemoteCoreTests/WakePauseTests.swift",
    "Tests/RemoteCoreTests/WakeRouteTests.swift",
    "Tests/RemoteCoreTests/WorkspaceTests.swift",
    "VERIFICATION.zh-CN.md",
    "assets/complete.wav",
    "assets/exit.wav",
    "docs/INSTALL.en.md",
    "docs/INSTALL.zh-CN.md",
    "docs/USAGE.en.md",
    "docs/USAGE.zh-CN.md",
    "scripts/bridge-map.swift",
    "scripts/build-app.sh",
    "scripts/build-installer.sh",
    "scripts/check-installer.sh",
    "scripts/configure-bridge.swift",
    "scripts/login-standby.sh",
    "scripts/make-complete.py",
    "scripts/make-exit.py",
    "scripts/source-preview.py",
    "scripts/start.command",
)]
exit_sha256 = "63c2514a90ac5a6ccf495ba2f630ae869009358ce8ca15f524f34240340adb4b"

sensitive = re.compile(rb"[/]Users/[^/\s]+/|/var/folders/[a-z0-9]{2}/|-----BEGIN [A-Z ]*PRIVATE KEY|(?:[a-fA-F0-9]{2}:){5}[a-fA-F0-9]{2}|gh[pousr]_[a-zA-Z0-9]{25,}")
chimes = {Path("assets/exit.wav"): exit_sha256,
          Path("assets/complete.wav"): "5a4d2a6dba0d3462c4f7b8c2493f6e499bdb8aa7ad0f013286be6fc76fe9c1a9"}

def checked(path):
    file = root / path
    if file.resolve() != file or not file.is_file() or file.stat().st_size > 500000:
        raise ValueError(f"Unexpected source path: {path}")
    data = file.read_bytes()
    if path in chimes:
        if sha256(data).hexdigest() != chimes[path]:
            raise ValueError(f"Review the cue before packaging: {path}")
    else:
        data.decode("utf-8")
        if sensitive.search(data):
            raise ValueError(f"Review file before packaging: {path}")
    return data

contents = [(rel, checked(rel)) for rel in paths]
dest = root / "dist" / "HoldToTask-source-preview.zip"
if dest.resolve() != dest:
    raise ValueError("Refusing to write through a symlink")
dest.parent.mkdir(exist_ok=True)
with ZipFile(dest, "w") as archive:
    for rel, data in sorted(contents):
        info = ZipInfo("HoldToTask/" + rel.as_posix())
        info.external_attr = (0o100755 if rel.suffix in (".sh", ".command") else 0o100644) << 16
        archive.writestr(info, data, compress_type=ZIP_DEFLATED)
with ZipFile(dest) as archive:
    assert archive.testzip() is None
    assert len(archive.namelist()) == len(paths)
print(f"{len(paths)} reviewed paths → {dest.name}")
