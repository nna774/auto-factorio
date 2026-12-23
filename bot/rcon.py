"""Factorio RCON の最小クライアント（Source RCON プロトコル）。"""
import socket
import struct
from pathlib import Path

SERVERDATA_AUTH = 3
SERVERDATA_EXECCOMMAND = 2


SERVER = Path(__file__).resolve().parent.parent / "server"


def default_port():
    ports = SERVER / "ports"
    return int(ports.read_text().split()[0]) if ports.exists() else 27015


class RCON:
    def __init__(self, host="127.0.0.1", port=None, password=None):
        if password is None:
            password = (SERVER / "rcon-password").read_text().strip()
        self.sock = socket.create_connection((host, port or default_port()), timeout=30)
        self._id = 0
        self._send(SERVERDATA_AUTH, password)
        rid, _type, _body = self._recv()
        if rid == -1:
            raise RuntimeError("RCON auth failed")

    def _send(self, ptype, body):
        self._id += 1
        payload = struct.pack("<ii", self._id, ptype) + body.encode("utf-8") + b"\x00\x00"
        self.sock.sendall(struct.pack("<i", len(payload)) + payload)
        return self._id

    def _recv_exact(self, n):
        buf = b""
        while len(buf) < n:
            chunk = self.sock.recv(n - len(buf))
            if not chunk:
                raise ConnectionError("RCON connection closed")
            buf += chunk
        return buf

    def _recv(self):
        (length,) = struct.unpack("<i", self._recv_exact(4))
        data = self._recv_exact(length)
        rid, ptype = struct.unpack("<ii", data[:8])
        return rid, ptype, data[8:-2].decode("utf-8", errors="replace")

    def cmd(self, command):
        rid = self._send(SERVERDATA_EXECCOMMAND, command)
        while True:
            got, _type, body = self._recv()
            if got == rid:
                return body

    def lua(self, code):
        """/sc で Lua を実行する。値を返したい時は rcon.print(...) を使う。"""
        return self.cmd("/sc " + code.replace("\n", " "))


if __name__ == "__main__":
    import sys
    r = RCON()
    print(r.lua(sys.argv[1]) if len(sys.argv) > 1 else r.cmd("/version"))
