import base64
import ctypes
import gzip
import json
import os
from pathlib import Path
import struct
import unittest

ROOT = Path(__file__).resolve().parents[1]


class BackupTests(unittest.TestCase):
    def test_sources_and_assets(self):
        inputs = json.loads((ROOT / "obs-avatar.json").read_text(encoding="utf-8"))["inputs"]
        self.assertEqual([s["name"] for s in inputs], ["Image Reaction", "Image Reaction 2"])
        for source in inputs:
            self.assertEqual(len(source["filters"]), 5)
            for settings in [source["settings"], *(f["settings"] for f in source["filters"])]:
                for value in settings.values():
                    if isinstance(value, str) and value.startswith("@/"):
                        self.assertTrue((ROOT / value[2:]).is_file(), value)
            for effect in source["filters"]:
                if effect["kind"] == "shader_filter":
                    shader = (ROOT / effect["shader_file"]).read_text(encoding="utf-8")
                    self.assertIn("mainImage", shader)
                if effect["name"] == "PetPet":
                    self.assertIn("? float4(0.0, 0.0, 0.0, 0.0)", shader)
                    self.assertIn("float2(120.0, -180.0)", shader)
                    self.assertNotIn("hand.y = max", shader)

    def test_padded_art(self):
        for relative in ("Cabelo no OBS/cabelo.png", "Resgate Olhos/olhos-contorno.png",
                         "Rosto meme/rosto-cores.png", "PetPet/avatar-sorriso-leve-padded.png"):
            with (ROOT / relative).open("rb") as image:
                header = image.read(24)
            self.assertEqual(header[:8], b"\x89PNG\r\n\x1a\n")
            self.assertEqual(struct.unpack(">II", header[16:24]), (757, 624))

    def test_streamerbot_export(self):
        data = base64.b64decode((ROOT / "Streamer.bot-Reacoes.txt").read_text().strip())
        self.assertEqual(data[:4], b"SBAE")
        actions = json.loads(gzip.decompress(data[4:]))["data"]["actions"]
        self.assertEqual({a["name"] for a in actions},
                         {"Ficar careca", "Bonk", "Olhos saltados", "Rosto meme", "PetPet"})
        for action in actions:
            self.assertFalse(action["triggers"])
            request = json.loads(action["subActions"][0]["raw"])
            self.assertEqual(request["requestType"], "TriggerHotkeyByName")

    @unittest.skipUnless(os.name == "nt" and Path(r"C:\Program Files\obs-studio\bin\64bit\lua51.dll").is_file(),
                         "Lua do OBS não disponível")
    def test_lua_syntax(self):
        lua = ctypes.CDLL(r"C:\Program Files\obs-studio\bin\64bit\lua51.dll")
        lua.luaL_newstate.restype = ctypes.c_void_p
        lua.luaL_loadfile.argtypes = [ctypes.c_void_p, ctypes.c_char_p]
        lua.lua_close.argtypes = [ctypes.c_void_p]
        state = lua.luaL_newstate()
        self.assertTrue(state)
        try:
            for path in ROOT.rglob("*.lua"):
                self.assertEqual(lua.luaL_loadfile(state, str(path).encode("mbcs")), 0, str(path))
        finally:
            lua.lua_close(state)


if __name__ == "__main__":
    unittest.main()
