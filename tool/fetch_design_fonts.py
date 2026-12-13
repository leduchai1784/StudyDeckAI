"""Fetch unmodified, OFL-licensed design fonts; never fetch learning content."""
from pathlib import Path
from urllib.request import urlopen
import hashlib
import json

ROOT = Path(__file__).resolve().parents[1]
BASE = "https://raw.githubusercontent.com/google/fonts/main/ofl/bevietnampro/"
TARGET = ROOT / "assets" / "fonts" / "be_vietnam_pro"


def main():
    TARGET.mkdir(parents=True, exist_ok=True)
    names = [f"BeVietnamPro-{weight}.ttf" for weight in
             ("Regular", "Medium", "SemiBold", "Bold")] + ["OFL.txt"]
    manifest = {}
    for name in names:
        with urlopen(BASE + name, timeout=20) as response:
            data = response.read(2 * 1024 * 1024)
        if name.endswith(".ttf") and data[:4] != b"\x00\x01\x00\x00":
            raise ValueError("Unexpected font format")
        if name == "OFL.txt" and b"SIL OPEN FONT LICENSE" not in data:
            raise ValueError("Missing font license")
        (TARGET / name).write_bytes(data)
        manifest[name] = {"source": BASE + name,
                          "sha256": hashlib.sha256(data).hexdigest(),
                          "bytes": len(data)}
    (TARGET / "sources.json").write_text(json.dumps(manifest, indent=2) + "\n",
                                        encoding="utf-8")
    print(f"Verified {len(names)} font/license files; no learning content fetched.")


if __name__ == "__main__":
    main()
