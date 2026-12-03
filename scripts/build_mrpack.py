"""Build the friend .mrpack from this repo.

Mods and resource packs from Modrinth are download links. Jars and zips
that aren't on Modrinth are linked to raw.githubusercontent.com at a
fixed commit (allowed by the .mrpack format), so the file stays small
enough to share on Discord. Configs and the launch scripts go in
overrides/.

Usage: python3 scripts/build_mrpack.py <commit-sha> <output.mrpack> [version]
"""
import hashlib
import json
import sys
import tomllib
import zipfile
from pathlib import Path
from urllib.parse import quote

repo = Path(__file__).resolve().parent.parent
sha, out = sys.argv[1], Path(sys.argv[2])
version = sys.argv[3] if len(sys.argv) > 3 else "1.0.0"
raw = f"https://raw.githubusercontent.com/Ronisens/micro-modpack/{sha}/"

pack = tomllib.loads((repo / "pack.toml").read_text())
index = tomllib.loads((repo / "index.toml").read_text())

ENV = {
    "client": {"client": "required", "server": "unsupported"},
    "both": {"client": "required", "server": "required"},
    "server": {"client": "unsupported", "server": "required"},
}


def hashes(data: bytes) -> dict:
    return {"sha1": hashlib.sha1(data).hexdigest(),
            "sha512": hashlib.sha512(data).hexdigest()}


files, overrides = [], []
for entry in index["files"]:
    rel = entry["file"]
    path = repo / rel
    if entry.get("metafile"):
        meta = tomllib.loads(path.read_text())
        folder = rel.rsplit("/", 1)[0]
        url = meta["download"]["url"]
        if url.startswith("https://cdn.modrinth.com/"):
            # Need sha1 + size too, which .pw.toml doesn't keep: read the
            # original export's index for those.
            files.append(("modrinth", folder, meta, url))
        else:
            # Raw file in the repo (e.g. client-only WI-Zoom)
            local = repo / url.split("/main/", 1)[1].replace("%20", " ")
            data = local.read_bytes()
            files.append(("raw", folder, meta, local))
    elif rel.startswith(("mods/", "resourcepacks/")):
        files.append(("raw", rel.rsplit("/", 1)[0], {"filename": rel.rsplit("/", 1)[1], "side": "both"}, path))
    else:
        overrides.append(rel)

orig = {f["downloads"][0]: f for f in json.loads(Path(sys.argv[4] if len(sys.argv) > 4 else
        "/home/claude/mrpack/modrinth.index.json").read_text())["files"]}

out_files = []
for kind, folder, meta, src in files:
    side = meta.get("side", "both")
    if kind == "modrinth":
        o = orig[src]
        out_files.append({"path": f"{folder}/{meta['filename']}", "hashes": o["hashes"],
                          "env": ENV[side], "downloads": [src], "fileSize": o["fileSize"]})
    else:
        data = Path(src).read_bytes()
        rel = Path(src).relative_to(repo).as_posix()
        out_files.append({"path": f"{folder}/{meta['filename']}", "hashes": hashes(data),
                          "env": ENV[side], "downloads": [raw + quote(rel)], "fileSize": len(data)})

mrindex = {
    "formatVersion": 1,
    "game": "minecraft",
    "versionId": version,
    "name": pack["name"],
    "summary": "Syncs itself from GitHub before every launch. Add the pre-launch hook: wscript //nologo sync.js",
    "files": sorted(out_files, key=lambda f: f["path"]),
    "dependencies": {"minecraft": pack["versions"]["minecraft"],
                     "neoforge": pack["versions"]["neoforge"]},
}

# Tripwire: a code-free mod NeoForge refuses to load, with a message that
# says the hook is missing. sync.bat deletes it on every run, so it only
# trips when the pre-launch hook never ran. It's only in the .mrpack,
# never in the packwiz index (or packwiz would put it back).
HOOK_CHECK = "mods/micro-modpack-hook-check.jar"
# No apostrophes: NeoForge formats this with MessageFormat, which eats them.
# \u00a7 codes are Minecraft colors: c = red, l = bold, r = reset.
HOOK_MSG = ("\u00a7c\u00a7lThe pre-launch hook is not set up.\u00a7r In the Modrinth App, open this "
            "instance: Settings > Launch hooks > Pre-launch, and enter:  wscript //nologo sync.js")
HOOK_MSG_PLAIN = HOOK_MSG.replace("\u00a7c", "").replace("\u00a7l", "").replace("\u00a7r", "")
MODS_TOML = "\n".join([
    'modLoader = "lowcodefml"',
    'loaderVersion = "[1,)"',
    'license = "MIT"',
    '',
    '[[mods]]',
    'modId = "pre_launch_hook_missing"',
    'version = "1.0.0"',
    'displayName = "MICRO MODPACK: PRE-LAUNCH HOOK MISSING"',
    f'description = "{HOOK_MSG_PLAIN}"',
    '',
    '[[dependencies.pre_launch_hook_missing]]',
    'modId = "minecraft"',
    'type = "incompatible"',
    'versionRange = "[0,)"',
    f'reason = "{HOOK_MSG}"',
    'ordering = "NONE"',
    'side = "BOTH"',
    '',
])


def hook_check_jar() -> bytes:
    import io
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w", zipfile.ZIP_DEFLATED) as j:
        j.writestr("META-INF/MANIFEST.MF", "Manifest-Version: 1.0\r\n\r\n")
        j.writestr("META-INF/neoforge.mods.toml", MODS_TOML.encode("utf-8"))
        j.writestr("README.txt", HOOK_MSG_PLAIN + "\n")
    return buf.getvalue()


with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    z.writestr("overrides/" + HOOK_CHECK, hook_check_jar())
    z.writestr("modrinth.index.json", json.dumps(mrindex, indent=1, ensure_ascii=False))
    for rel in overrides:
        z.write(repo / rel, "overrides/" + rel)
    for script in ("sync.bat", "sync.js", "popups.ps1"):
        z.write(repo / "scripts" / script, "overrides/" + script)

print(f"{out.name}: {len(out_files)} downloads, {len(overrides)} override files, "
      f"{out.stat().st_size / 1e6:.1f} MB")
