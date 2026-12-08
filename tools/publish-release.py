"""Run in GitHub Actions using its short-lived, repository-scoped token.

Download the already-verified official-site assets, verify SHA256, upload to a
draft, download-check its assets, then publish. Never replace a published build.
"""
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
import urllib.parse
import urllib.request

ROOT = Path(__file__).resolve().parents[1]


def gh(*args, json_output=False, check=True):
    result = subprocess.run(["gh", *args], check=check, text=True, capture_output=True)
    if json_output:
        return json.loads(result.stdout) if result.returncode == 0 else None
    if result.returncode != 0 and check:
        raise RuntimeError("GitHub release operation failed")
    return result


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def main():
    manifest = json.loads((ROOT / "release/manifest.json").read_text(encoding="utf-8"))
    version = manifest["version"]
    tag = "v" + version
    if not re.fullmatch(r"\d+\.\d+\.\d+", version) or os.environ.get("GITHUB_REF_NAME") != tag:
        raise RuntimeError("Tag and release manifest version must match")
    if os.environ.get("GH_REPO") != "ohnobug/youtmd_tool":
        raise RuntimeError("Unexpected release repository")
    existing = gh("release", "view", tag, "--json", "isDraft,url", json_output=True, check=False)
    if existing and not existing["isDraft"]:
        raise RuntimeError("Release already published; refusing to replace immutable assets")
    with tempfile.TemporaryDirectory(prefix="verified-release-") as directory:
        work = Path(directory)
        assets = []
        expected = {}
        for row in manifest["assets"]:
            name, sha = row["name"], row["sha256"]
            url = urllib.parse.urlsplit(row["url"])
            if not re.fullmatch(r"[A-Za-z0-9_.-]+\.zip", name) or not re.fullmatch(r"[0-9a-f]{64}", sha):
                raise RuntimeError("Invalid release asset record")
            if url.scheme != "https" or url.netloc != "youtmd.com" or not url.path.startswith("/downloads/"):
                raise RuntimeError("Release assets must come from the official HTTPS download directory")
            target = work / name
            with urllib.request.urlopen(row["url"], timeout=120) as response, target.open("wb") as output:
                while block := response.read(1024 * 1024):
                    output.write(block)
            if target.stat().st_size != row["bytes"] or digest(target) != sha:
                raise RuntimeError("Official asset checksum mismatch: " + name)
            assets.append(target)
            expected[name] = sha
            print("Verified", name, row["bytes"], sha, flush=True)
        checksum = work / "SHA256SUMS.txt"
        checksum.write_text("".join(f"{sha}  {name}\n" for name, sha in expected.items()), encoding="utf-8")
        assets.append(checksum)
        expected[checksum.name] = digest(checksum)
        if not existing:
            gh("release", "create", tag, "--verify-tag", "--draft", "--title", "妮挺萌哒 / YOUTMD " + version,
               "--notes-file", str(ROOT / "release/NOTES.md"))
        gh("release", "upload", tag, *map(str, assets), "--clobber")
        verify = work / "verify"
        verify.mkdir()
        gh("release", "download", tag, "--dir", str(verify))
        for name, sha in expected.items():
            if not (verify / name).is_file() or digest(verify / name) != sha:
                raise RuntimeError("Uploaded release asset mismatch: " + name)
        gh("release", "edit", tag, "--draft=false", "--latest")
        result = gh("release", "view", tag, "--json", "url", json_output=True)
        print("Published", result["url"], flush=True)


if __name__ == "__main__":
    main()
