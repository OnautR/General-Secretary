"""Builds the map assets from the source images in art/map/source/.
  gdr_map.png            – the GDR map (Bezirk + Kreis borders), shown when zoomed in
  gdr_bezirke_mask.png   – every land pixel carries its Bezirk index in the red channel (for colouring + clicking)
  europe_map.png         – overview map, shown when zoomed out
  europe_countries_mask.png – red channel = country index (COUNTRIES) on the overview map, for hover + click
  map_layout.json        – Bezirk indices, label positions, lon/lat → pixel transform, Europe placement
Run from the project folder:  python3 tools/generate_map_assets.py   (only the country mask: … countries)
"""
import json
import numpy as np
from PIL import Image
from scipy import ndimage

SRC_GDR = "art/map/source/gdr_bezirke_source.webp"
SRC_EUROPE = "art/map/source/europe_source.png"
WORLD_SCALE = 2.0                    # world pixels per GDR map pixel

SEEDS = {"ROS": (475, 184), "SCH": (346, 355), "NBG": (636, 337), "POT": (559, 612), "FFO": (777, 609),
         "BER": (682, 634), "MAG": (324, 681), "HAL": (376, 908), "COT": (751, 870), "LEI": (528, 981),
         "DRE": (779, 1034), "KMS": (545, 1152), "ERF": (175, 1018), "GER": (355, 1141), "SUH": (147, 1177)}
EXTRA = {"ROS": [(643, 83), (748, 215)]}          # Rügen, Usedom
LON_WEST, LON_EAST, LAT_NORTH, LAT_SOUTH = 9.87, 15.04, 54.68, 50.17
EUROPE_GDR_BOX = (1275, 88, 1705, 690)
# label position overrides (source pixels): Brandenburg wraps around Berlin, so its centroid lies in West Berlin
LABEL_OVERRIDE = {"BRB": (560, 505)}


# clickable countries on the Europe map: index → (id, seed points in europe_map pixels, reference colour)
COUNTRIES = {1: ("FRG", [(1100, 400), (1000, 700), (1200, 850), (1150, 300), (1050, 560)], (110, 140, 200))}
COUNTRY_TOLERANCE = 22


FRAME_PAD = 24                                     # shadow texture padding (GDR map pixels)
SEA_HEX = "#c8d6e0"


def make_country_mask(e):
    """Country index per pixel of the Europe map: pixels near the country's colour that are connected to its
    seeds (borders between its states bridged, printed names filled in)."""
    idx = np.zeros(e.shape[:2], dtype=np.uint8)
    for i, (cid, seeds, col) in COUNTRIES.items():
        near = np.abs(e - np.array(col, dtype=float)).max(axis=2) <= COUNTRY_TOLERANCE
        near = ndimage.binary_closing(near, iterations=3)
        lab, _ = ndimage.label(near)
        keep = np.isin(lab, [lab[y, x] for (x, y) in seeds if lab[y, x] > 0])
        keep = ndimage.binary_fill_holes(keep)
        keep = ndimage.binary_dilation(keep, iterations=2) & ~(idx > 0)
        idx[keep] = i
    out = np.zeros((*idx.shape, 4), dtype=np.uint8)
    out[:, :, 0] = idx
    out[:, :, 3] = np.where(idx > 0, 255, 0)
    Image.fromarray(out, "RGBA").save("art/map/europe_countries_mask.png")
    return {str(i): c[0] for i, c in COUNTRIES.items()}


