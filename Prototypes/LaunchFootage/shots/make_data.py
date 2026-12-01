"""Writes capture/data.js (the footage page with aim markers) and patches index.html so the
renderer waits for the footage frame to decode before each snapshot. Run after frames/ exists."""
import json, os

P = os.path.dirname(os.path.abspath(__file__))
N = len([f for f in os.listdir(f"{P}/frames") if f.endswith(".jpg")])

# Screen points (y down) of things in the footage; the page is 1707 px for 1710 pt
k = 1707 / 1710
marks = {"cursor": (825, 615), "toast": (855, 40), "click": (975, 52), "term": (795, 595),
         "left": (180, 900), "right": (1530, 900), "center": (855, 556)}
html = '<div class="footage"><img data-k="frame" src="frames/f0001.jpg">' + "".join(
    f'<i class="mark" id="m-{n}" style="left:{round(x * k)}px;top:{round(y * k)}px"></i>' for n, (x, y) in marks.items()) + "</div>"
os.makedirs(f"{P}/capture", exist_ok=True)
with open(f"{P}/capture/data.js", "w") as f:
    f.write("window.CAPTURE = " + json.dumps({"root": {"html_class": ""}, "desk": html}) + f";\nwindow.NFRAMES = {N};\n")

s = open(f"{P}/index.html").read()
a = '<script src="kit/run.js"></script>'
if "imgsReady" not in s:
    s = s.replace(a, a + """
<script>
// Footage frames are images: wait until every layer's copy has decoded before the renderer snaps.
const imgsReady = () => Promise.all([...document.querySelectorAll('img[data-k="frame"]')].map((i) => i.decode().catch(() => {})));
const baseFrameAt = window.frameAt, baseStillAt = window.stillAt;
window.frameAt = async (t) => { baseFrameAt(t); await imgsReady(); };
window.stillAt = async (n) => { baseStillAt(n); await imgsReady(); };
</script>""")
    open(f"{P}/index.html", "w").write(s)
print("frames", N)
