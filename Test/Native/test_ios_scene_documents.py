"""Run Dora's iOS URL handlers against simulated scene callbacks on macOS.

The test uses real Foundation file copies. UIKit, SDL's callbacks and the file
provider are stand-ins. This does not attest on-device file-provider permissions.
"""
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import zipfile


def main():
    if sys.platform != "darwin":
        print("SKIP iOS document host test requires macOS Foundation")
        return
    root = Path(os.environ.get("DORA_ENGINE_ROOT", ".")).resolve()
    source = (root / "Source/Basic/Application.mm").read_text()
    start = source.index("@interface DoraGameDocumentPicker")
    end = source.index("static DoraGameDocumentPicker* gameDocumentPicker;", start)
    with tempfile.TemporaryDirectory(prefix="ios-scene-docs-") as tmp:
        folder = Path(tmp)
        (folder / "DoraDocumentHandlers.inc").write_text(source[start:end])
        with zipfile.ZipFile(folder / "中文游戏.zip", "w") as archive:
            archive.writestr("init.lua", "return {}")
        binary = folder / "test"
        subprocess.run([
            "xcrun", "--sdk", "macosx", "clang++", "-std=c++20", "-fobjc-arc",
            "-framework", "Foundation", "-I", tmp,
            str(Path(__file__).with_name("IOSSceneDocuments.mm")), "-o", str(binary),
        ], check=True)
        subprocess.run([binary], cwd=tmp, env={**os.environ, "TMPDIR": tmp}, check=True, timeout=30)


if __name__ == "__main__":
    main()
