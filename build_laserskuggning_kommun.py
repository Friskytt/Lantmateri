# Skarp terrängskuggning (0,5 m) direkt ur Lantmäteriets laserpunktmoln (Laserdata Nedladdning, skog) per kommun
#   -> <id>_skuggning_laser.pmtiles + "skuggningLaser" i <id>.json
#
#   ~/laser_venv/bin/python -I build_laserskuggning_kommun.py plan  <id> "<OSM-namn>"
#   ~/laser_venv/bin/python -I build_laserskuggning_kommun.py build <id> "<OSM-namn>" [--om]
#
# Miljön (en gång):  python3 -m venv --system-site-packages ~/laser_venv && ~/laser_venv/bin/pip install "laspy[lazrs]" "numpy<2"
#   (numpy 2 går inte ihop med systemets GDAL-bindningar)
#
# Skillnad mot build_skuggning_kommun.py (markhöjdmodellen, 1 m): här räknas markytan fram själv ur punktmolnets
# markpunkter (klass 2, samt vatten klass 9): medelhöjd per 0,5 m-cell, tomma celler fylls från grannarna. Vägar, diken och kanter blir skarpare,
# men skogsmark blir kantigare (1–2 markpunkter per m², resten är utfyllnad). Därför finns båda som val i programmen.
#
# Så görs den:
#  - Punktmolnsrutorna (2,5 × 2,5 km, copc.laz) som rör kommungränsen + 1 km; finns flera skanningar tas den senaste.
#  - Varje ruta laddas ner, markpunkterna sparas (cm, heltal) och laz-filen tas bort (25 GB per kommun annars).
#  - Varje ruta rutas med punkter från grannrutornas kanter (20 m), så att det inte blir skarvar.
#  - gdaldem hillshade -multidirectional, höjd ×2, rutor till z18, WEBP, klippt efter kommungränsen.
import json, os, re, shutil, subprocess, sys, time, urllib.request
from concurrent.futures import ProcessPoolExecutor, ThreadPoolExecutor
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))   # -I tar bort skriptmappen ur sökvägen
import numpy as np
import build_orto_kommun as o
from osgeo import gdal, ogr

STAC = "https://api.lantmateriet.se/stac-hojd/v1/search"
Z = 18
ZFAKTOR = "2"
RES = 0.5
KANT = 20.0      # m från grannrutorna
RUTA = 2500.0
ARBETARE = 6     # nedladdning + markpunkter
RUTARE = 6       # rutning: under 1 GB per arbetare
FYLL = 100       # celler (50 m) som en lucka fylls över; större luckor blir genomskinliga
NYCKEL = "skuggningLaser"

def laser_items(kid, clipg):
    cache = f"/mnt/f/SPARA/Kartprogram/stac_laser_{kid}.json"
    if os.path.exists(cache):
        return json.load(open(cache))
    e = clipg.Clone(); e.Transform(o.TILL_WGS); minx, maxx, miny, maxy = e.GetEnvelope()
    basta, url = {}, f"{STAC}?collections=dsm-skoglig-copc&bbox={minx:.4f},{miny:.4f},{maxx:.4f},{maxy:.4f}&limit=1000"
    while url:
        with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "BygdeinventeringKartbygge/1.0"}), timeout=120) as r:
            d = json.load(r)
        for it in d.get("features", []):
            a = it.get("assets", {}).get("data", {})
            bb = a.get("proj:bbox") or it.get("properties", {}).get("proj:bbox")
            if not a.get("href") or not bb:
                continue
            g = ogr.CreateGeometryFromJson(json.dumps(it["geometry"])); g.Transform(o.TILL_TM)
            if not g.Intersects(clipg):
                continue
            k = f"{int(bb[0])}_{int(bb[1])}"
            dt = it["properties"].get("datetime") or ""
            if k not in basta or dt > basta[k]["dt"]:      # senaste skanningen vinner
                basta[k] = {"k": k, "x": bb[0], "y": bb[1], "h": a["href"], "dt": dt, "bytes": a.get("file:size", 0)}
        url = next((l["href"] for l in d.get("links", []) if l.get("rel") == "next"), None)
    items = sorted(basta.values(), key=lambda i: i["k"])
    json.dump(items, open(cache, "w"))
    return items