def make_muted_europe(e):
    """Natural-looking version of the Europe map for the zoomed-in view: land in paper tones
    (slightly cooler in the West, warmer in the East), soft blue sea, borders and labels kept."""
    r, g, b = e[:, :, 0], e[:, :, 1], e[:, :, 2]
    mx, mn = e.max(axis=2), e.min(axis=2)
    lum = e.mean(axis=2)
    sat = (mx - mn) / np.maximum(mx, 1)
    sea = (sat < 0.08) & (lum > 215) & (b - r >= 3)
    local = ndimage.gaussian_filter(lum, 10)
    dark = (lum < 75) | ((lum < 135) & (sat < 0.3)) | (lum < 0.78 * local)   # labels (dark text, also on coloured land)
    line = (sat < 0.12) & (lum >= 110) & (lum < 200)   # borders, rivers
    west = (b > r + 25)
    east = (r > b + 25)
    m = (~dark & ~line & ~sea).astype(float)           # local land average without text/lines -> relief only
    base = ndimage.gaussian_filter(lum * m, 18) / np.maximum(ndimage.gaussian_filter(m, 18), 1e-3)
    shade = np.clip(lum / np.maximum(base, 1), 0.86, 1.08)[..., None]
    out = np.zeros_like(e)
    paper_w = np.array([226, 222, 206]); paper_e = np.array([234, 223, 200]); paper_n = np.array([230, 226, 212])
    out[:] = paper_n * shade
    out[west] = (paper_w * shade)[west]
    out[east] = (paper_e * shade)[east]
    seac = np.array([200, 214, 224])
    out[sea] = seac * np.clip(lum[sea] / 235.0, 0.9, 1.05)[..., None]
    out[line] = [138, 128, 112]
    # remove the printed country names (the game draws its own labels): fill text pixels from neighbours
    txt = ndimage.binary_dilation(dark, iterations=7)          # letters + their light halo
    _, (iy, ix) = ndimage.distance_transform_edt(txt, return_indices=True)
    filled = out[iy, ix]
    soft = ndimage.gaussian_filter(filled, sigma=(7, 7, 0))
    out = np.where(txt[..., None], soft, out)
    out = ndimage.uniform_filter(out, size=(3, 3, 1))
    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8))


def make_gdr_frame(land):
    """Drop shadow + West Berlin fill (below the GDR map) and a clean outline (above it)."""
    H, W = land.shape
    pad = FRAME_PAD
    big = np.zeros((H + 2 * pad, W + 2 * pad), bool); big[pad:pad + H, pad:pad + W] = land
    shadow = ndimage.gaussian_filter(ndimage.binary_dilation(big, iterations=4).astype(float), 7) * 0.55
    rgba = np.zeros((*big.shape, 4), np.uint8)
    rgba[:, :, :3] = [30, 26, 22]; rgba[:, :, 3] = (np.clip(shadow, 0, 1) * 255).astype(np.uint8)
    holes = ndimage.binary_fill_holes(land) & ~land
    lab, n = ndimage.label(holes)
    wb = None
    if n:
        sizes = ndimage.sum(holes, lab, range(1, n + 1))
        berlin = lab == (np.argmax(sizes) + 1)
        yy, xx = np.where(berlin)
        wb = [round(float(xx.mean()), 1), round(float(yy.mean()), 1)]
        bb = np.zeros_like(big); bb[pad:pad + H, pad:pad + W] = berlin
        rgba[bb] = [214, 208, 194, 255]
    Image.fromarray(rgba, "RGBA").save("art/map/gdr_shadow.png")
    edge = land ^ ndimage.binary_erosion(land, iterations=2)
    edge = ndimage.gaussian_filter(edge.astype(float), 0.6)
    line = np.zeros((H, W, 4), np.uint8); line[:, :, :3] = [52, 42, 34]
    line[:, :, 3] = (np.clip(edge * 1.6, 0, 1) * 235).astype(np.uint8)
    Image.fromarray(line, "RGBA").save("art/map/gdr_border.png")
    return wb


