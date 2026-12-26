#!/usr/bin/env python3
"""A simulated Bambu Lab printer for the contract test: MQTT over TLS on 127.0.0.1:8883.

It accepts only the access code 12345678. It answers the commands that Layerbay uses: pause, resume, stop, speed, light, nozzle, bed,
the checks of the print and the calibration.
It has no camera and no file server. Usage: fake_printer.py SERIAL
"""

import asyncio
import json
import pathlib
import re
import ssl
import subprocess
import sys
import tempfile

SERIAL = sys.argv[1]
CODE = b"12345678"
status = {
    "gcode_state": "RUNNING", "subtask_name": "Contract vase", "gcode_file": "vase.gcode.3mf", "mc_percent": 46,
    "mc_remaining_time": 84, "layer_num": 142, "total_layer_num": 310, "nozzle_temper": 219.6,
    "nozzle_target_temper": 220, "bed_temper": 55, "bed_target_temper": 55, "chamber_temper": 36, "spd_lvl": 2,
    "wifi_signal": "-52dBm", "lights_report": [{"node": "chamber_light", "mode": "off"}], "hms": [],
    "xcam": {"cfg": 0b1010_0000, "first_layer_inspector": True},
    "ams": {
        "ams": [{"id": "0", "humidity": "4", "temp": "26.1", "tray": [
            {"id": "0", "tray_type": "PLA", "tray_sub_brands": "PLA Basic", "tray_color": "22B69EFF", "remain": 72},
            {"id": "1", "tray_type": "PETG", "tray_sub_brands": "PETG HF", "tray_color": "FF853DFF", "remain": 8},
            {"id": "2"}, {"id": "3"},
        ]}],
        "ams_exist_bits": "1", "tray_exist_bits": "3", "tray_now": "0",
    },
}
clients = set()


def length(size):
    data = bytearray()
    while True:
        size, digit = divmod(size, 128)
        data.append(digit | (0x80 if size else 0))
        if not size:
            return bytes(data)


def publish(topic, value):
    body = len(topic).to_bytes(2, "big") + topic.encode() + json.dumps(value).encode()
    return b"\x30" + length(len(body)) + body


def report():
    message = publish(f"device/{SERIAL}/report", {"print": {"command": "push_status", "msg": 0, **status}})
    for writer in clients:
        writer.write(message)


def answer(message):
    """Without an answer to this command, the server ends the connection."""
    command = message.get("print", {})
    if command.get("command") == "ams_filament_setting":
        reply = publish(f"device/{SERIAL}/report", {"print": {**command, "result": "success", "reason": ""}})
        for writer in clients:
            writer.write(reply)


def handle(message):
    command = message.get("print", {})
    match command.get("command"):
        case "pause":
            status["gcode_state"] = "PAUSE"
        case "resume":
            status["gcode_state"] = "RUNNING"
        case "stop":
            status["gcode_state"] = "FAILED"
        case "print_speed":
            status["spd_lvl"] = int(command["param"])
        case "gcode_line":
            for code, key in (("M104", "nozzle"), ("M140", "bed")):
                if found := re.search(code + r"\D*?S(\d+)", command["param"]):
                    status[key + "_target_temper"] = int(found[1])
        case "calibration":
            # Bit 1 is the bed level. The printer reports its calibration as a print. After 4 seconds, the vase is back.
            before = {key: status.get(key, 0) for key in ("gcode_state", "stg_cur", "subtask_name", "gcode_file")}
            status.update(gcode_state="RUNNING", stg_cur=1 if command["option"] == 0b10 else 25,
                          subtask_name="auto_cali_for_user", gcode_file="/usr/etc/print/auto_cali_for_user.gcode")
            asyncio.get_running_loop().call_later(4, status.update, before)
        case "set_bed_temp":
            status["bed_target_temper"] = int(command["temp"])
        case "set_nozzle_temp":
            status["nozzle_target_temper"] = int(command["target_temp"])
    check = message.get("xcam", {})
    match check.get("module_name"):
        case "first_layer_inspector":
            status["xcam"]["first_layer_inspector"] = check["control"]
        case "spaghetti_detector":
            # Bits 5 and 6 are the sensitivity, bit 7 is the switch.
            level = ["low", "medium", "high"].index(check["halt_print_sensitivity"])
            status["xcam"]["cfg"] = level << 5 | check["control"] << 7
    light = message.get("system", {})
    if light.get("command") == "ledctrl" and light.get("led_node") == "chamber_light":
        status["lights_report"][0]["mode"] = light["led_mode"]


async def serve(reader, writer):
    try:
        while True:
            kind = (await reader.readexactly(1))[0]
            size, shift = 0, 0
            while True:
                digit = (await reader.readexactly(1))[0]
                size |= (digit & 0x7F) << shift
                shift += 7
                if not digit & 0x80:
                    break
            body = await reader.readexactly(size)
            match kind >> 4:
                case 1:
                    # The password is the last field. The answer 5 means "not permitted".
                    is_correct = body.endswith(len(CODE).to_bytes(2, "big") + CODE)
                    writer.write(b"\x20\x02\x00" + (b"\x00" if is_correct else b"\x05"))
                    if not is_correct:
                        await writer.drain()
                        break
                case 3:
                    end = 2 + int.from_bytes(body[:2], "big")
                    if kind & 6:
                        writer.write(b"\x40\x02" + body[end : end + 2])
                        end += 2
                    message = json.loads(body[end:])
                    print("command", json.dumps(message)[:160], flush=True)
                    handle(message)
                    answer(message)
                    report()
                case 8:
                    writer.write(b"\x90\x03" + body[:2] + b"\x00")
                    clients.add(writer)
                    report()
                case 12:
                    writer.write(b"\xd0\x00")
                case 14:
                    break
            await writer.drain()
    except (asyncio.IncompleteReadError, ConnectionError):
        pass
    finally:
        clients.discard(writer)
        writer.close()


async def main():
    with tempfile.TemporaryDirectory() as folder:
        key, certificate = pathlib.Path(folder, "key.pem"), pathlib.Path(folder, "certificate.pem")
        subprocess.run(
            ["openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "2", "-subj", f"/CN={SERIAL}",
             "-keyout", key, "-out", certificate],
            check=True, capture_output=True,
        )
        context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        context.load_cert_chain(certificate, key)
    server = await asyncio.start_server(serve, "127.0.0.1", 8883, ssl=context)
    print("ready", flush=True)
    async with server:
        while True:
            await asyncio.sleep(2)
            report()


asyncio.run(main())
