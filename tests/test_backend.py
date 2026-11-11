"""Argument-validation tests for backend.py. No Hyprland needed: hyprctl is mocked."""
import importlib.util, io, json, os, sys, unittest
from unittest import mock

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("backend", os.path.join(HERE, "..", "backend.py"))
backend = importlib.util.module_from_spec(spec)
spec.loader.exec_module(backend)

A, B = "0xaaaa", "0xbbbb"


def client(addr, ws=1, **kw):
    c = {"address": addr, "workspace": {"id": ws}, "floating": False, "fullscreen": 0,
         "grouped": [], "at": [0, 0], "size": [100, 100]}
    c.update(kw)
    return c


class PlaceValidation(unittest.TestCase):
    def setUp(self):
        p = mock.patch.object(backend, "query", side_effect=AssertionError("query must not run"))
        self.query = p.start(); self.addCleanup(p.stop)
        e = mock.patch.object(backend, "evaluate", side_effect=AssertionError("evaluate must not run"))
        self.evaluate = e.start(); self.addCleanup(e.stop)

    def test_rejects_bad_addresses(self):
        for a, b in [("abc", B), (A, "0xzz"), ("0x", B), (A + ";rm", B), ("", B)]:
            with self.assertRaises(ValueError):
                backend.place(a, b, "l")

    def test_rejects_same_window(self):
        with self.assertRaises(ValueError):
            backend.place(A, A, "l")

    def test_rejects_bad_direction(self):
        for d in ["", "left", "u", "L", "l;"]:
            with self.assertRaises(ValueError):
                backend.place(A, B, d)


class PlaceLookups(unittest.TestCase):
    def test_unknown_window(self):
        with mock.patch.object(backend, "query", return_value=[client(A)]):
            with self.assertRaises(ValueError):
                backend.place(A, B, "r")

    def test_invalid_destination_workspace(self):
        with mock.patch.object(backend, "query", return_value=[client(A), client(B, ws=-99)]):
            with self.assertRaises(ValueError):
                backend.place(A, B, "r")

    def test_floating_target_falls_back(self):
        clients = [client(A, ws=1), client(B, ws=2, floating=True)]
        calls = []
        def fake_query(name):
            return [dict(c) for c in clients] if name == "clients" else []
        def fake_eval(code):
            calls.append(code)
            clients[0]["workspace"] = {"id": 2}
        with mock.patch.object(backend, "query", side_effect=fake_query), \
             mock.patch.object(backend, "evaluate", side_effect=fake_eval):
            self.assertEqual(backend.place(A, B, "l"), {"result": "fallback", "reason": "floating"})
        self.assertEqual(len(calls), 1)
        self.assertIn('address:' + A, calls[0])


class HyprLook(unittest.TestCase):
    """hypr: one `hyprctl --batch` -> the visual options + animation leaves/beziers."""
    def reply(self, drop=None):
        docs = []
        for name in backend.HYPR_OPTIONS:
            if name == drop: docs.append("no such option"); continue
            v = {"animations:enabled": '"bool": true', "decoration:active_opacity": '"float": 0.850000', "decoration:shadow:enabled": '"bool": true',
                 "decoration:shadow:range": '"int": 10', "decoration:shadow:render_power": '"int": 2', "decoration:shadow:color": '"gradient": "ff000000 0deg"',
                 "decoration:shadow:offset": '"vec2": [0,0]', "decoration:blur:enabled": '"bool": true', "decoration:blur:size": '"int": 5',
                 "decoration:blur:passes": '"int": 4'}[name]
            docs.append('{"option": "%s", %s, "set": true }' % (name, v))
        docs.append('[[{"name": "layers", "overridden": true, "bezier": "easeOutQuint", "enabled": true, "speed": 3.81, "style": ""}],\n[{"name": "easeOutQuint", "X0": 0.23, "Y0": 1.0, "X1": 0.32, "Y1": 1.0}]]')
        return "\n\n\n".join(docs) + "\n"

    def test_parses_batch_output(self):
        with mock.patch.object(backend.subprocess, "check_output", return_value=self.reply()) as co:
            r = backend.hypr_look()
        args = co.call_args[0][0]
        self.assertEqual(args[:2], ["hyprctl", "--batch"]); self.assertEqual(co.call_count, 1)           # one call, not one per option
        self.assertTrue(all("j/getoption " + o in args[2] for o in backend.HYPR_OPTIONS)); self.assertIn("j/animations", args[2])
        self.assertEqual(r["opts"]["decoration:active_opacity"], 0.85); self.assertEqual(r["opts"]["decoration:shadow:color"], "ff000000 0deg")
        self.assertEqual(r["opts"]["decoration:shadow:offset"], [0, 0]); self.assertIs(r["opts"]["decoration:blur:enabled"], True)
        self.assertEqual(r["animations"][0][0]["speed"], 3.81); self.assertEqual(r["animations"][1][0]["name"], "easeOutQuint")

    def test_unknown_option_is_left_out(self):
        with mock.patch.object(backend.subprocess, "check_output", return_value=self.reply(drop="decoration:shadow:offset")):
            r = backend.hypr_look()
        self.assertNotIn("decoration:shadow:offset", r["opts"]); self.assertIn("decoration:shadow:range", r["opts"])

    def test_truncated_reply_fails(self):
        with mock.patch.object(backend.subprocess, "check_output", return_value='{"option": "x", "int": 1, "set": true }\n'):
            with self.assertRaises(RuntimeError): backend.hypr_look()

    def test_main_dispatch(self):
        with mock.patch.object(sys, "argv", ["backend.py", "hypr"]), mock.patch.object(backend, "hypr_look", return_value={"opts": {}, "animations": []}) as h, \
             mock.patch("builtins.print") as pr:
            backend.main()
        h.assert_called_once_with(); self.assertEqual(json.loads(pr.call_args[0][0]), {"opts": {}, "animations": []})


class Main(unittest.TestCase):
    def test_usage(self):
        for argv in (["backend.py"], ["backend.py", "place", A, B], ["backend.py", "nope", A, B, "l"]):
            with mock.patch.object(sys, "argv", argv), self.assertRaises(ValueError):
                backend.main()


class WorkspaceMode(unittest.TestCase):
    def test_reads_last_mode(self):
        import tempfile, pathlib
        with tempfile.TemporaryDirectory() as d:
            base = pathlib.Path(d) / "omarchy/workspace-layouts"; base.mkdir(parents=True)
            (base / "3.lua").write_text('mode = "scrolling"\n')
            with mock.patch.dict(os.environ, {"XDG_STATE_HOME": d}):
                self.assertEqual(backend.workspace_mode(3, []), "scrolling")
                self.assertEqual(backend.workspace_mode(4, [{"id": 4, "tiledLayout": "floating"}]), "floating")
                self.assertEqual(backend.workspace_mode(9, []), "dwindle")


if __name__ == "__main__":
    unittest.main()