def main():
    img = Image.open(SRC_GDR).convert("RGBA")
    a = np.array(img).astype(int)
    land = a[:, :, 3] > 128
    lum = a[:, :, :3].mean(axis=2)
    border = land & (lum < 110)
    lab, n = ndimage.label(land & ~border)
    order = list(SEEDS.keys())
    ys_l, xs_l = np.where(lab > 0)
    idx = np.zeros(lab.shape, dtype=np.uint8)
    for i, bz in enumerate(order, start=1):
        for (x, y) in [SEEDS[bz]] + EXTRA.get(bz, []):
            k = np.argmin((xs_l - x) ** 2 + (ys_l - y) ** 2)
            idx[lab == lab[ys_l[k], xs_l[k]]] = i
    _, (iy, ix) = ndimage.distance_transform_edt(idx == 0, return_indices=True)
    filled = idx[iy, ix]
    filled[~land] = 0
    mask = np.zeros((*filled.shape, 4), dtype=np.uint8)
    mask[:, :, 0] = filled
    mask[:, :, 3] = np.where(land, 255, 0)
    Image.fromarray(mask, "RGBA").save("art/map/gdr_bezirke_mask.png")
    img.save("art/map/gdr_map.png")

    ys, xs = np.where(land)
    x0, x1, y0, y1 = xs.min(), xs.max(), ys.min(), ys.max()
    b = (LON_EAST - LON_WEST) / (x1 - x0); a_ = LON_WEST - x0 * b
    d = (LAT_NORTH - LAT_SOUTH) / (y1 - y0); c = LAT_NORTH + y0 * d
    centroids = {}
    for i, bz in enumerate(order, start=1):
        yy, xx = np.where(filled == i)
        centroids[bz] = [round(float(xx.mean()), 1), round(float(yy.mean()), 1)]
    regions = json.load(open("data/regions.json"))
    region_labels = {}
    for r in regions["regions"]:
        sel = np.isin(filled, [order.index(bz) + 1 for bz in r["bezirke"]])
        yy, xx = np.where(sel)
        region_labels[r["id"]] = [round(float(xx.mean()), 1), round(float(yy.mean()), 1)]
        if r["id"] in LABEL_OVERRIDE:
            region_labels[r["id"]] = list(LABEL_OVERRIDE[r["id"]])

    eu = Image.open(SRC_EUROPE).convert("RGB")
    eu.save("art/map/europe_map.png")
    make_muted_europe(np.array(eu).astype(float)).save("art/map/europe_muted.png")
    countries = make_country_mask(np.array(eu).astype(float))
    wb = make_gdr_frame(land)
    ex0, ey0, ex1, ey1 = EUROPE_GDR_BOX
    s = ((x1 - x0) * WORLD_SCALE / (ex1 - ex0) + (y1 - y0) * WORLD_SCALE / (ey1 - ey0)) / 2.0
    pos = [x0 * WORLD_SCALE - ex0 * s, y0 * WORLD_SCALE - ey0 * s]
    layout = {
        "_note": "Generated by tools/generate_map_assets.py. Pixel values refer to the GDR map image; world = pixel × world_scale.",
        "world_scale": WORLD_SCALE, "gdr_size": [img.width, img.height],
        "bezirk_index": {str(i): bz for i, bz in enumerate(order, start=1)},
        "bezirk_centroids_px": centroids, "region_labels_px": region_labels,
        "geo": {"lon_a": a_, "lon_b": b, "lat_c": c, "lat_d": d,
                "note": "x = (lon - lon_a) / lon_b ; y = (lat_c - lat) / lat_d"},
        "europe": {"size": [eu.width, eu.height], "scale": round(s, 4), "position": [round(float(pos[0]), 1), round(float(pos[1]), 1)]},
        # crossfade above the camera's minimum zoom (~0.21 at 16:9, where the view fills the Europe map)
        "zoom": {"europe_below": 0.23, "gdr_above": 0.29},
        "country_index": countries,
        "frame_pad_px": FRAME_PAD, "west_berlin_px": wb,
        "sea_color": SEA_HEX, "sea_color_political": "#e9ebef", "muted_alpha": 0.92,
        "neighbour_labels": [["FEDERAL REPUBLIC OF GERMANY", [9.55, 52.55]], ["POLAND", [15.75, 52.6]],
                             ["CZECHOSLOVAKIA", [13.9, 50.12]], ["BALTIC SEA", [12.6, 54.85]], ["DENMARK", [11.7, 55.25]]],
    }
    json.dump(layout, open("art/map/map_layout.json", "w"), indent=1)
    print("Bezirke", len(order), "| europe scale", round(s, 3), "pos", layout["europe"]["position"])


if __name__ == "__main__":
    import sys
    if sys.argv[1:] == ["countries"]:
        lay = json.load(open("art/map/map_layout.json"))
        lay["country_index"] = make_country_mask(np.array(Image.open("art/map/europe_map.png").convert("RGB")).astype(float))
        json.dump(lay, open("art/map/map_layout.json", "w"), indent=1)
    else:
        main()
