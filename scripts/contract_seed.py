#!/usr/bin/env python3
"""Prepares a NEW local Bambuddy server for the contract test, then prints the environment for `swift test`.

The server must be empty and must be on this machine. The account below exists only on that server.
Usage: contract_seed.py http://127.0.0.1:8017 [--with-sign-in]
"""

import io
import json
import struct
import sys
import urllib.error
import urllib.request
import uuid
import zipfile
import zlib

BASE = sys.argv[1].rstrip("/")
SERIAL = "00M00A000000001"
USER, PASSWORD = "contract", "Contract-Test-1"
if not BASE.startswith(("http://127.0.0.1:", "http://localhost:")):
    sys.exit("Only a server on this machine is permitted.")


def call(method, path, body=None, headers=None, raw=None):
    data = raw if raw is not None else json.dumps(body).encode() if body is not None else None
    request = urllib.request.Request(BASE + "/api/v1" + path, data=data, method=method, headers={
        "Content-Type": "application/json", **(headers or {}),
    })
    try:
        with urllib.request.urlopen(request, timeout=40) as answer:
            text = answer.read()
            return json.loads(text) if text else None
    except urllib.error.HTTPError as error:
        sys.exit(f"{method} {path}: {error.code} {error.read()[:400].decode()}")


def png(side, color):
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    rows = b"".join(b"\0" + bytes(color) * side for _ in range(side))
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", side, side, 8, 2, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b""))


def sliced_file(name, color):
    data = io.BytesIO()
    with zipfile.ZipFile(data, "w") as file:
        file.writestr("[Content_Types].xml", '<?xml version="1.0"?><Types xmlns='
                      '"http://schemas.openxmlformats.org/package/2006/content-types"/>')
        file.writestr("3D/3dmodel.model", '<?xml version="1.0"?><model unit="millimeter" xmlns='
                      '"http://schemas.microsoft.com/3dmanufacturing/core/2015/02">'
                      f'<metadata name="Title">{name}</metadata><resources/><build/></model>')
        file.writestr("Metadata/plate_1.png", png(64, color))
        file.writestr("Metadata/plate_1.gcode", "; total layer number: 310\nG28\n")
        file.writestr("Metadata/slice_info.config", '<?xml version="1.0"?><config><plate>'
                      '<metadata key="index" value="1"/><metadata key="prediction" value="9360"/>'
                      '<metadata key="weight" value="86"/><metadata key="printer_model_id" value="C11"/>'
                      '<filament id="1" type="PLA" color="#22B69E" used_m="28" used_g="86"/></plate></config>')
    return data.getvalue()


if "--with-sign-in" in sys.argv:
    call("POST", "/auth/setup", {"auth_enabled": True, "admin_username": USER, "admin_password": PASSWORD})
    token = call("POST", "/auth/login", {"username": USER, "password": PASSWORD})["access_token"]
    key = call("POST", "/api-keys/", {"name": "contract", "can_control_printer": True},
               {"Authorization": "Bearer " + token})["key"]
    print(f"CONTRACT_SERVER={BASE} CONTRACT_USER={USER} CONTRACT_PASSWORD={PASSWORD} CONTRACT_KEY={key}")
    sys.exit()

# The test must not send a request to Bambu Lab.
call("PATCH", "/settings/", {"check_printer_firmware": False})
printer = call("POST", "/printers/", {
    "name": "Contract printer", "serial_number": SERIAL, "ip_address": "127.0.0.1", "access_code": "12345678",
    "model": "X1C",
})
for name, color in (("Contract vase", (34, 182, 158)), ("Contract gear", (243, 202, 69))):
    boundary = uuid.uuid4().hex
    body = (f'--{boundary}\r\nContent-Disposition: form-data; name="file"; filename="{name}.gcode.3mf"\r\n'
            "Content-Type: application/octet-stream\r\n\r\n").encode() + sliced_file(name, color)
    body += f"\r\n--{boundary}--\r\n".encode()
    archive = call("POST", f"/archives/upload?printer_id={printer['id']}", raw=body,
                   headers={"Content-Type": "multipart/form-data; boundary=" + boundary})
    # Not a real video: the test compares only the bytes.
    video = (f'--{boundary}\r\nContent-Disposition: form-data; name="file"; filename="timelapse.mp4"\r\n'
             f"Content-Type: video/mp4\r\n\r\ncontract video\r\n--{boundary}--\r\n").encode()
    call("POST", f"/archives/{archive['id']}/timelapse/upload", raw=video,
         headers={"Content-Type": "multipart/form-data; boundary=" + boundary})
    call("POST", "/queue/", {"archive_id": archive["id"], "printer_id": printer["id"], "manual_start": True})
for name, color, used in (("Lagoon", "22B69EFF", 280), ("Tangerine", "FF853DFF", 920)):
    call("POST", "/inventory/spools", {
        "material": "PLA", "subtype": "Basic", "brand": "Contract", "color_name": name, "rgba": color,
        "label_weight": 1000, "weight_used": used,
    })
print(f"CONTRACT_SERVER={BASE}")
