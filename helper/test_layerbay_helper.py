import json
import threading
import unittest
from http.server import BaseHTTPRequestHandler, HTTPServer

import layerbay_helper as helper


def status(progress, state="RUNNING", job="Vase", **more):
    return {"connected": True, "state": state, "progress": progress, "subtask_name": job, **more}


class ProgressTests(unittest.TestCase):
    def sent(self, *statuses):
        progress = helper.Progress()
        messages = [progress.message("Workshop", item) for item in statuses]
        return [item["progress"] for item in messages if item]

    def test_sends_each_step_one_time_without_the_steps_of_bambuddy(self):
        self.assertEqual(self.sent(*(status(value) for value in range(101))), [
            5, 10, 15, 20, 30, 35, 40, 45, 55, 60, 65, 70, 80, 85, 90, 95,
        ])

    def test_the_first_look_sends_nothing(self):
        self.assertEqual(self.sent(status(43), status(44)), [])
        self.assertEqual(self.sent(status(43), status(46)), [46])

    def test_a_new_print_starts_again(self):
        self.assertEqual(self.sent(status(90), status(2, job="Gear"), status(6, job="Gear")), [6])
        self.assertEqual(self.sent(status(90), status(100, "FINISH"), status(1), status(5)), [5])

    def test_the_end_of_a_pause_sends_the_progress(self):
        self.assertEqual(self.sent(status(41), status(41, "PAUSE"), status(41, "PAUSE"), status(41)), [41])

    def test_an_offline_printer_keeps_its_step(self):
        self.assertEqual(self.sent(status(41), {"connected": False}, status(42), status(45)), [45])

    def test_optional_values(self):
        progress = helper.Progress()
        progress.message("A", status(4))
        message = progress.message("A", status(5.9, remaining_time=80, layer_num=12, total_layers=0))
        self.assertEqual(message, {
            "layerbay": 1, "printer": "A", "job": "Vase", "progress": 5, "minutes": 80, "layer": 12,
        })
        self.assertIsNone(progress.message("A", status(None)))


class Server(BaseHTTPRequestHandler):
    channels = [{"name": "Layerbay", "provider_type": "webhook"}]
    progress = 4
    messages = []
    keys = set()

    def answer(self, value):
        self.keys.add(self.headers["X-API-Key"])
        data = json.dumps(value).encode()
        self.send_response(200)
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        self.answer({
            "/api/v1/printers/": [{"id": 1, "name": "Workshop"}, {"id": 2, "name": "Old", "is_active": False}],
            "/api/v1/printers/1/status": status(Server.progress),
            "/api/v1/notifications/app-message/channels": Server.channels,
        }[self.path])

    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        Server.messages.append((self.path, body))
        self.answer({"channels": 1})

    def log_message(self, *_):
        pass


class LookTests(unittest.TestCase):
    def setUp(self):
        self.http = HTTPServer(("127.0.0.1", 0), Server)
        threading.Thread(target=self.http.serve_forever, daemon=True).start()
        self.server = helper.Bambuddy(f"http://127.0.0.1:{self.http.server_port}/", "key")
        self.log = []
        Server.messages, Server.progress = [], 4
        Server.channels = [{"name": "Layerbay", "provider_type": "webhook"}]

    def tearDown(self):
        self.http.shutdown()
        self.http.server_close()

    def run_steps(self):
        progress = helper.Progress()
        for value in (4, 6):
            Server.progress = value
            helper.look(self.server, progress, self.log.append)

    def test_sends_through_bambuddy(self):
        self.run_steps()
        (path, body), = Server.messages
        self.assertEqual(path, "/api/v1/notifications/app-message")
        self.assertEqual(json.loads(body["message"])["progress"], 6)
        self.assertEqual(Server.keys, {"key"})
        self.assertNotIn("Vase", " ".join(self.log))

    def test_does_not_fill_a_different_channel(self):
        Server.channels = [*Server.channels, {"name": "Telegram", "provider_type": "telegram"}]
        self.run_steps()
        self.assertEqual(Server.messages, [])
        self.assertIn("Telegram", self.log[0])

    def test_says_that_no_phone_waits(self):
        Server.channels = []
        self.run_steps()
        self.assertEqual(Server.messages, [])
        self.assertEqual(len(self.log), 1)


if __name__ == "__main__":
    unittest.main()