def hamta_mark(arg):
    """Laddar ner en ruta och sparar markpunkterna (x, y, z i cm som int32). Returnerar nyckeln eller None."""
    it, W = arg
    ut = f"{W}/mark/{it['k']}.npy"
    if os.path.exists(ut):
        return it["k"]
    import laspy
    fn = f"{W}/laz/{it['k']}.laz"
    for forsok in range(4):
        hdr = fn + ".hdr"
        r = subprocess.run(["curl", "-sfL", "--netrc-file", o.NETRC, "--retry", "3", "-D", hdr, "-o", fn, it["h"]], capture_output=True)
        if r.returncode == 0:
            lens = re.findall(r"(?im)^content-length:\s*(\d+)", open(hdr, errors="ignore").read())
            if not lens or int(lens[-1]) == os.path.getsize(fn):
                try:
                    las = laspy.read(fn)
                    c = np.asarray(las.classification)
                    m = (c == 2) | (c == 9)
                    p = np.empty((int(m.sum()), 3), np.int32)
                    p[:, 0] = np.round((np.asarray(las.x[m]) - it["x"]) * 100)
                    p[:, 1] = np.round((np.asarray(las.y[m]) - it["y"]) * 100)
                    p[:, 2] = np.round(np.asarray(las.z[m]) * 100)
                    np.save(ut + ".tmp.npy", p); os.replace(ut + ".tmp.npy", ut)
                    for f in (fn, hdr):
                        if os.path.exists(f): os.remove(f)
                    return it["k"]
                except Exception as ex:
                    print(f"  {it['k']}: läsfel {ex}", flush=True)
        time.sleep(5 * (forsok + 1))
    return None

def punkter(W, it):
    p = np.load(f"{W}/mark/{it['k']}.npy")
    return p[:, 0] / 100.0 + it["x"], p[:, 1] / 100.0 + it["y"], p[:, 2] / 100.0

def ruta_tif(arg):
    """Markpunkter -> 0,5 m rutnät för en ruta: medelhöjd per cell, tomma celler fylls från grannarna (gdal FillNodata).
    Rutan räknas med 20 m kant (grannrutornas punkter) så att det inte blir skarvar. Triangelnät (scipy) gav samma
    bild men tog över tio minuter och flera GB per ruta – det här tar några sekunder."""
    it, W, grannar = arg
    ut = f"{W}/tif/{it['k']}.tif"
    if os.path.exists(ut):
        return ut
    x0, y0 = it["x"], it["y"]
    k = int(KANT / RES); n = int(RUTA / RES); N = n + 2 * k
    gx0, gy1 = x0 - KANT, y0 + RUTA + KANT
    s = np.zeros(N * N, np.float64); c = np.zeros(N * N, np.int64)
    for g in [it] + grannar:
        x, y, z = punkter(W, g)
        m = (x >= gx0) & (x < gx0 + N * RES) & (y > gy1 - N * RES) & (y <= gy1)
        idx = ((gy1 - y[m]) / RES).astype(np.int64).clip(0, N - 1) * N + ((x[m] - gx0) / RES).astype(np.int64).clip(0, N - 1)
        s += np.bincount(idx, weights=z[m], minlength=N * N); c += np.bincount(idx, minlength=N * N)
        del x, y, z, m, idx
    Z = np.where(c > 0, s / np.maximum(c, 1), -9999).astype(np.float32)
    del s, c
    mem = gdal.GetDriverByName("MEM").Create("", N, N, 1, gdal.GDT_Float32)
    mem.SetGeoTransform((gx0, RES, 0, gy1, 0, -RES)); mem.SetProjection(o.tm.ExportToWkt())
    b = mem.GetRasterBand(1); b.SetNoDataValue(-9999)
    b.WriteRaster(0, 0, N, N, Z.tobytes(), N, N, gdal.GDT_Float32)   # inte WriteArray: gdal_array tål inte numpy 2
    del Z
    gdal.FillNodata(b, None, FYLL, 0)
    gdal.Translate(ut + ".tmp.tif", mem, srcWin=[k, k, n, n], creationOptions=["COMPRESS=DEFLATE", "PREDICTOR=3", "TILED=YES"])
    mem = None
    os.replace(ut + ".tmp.tif", ut)
    return ut

def publicera(kid, namn, fil, datum):
    os.makedirs(o.ORTO_WEB, exist_ok=True)
    dst = f"{o.ORTO_WEB}/{os.path.basename(fil)}"
    shutil.copyfile(fil, dst + ".tmp"); os.replace(dst + ".tmp", dst)
    p = f"{o.WEB}/{kid}.json"
    d = json.load(open(p, encoding="utf-8")) if os.path.exists(p) else {"id": kid, "name": namn}
    d[NYCKEL] = {"name": "Terrängskuggning skarp (laserdata 0,5 m)", "url": f"{o.URL}/{os.path.basename(fil)}", "bytes": os.path.getsize(dst),
                 "date": datum, "maxzoom": Z, "attribution": "Laserdata Skog © Lantmäteriet"}
    with open(p + ".tmp", "w", encoding="utf-8") as f:
        json.dump(d, f, ensure_ascii=False, indent=2)
    os.replace(p + ".tmp", p)
    from build_skuggning_kommun import manifest_lager
    manifest_lager(kid, "skuggning_laser", "Terrängskuggning skarp (0,5 m)", d[NYCKEL]["url"], d[NYCKEL]["bytes"], Z, d[NYCKEL]["attribution"])

