"""Windows release configuration checks. Never include input in errors."""
import datetime
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import zipfile

ASSET = Path("assets/elmahdi-services.json")
BUNDLED = "data/flutter_assets/assets/elmahdi-services.json"
FIXTURE = Path("test/fixtures/elmahdi-services.placeholder.json")
KEYS = re.compile(rb"(?:ecp_[0-9a-fA-F]{64}|lic_[0-9a-fA-F]{48})")
IDENTITY = {
    "kind": "elmahdi-cloud-app-config",
    "app": "waraqatak-windows",
    "project": "waraqatak",
    "environment": "prod",
    "platform": "windows",
    "client_id": "com.elmahdi.waraqatak.windows",
    "api_base": "https://api.almhdy24.com/api/v1/",
}
REQUIRED = {"config.read", "licenses.use", "events.write", "crash.write",
            "feedback.write", "notices.read"}


def require(condition):
    if not condition:
        raise ValueError()


def unique(pairs):
    require(len(pairs) == len(dict(pairs)))
    return dict(pairs)


def validate(raw):
    data = json.loads(raw.decode("utf-8"), object_pairs_hook=unique)
    require(type(data) is dict and type(data.get("version")) is int and data["version"] == 1)
    require(set(data) == set(IDENTITY) | {"version", "generated_at", "public_key", "services", "scopes"})
    require(all(data[k] == v for k, v in IDENTITY.items()))
    require(re.fullmatch(r"ecp_[a-f0-9]{64}", data["public_key"]))
    datetime.datetime.fromisoformat(data["generated_at"].replace("Z", "+00:00"))
    for field in ("services", "scopes"):
        require(type(data[field]) is list and all(type(v) is str for v in data[field]))
    require({"config", "licenses"} == set(data["services"]))
    require(REQUIRED <= set(data["scopes"]) <= REQUIRED | {"flags.read", "push.register", "sync.use"})
    return data


def guard():
    listed = subprocess.check_output(["git", "ls-files", "-z"]).split(b"\0")
    for name in filter(None, listed):
        path = Path(os.fsdecode(name))
        require(path != ASSET and not KEYS.search(path.read_bytes()))
    require(not KEYS.search(FIXTURE.read_bytes()))


def check(argv):
    action = argv[0]
    if action == "guard":
        guard()
        return
    if action == "fixture":
        raw = FIXTURE.read_bytes()
        require(not KEYS.search(raw))
        ASSET.write_bytes(raw)
        return
    if action == "inject":
        contents = os.environ["ELMAHDI_SERVICES_JSON"].encode("utf-8")
        validate(contents)
        ASSET.write_bytes(contents)
    source = ASSET.read_bytes()
    validate(source)
    if action == "directory":
        raw = (Path(argv[1]) / BUNDLED).read_bytes()
    elif action == "zip":
        with zipfile.ZipFile(argv[1]) as archive:
            require(archive.namelist().count(BUNDLED) == 1)
            raw = archive.read(BUNDLED)
    else:
        require(action == "inject")
        raw = source
    validate(raw)
    require(raw == source)


if __name__ == "__main__":
    try:
        check(sys.argv[1:])
    except Exception:
        print("Windows configuration check FAILED")
        sys.exit(1)
    print("Windows configuration check passed")
