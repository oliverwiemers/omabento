"""A mouse for a wlroots compositor's seat, over the Wayland protocol itself.

Takes steps on standard input, "x,y" to go there, "click", "right" for
the other button, and "x,y:x,y" to drag, with more stops as "x,y>x,y>x,y", and
prints each when it is done. Positions are on a 1280x720 screen.
"""
import os, socket, struct, sys, time
W, H = 1280, 720
s = socket.socket(socket.AF_UNIX); s.connect(os.environ["XDG_RUNTIME_DIR"] + "/" + os.environ["WAYLAND_DISPLAY"])
def send(obj, op, body=b""): s.sendall(struct.pack("<II", obj, (8 + len(body)) << 16 | op) + body)
def string(t): b = t.encode() + b"\0"; return struct.pack("<I", len(b)) + b + b"\0" * (-len(b) % 4)
send(1, 1, struct.pack("<I", 2)); send(1, 0, struct.pack("<I", 3))
data = b""; name = None
while name is None:
    data += s.recv(65536)
    while len(data) >= 8:
        obj, w = struct.unpack_from("<II", data); size = w >> 16
        if len(data) < size: break
        if obj == 2 and w & 0xffff == 0:
            n, l = struct.unpack_from("<II", data, 8); iface = data[16:16 + l - 1].decode()
            if iface == "zwlr_virtual_pointer_manager_v1": name = n
        data = data[size:]
send(2, 0, struct.pack("<I", name) + string("zwlr_virtual_pointer_manager_v1") + struct.pack("<II", 1, 4))
send(4, 0, struct.pack("<II", 0, 5))
clock = 0
def frame(): send(5, 4); time.sleep(.015)
def to(x, y):
    global clock; clock += 30
    send(5, 1, struct.pack("<IIIII", clock, x, y, W, H)); frame()
def button(down, which=0x110):
    global clock; clock += 30
    send(5, 2, struct.pack("<III", clock, which, down)); frame()
def point(text): return tuple(map(int, text.split(",")))
def glide(a, b, steps=20):
    for i in range(1, steps + 1): to(a[0] + (b[0] - a[0]) * i // steps, a[1] + (b[1] - a[1]) * i // steps)
for line in sys.stdin:
    step = line.strip()
    stops = [point(stop) for stop in step.replace(":", ">").split(">")] if "," in step else []
    if len(stops) > 1:
        to(*stops[0]); time.sleep(.2); button(1); time.sleep(.1)
        for a, b in zip(stops, stops[1:]):
            glide(a, b); time.sleep(.25)
        button(0); time.sleep(.25)
    elif stops: to(*stops[0])
    elif step == "click": button(1); button(0); time.sleep(.1)
    elif step == "right": button(1, 0x111); button(0, 0x111); time.sleep(.1)
    print("done", step, flush=True)