def main():
    a = sys.argv[1:]
    lage, kid, osmnamn = a[:3]
    clip_path, clipg = o.klipp(kid, osmnamn)
    items = laser_items(kid, clipg)
    p = f"{o.WEB}/{kid}.json"
    d = json.load(open(p, encoding="utf-8")) if os.path.exists(p) else {}
    finns = NYCKEL in d
    namn = d.get("name", osmnamn.replace("s kommun", "").replace(" kommun", ""))
    gb = sum(i["bytes"] for i in items) / 1e9
    o.log(f"{kid}: {len(items)} punktmolnsrutor (2,5 km), {gb:.1f} GB att hämta -> {RES} m, z{Z}  [{'finns' if finns and '--om' not in a else 'BYGGS'}]")
    if lage != "build" or (finns and "--om" not in a):
        return
    W = os.path.expanduser(f"~/orto_work/{kid}_laser")
    for u in ("laz", "mark", "tif"):
        os.makedirs(f"{W}/{u}", exist_ok=True)
    with ProcessPoolExecutor(ARBETARE) as ex:
        res = list(ex.map(hamta_mark, [(it, W) for it in items]))
    fel = sum(1 for r in res if not r)
    o.log(f"{kid}: markpunkter ur {len(items) - fel} rutor, fel={fel}")
    if fel:
        raise SystemExit(f"{fel} rutor kunde inte hämtas – kör om (det som är klart återanvänds)")
    per = {(it["x"], it["y"]): it for it in items}
    jobb = [(it, W, [per[(it["x"] + dx * RUTA, it["y"] + dy * RUTA)] for dx in (-1, 0, 1) for dy in (-1, 0, 1)
                     if (dx or dy) and (it["x"] + dx * RUTA, it["y"] + dy * RUTA) in per]) for it in items]
    with ProcessPoolExecutor(RUTARE) as ex:   # inte max_tasks_per_child: då hängde sig poolen efter första omgången
        tifs = list(ex.map(ruta_tif, jobb))
    o.log(f"{kid}: {len(tifs)} rutor rutade till {RES} m")
    lf = f"{W}/lista.txt"
    open(lf, "w").write("\n".join(tifs))
    o.sh(["gdalbuildvrt", "-q", "-a_srs", "EPSG:3006", "-input_file_list", lf, f"{W}/hojd.vrt"])
    o.log(f"{kid}: terrängskuggning (flera ljusriktningar, höjd ×{ZFAKTOR})")
    o.sh(["gdaldem", "hillshade", "-q", "-multidirectional", "-z", ZFAKTOR, "-compute_edges",
          "-co", "COMPRESS=DEFLATE", "-co", "TILED=YES", "-co", "BIGTIFF=YES", f"{W}/hojd.vrt", f"{W}/skugga.tif"],
         env={**os.environ, "GDAL_CACHEMAX": "2048"})
    o.sh(["gdal_translate", "-q", "-of", "VRT", "-b", "1", "-b", "1", "-b", "1", f"{W}/skugga.tif", f"{W}/skugga_rgb.vrt"])
    res_m = o.RES[Z]
    o.sh(["gdalwarp", "-q", "-overwrite", "-of", "VRT", "-t_srs", "EPSG:3857", "-tr", str(res_m), str(res_m), "-tap", "-r", "bilinear",
          "-srcnodata", "0 0 0", "-dstalpha", "-cutline", clip_path, "-crop_to_cutline", f"{W}/skugga_rgb.vrt", f"{W}/m3857.vrt"])
    xyz = f"{W}/xyz"
    shutil.rmtree(xyz, ignore_errors=True)
    o.log(f"{kid}: gdal2tiles z10-{Z}")
    o.sh(["gdal2tiles.py", "--xyz", "-z", f"10-{Z}", "-r", "average", "--tiledriver=WEBP", "--webp-quality=85",
          "-x", "-w", "none", f"--processes={o.PROC}", f"{W}/m3857.vrt", xyz])
    cds = ogr.Open(clip_path); e = cds.GetLayer().GetExtent()
    lo = o.TILL_WGS.TransformPoint(e[0], e[2]); hi = o.TILL_WGS.TransformPoint(e[1], e[3])
    mbt = f"{W}/skuggning.mbtiles"
    n = o.packa(xyz, mbt, 10, Z, f"{lo[0]:.4f},{lo[1]:.4f},{hi[0]:.4f},{hi[1]:.4f}", f"{kid}_skuggning_laser")
    fil = f"{o.OUT}/{kid}_skuggning_laser.pmtiles"
    o.sh([o.PMT, "convert", mbt, fil + ".tmp"]); os.replace(fil + ".tmp", fil)
    datum = max((i["dt"][:4] for i in items), default="") or time.strftime("%Y")
    publicera(kid, namn, fil, datum)
    o.log(f"{kid} laserskuggning KLAR: {n} rutor, {os.path.getsize(fil)/1e9:.2f} GB – publicerad")
    shutil.rmtree(W, ignore_errors=True)

if __name__ == "__main__":
    main()
