import cv2, json, sys
import numpy as np
from PIL import Image, ImageDraw

src, out_dir = sys.argv[1], sys.argv[2]
img = cv2.imread(src, cv2.IMREAD_GRAYSCALE)
up = 4
big = cv2.resize(img, None, fx=up, fy=up, interpolation=cv2.INTER_CUBIC)
_, mask = cv2.threshold(big, 90, 255, cv2.THRESH_BINARY_INV)   # figure = white
contours, hierarchy = cv2.findContours(mask, cv2.RETR_CCOMP, cv2.CHAIN_APPROX_NONE)
hierarchy = hierarchy[0]

polys = []
for i, c in enumerate(contours):
    area = cv2.contourArea(c)
    if area < 40 * up * up:      # drop specks
        continue
    approx = cv2.approxPolyDP(c, 1.2 * up, True)
    is_hole = hierarchy[i][3] != -1
    polys.append({"hole": bool(is_hole), "pts": (approx.reshape(-1, 2) / up).tolist()})

allpts = np.array([p for poly in polys if not poly["hole"] for p in poly["pts"]])
x0, y0 = allpts.min(0); x1, y1 = allpts.max(0)
w, h = x1 - x0, y1 - y0
print("figure bbox", x0, y0, w, h, "polys", len(polys), "holes", sum(p["hole"] for p in polys),
      "points", sum(len(p["pts"]) for p in polys))
# Normalise to a 0..1000 box on the longer side, keeping aspect.
scale = 1000 / max(w, h)
norm = [{"hole": p["hole"], "pts": [[round((x - x0) * scale, 1), round((y - y0) * scale, 1)] for x, y in p["pts"]]} for p in polys]
data = {"width": round(w * scale, 1), "height": round(h * scale, 1), "polys": norm}
json.dump(data, open(f"{out_dir}/milo_figure.json", "w"), separators=(",", ":"))

# Preview: 1024 icon, figure 72% of the height, on #EE8F46.
def render(size, frac, bg):
    ss = 4
    S = size * ss
    im = Image.new("RGB", (S, S), bg)
    d = ImageDraw.Draw(im)
    k = S * frac / data["height"]
    ox = (S - data["width"] * k) / 2
    oy = (S - data["height"] * k) / 2
    for p in sorted(norm, key=lambda p: p["hole"]):
        pts = [(ox + x * k, oy + y * k) for x, y in p["pts"]]
        d.polygon(pts, fill=bg if p["hole"] else (0, 0, 0))
    return im.resize((size, size), Image.LANCZOS)
render(1024, 0.72, (238, 143, 70)).save(f"{out_dir}/preview_icon.png")
# Side-by-side check against the original crop.
orig = Image.open(src).convert("RGB").crop((int(x0) - 40, int(y0) - 40, int(x1) + 40, int(y1) + 40))
orig.save(f"{out_dir}/original_crop.png")
