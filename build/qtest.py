#!/usr/bin/env python3
"""Tiny QEMU test helper for Windowsn't ISOs (QMP + serial socket)."""
import json, os, re, socket, subprocess, sys, time

BASE = os.path.dirname(os.path.abspath(__file__))
QT = os.path.join(BASE, "qtest")
os.makedirs(QT, exist_ok=True)
QMP = os.path.join(QT, "qmp.sock")
SERIAL = os.path.join(QT, "serial.sock")
SERLOG = os.path.join(QT, "serial.log")


class QMPClient:
    def __init__(self, path=QMP):
        self.s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.s.connect(path)
        self.f = self.s.makefile("rw")
        self._read()  # greeting
        self.cmd("qmp_capabilities")

    def _read(self):
        while True:
            line = self.f.readline()
            if not line:
                raise EOFError("qmp closed")
            msg = json.loads(line)
            if "return" in msg or "error" in msg:
                return msg

    def cmd(self, name, args=None):
        d = {"execute": name}
        if args is not None:
            d["arguments"] = args
        self.f.write(json.dumps(d) + "\n")
        self.f.flush()
        return self._read()

    def hmp(self, line):
        return self.cmd("human-monitor-command", {"command-line": line})


def shot(name):
    c = QMPClient()
    ppm = os.path.join(QT, name + ".ppm")
    png = os.path.join(QT, name + ".png")
    r = c.cmd("screendump", {"filename": ppm})
    if "error" in r:
        print("screendump error:", r)
        return 1
    subprocess.run(["magick", ppm, png], check=True)
    print(png)


def click(x, y, button="left", hold=60):
    c = QMPClient()
    ax = int(x * 32767 / 1024)
    ay = int(y * 32767 / 768)
    ev = [
        {"type": "abs", "data": {"axis": "x", "value": ax}},
        {"type": "abs", "data": {"axis": "y", "value": ay}},
    ]
    r = c.cmd("input-send-event", {"events": ev})
    time.sleep(0.15)
    r = c.cmd("input-send-event", {"events": [{"type": "btn", "data": {"down": True, "button": button}}]})
    time.sleep(hold / 1000.0)
    r = c.cmd("input-send-event", {"events": [{"type": "btn", "data": {"down": False, "button": button}}]})
    print("click", x, y, button, r)


def move(x, y):
    c = QMPClient()
    ax = int(x * 32767 / 1024)
    ay = int(y * 32767 / 768)
    c.cmd("input-send-event", {"events": [
        {"type": "abs", "data": {"axis": "x", "value": ax}},
        {"type": "abs", "data": {"axis": "y", "value": ay}},
    ]})


def key(k):
    c = QMPClient()
    r = c.hmp("sendkey " + k)
    print("key", k, r)


def serial_send(text, wait=1.0, read=2.0):
    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    s.settimeout(2.0)
    try:
        s.connect(SERIAL)
        time.sleep(0.3)
        s.sendall(text.encode() + b"\n")
        end = time.time() + read
        out = b""
        while time.time() < end:
            try:
                d = s.recv(65536)
                if not d:
                    break
                out += d
            except socket.timeout:
                pass
        time.sleep(max(0.0, wait - read) if wait > read else 0)
        sys.stdout.write(out.decode(errors="replace"))
    finally:
        s.close()


def serial_tail(n=30):
    try:
        data = open(SERLOG, "rb").read().decode(errors="replace")
    except FileNotFoundError:
        print("(no serial log)")
        return
    lines = data.replace("\r", "").split("\n")
    print("\n".join(lines[-n:]))


def wait_serial(pattern, timeout=300, quiet=False):
    end = time.time() + timeout
    rx = re.compile(pattern)
    while time.time() < end:
        try:
            data = open(SERLOG, "rb").read().decode(errors="replace")
        except FileNotFoundError:
            data = ""
        if rx.search(data):
            if not quiet:
                print("matched:", pattern)
            return 0
        time.sleep(1)
    print("TIMEOUT waiting for", pattern)
    serial_tail(25)
    return 1


def brightness():
    c = QMPClient()
    ppm = os.path.join(QT, "b.ppm")
    c.cmd("screendump", {"filename": ppm})
    out = subprocess.run(["magick", ppm, "-format", "%[fx:mean] %[fx:standard_deviation]", "info:"],
                         capture_output=True, text=True)
    print(out.stdout.strip())


def start(qemu_args):
    pidf = os.path.join(QT, "qemu.pid")
    if os.path.exists(pidf):
        try:
            os.kill(int(open(pidf).read().strip()), 0)
            print("qemu already running")
            return 1
        except Exception:
            os.remove(pidf)
    for p in (QMP, SERIAL, SERLOG):
        try:
            os.remove(p)
        except FileNotFoundError:
            pass
    cmd = ["qemu-system-x86_64", "-enable-kvm", "-M", "pc", "-cpu", "host", "-m", "2048", "-smp", "2",
           "-display", "none", "-vnc", "127.0.0.1:7",
           "-qmp", f"unix:{QMP},server=on,wait=off",
           "-chardev", f"socket,id=ser,path={SERIAL},server=on,wait=off,logfile={SERLOG}",
           "-serial", "chardev:ser",
           "-device", "qemu-xhci", "-device", "usb-tablet",
           "-netdev", "user,id=n0", "-device", "virtio-net-pci,netdev=n0"] + qemu_args
    log = open(os.path.join(QT, "qemu.log"), "wb")
    p = subprocess.Popen(cmd, stdout=log, stderr=subprocess.STDOUT, start_new_session=True)
    open(pidf, "w").write(str(p.pid))
    print("qemu pid", p.pid)
    return 0


def stop():
    pidf = os.path.join(QT, "qemu.pid")
    try:
        pid = int(open(pidf).read().strip())
        os.kill(pid, 15)
        time.sleep(1)
        try:
            os.kill(pid, 9)
        except Exception:
            pass
        print("stopped", pid)
    except Exception as e:
        print("no qemu:", e)
    try:
        os.remove(pidf)
    except FileNotFoundError:
        pass


if __name__ == "__main__":
    cmd = sys.argv[1]
    a = sys.argv[2:]
    if cmd == "shot":
        shot(a[0])
    elif cmd == "click":
        click(int(a[0]), int(a[1]), a[2] if len(a) > 2 else "left")
    elif cmd == "move":
        move(int(a[0]), int(a[1]))
    elif cmd == "key":
        key(a[0])
    elif cmd == "serial":
        serial_send(a[0], read=float(a[1]) if len(a) > 1 else 2.0)
    elif cmd == "tail":
        serial_tail(int(a[0]) if a else 30)
    elif cmd == "wait":
        sys.exit(wait_serial(a[0], int(a[1]) if len(a) > 1 else 300))
    elif cmd == "brightness":
        brightness()
    elif cmd == "start":
        sys.exit(start(a))
    elif cmd == "stop":
        stop()
    else:
        print("unknown command")
        sys.exit(2)
