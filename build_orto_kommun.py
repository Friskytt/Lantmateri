# Flygfoto (Lantmäteriets ortofoto via STAC) per kommun och flygår -> <id>_orto_<år>.pmtiles + uppdaterad <id>.json
#
#   python3 -I build_orto_kommun.py plan  <id> "<OSM-namn>" <KnKod> [--min 50]
#   python3 -I build_orto_kommun.py build <id> "<OSM-namn>" <KnKod> [--min 50] [--ar 2024,2022] [--fyll]
#   --fyll: luckår – närmaste år som täcker det ett huvudår saknar byggs som eget (delvis) år, se planera().
#   --om 1956,1975: bygg om år som redan finns (t.ex. gamla filer med svart, ogenomskinlig kant).
#
# Regler (användarens beslut 2026-10-28):
#  - Ett flygår tas med om bilderna täcker minst --min % (standard 50) av kommunens LANDYTA (SCB-polygon).
#    Alla fotoblock/upplösningar samma flygår slås ihop (t.ex. a2+b2 över Karlshamn).
#  - Zoom efter bästa upplösning: 0,16 m -> z19, 0,25 m och 0,5 m -> z18 (0,25 ett steg under native), 1 m -> z17.
#  - Infrarött (_im##.tif / spektraltyp ir) tas aldrig med (falskfärg). rgbi -> band 1-3, pan -> grått i RGB.
#  - Klipps efter kommungränsen (OSM admin_level 7) + 1 km; utanför och i arkivluckor blir genomskinligt,
#    så topokartan syns under (appen lägger topo underst i foto-läget).
#  - År som redan finns i <id>.json byggs inte om (Olofströms befintliga år behålls orörda).
#  - "Sant ortofoto" (samlingen orto-dsm-cog) tas inte med – bara vanliga ortofoton, som i Blekinge.
# Publicerar varje år direkt: pmtiles till webbroten + år i <id>.json (sorterat, nyast först).
import json, os, re, shutil, sqlite3, subprocess, sys, glob, time
from concurrent.futures import ThreadPoolExecutor
from osgeo import ogr, osr
ogr.UseExceptions(); osr.UseExceptions()

LM = "/mnt/c/Users/goran/source/repos/lantmateri"
SHP = f"{LM}/scb_kommun/Kommun_Sweref99TM.shp"
GRANS = f"{LM}/blekinge_kommuner.osm"
NETRC = "/mnt/f/SPARA/Kartprogram/lm_clean.netrc"
OUT = "/mnt/f/SPARA/Kartprogram/tiles"
WEB = "/mnt/c/WinWebb/www/skaneland.nu/tiles/kommun"   # kommunbeskrivningarna (<id>.json)
# Flygfotofilerna läggs på kartdisken E: (sedan 2026-11-04) – webbappen letar där efter C:-mappen (Maps:ExtraRoots).
ORTO_WEB = "/mnt/e/tiles/kommun"
URL = "https://skaneland.nu/tiles/kommun"
STAC = "https://api.lantmateriet.se/stac-bild/v1/search"
PMT = os.path.expanduser("~/pmtiles")
RES = {19: 0.29858214173896974, 18: 0.5971642834779395, 17: 1.194328566955879}  # m/px EPSG:3857
PROC = 14

def log(msg):
    print(f"[{time.strftime('%H:%M:%S')}] {msg}", flush=True)

def sh(cmd, **kw):
    r = subprocess.run(cmd, capture_output=True, text=True, **kw)
    if r.returncode != 0:
        raise RuntimeError(f"{cmd[0]} misslyckades: {r.stderr[-800:]}")
    return r.stdout

wgs = osr.SpatialReference(); wgs.ImportFromEPSG(4326); wgs.SetAxisMappingStrategy(osr.OAMS_TRADITIONAL_GIS_ORDER)
tm = osr.SpatialReference(); tm.ImportFromEPSG(3006); tm.SetAxisMappingStrategy(osr.OAMS_TRADITIONAL_GIS_ORDER)
TILL_TM, TILL_WGS = osr.CoordinateTransformation(wgs, tm), osr.CoordinateTransformation(tm, wgs)

def klipp(kid, osmnamn):
    """Kommungräns + 1 km (EPSG:3006) – samma som topobygget."""
    p = os.path.expanduser(f"~/build_topo/{kid}/clip.gpkg")
    if not os.path.exists(p):
        os.makedirs(os.path.dirname(p), exist_ok=True)
        sh(["ogr2ogr", "-f", "GPKG", p, GRANS, "-nln", "clip", "-a_srs", "EPSG:3006", "-dialect", "sqlite", "-sql",
            f"SELECT ST_Buffer(ST_Transform(geometry,3006),1000) AS geometry FROM multipolygons "
            f"WHERE admin_level='7' AND name='{osmnamn}'"], env={**os.environ, "OSM_USE_CUSTOM_INDEXING": "NO"})
    # Förenklad kopia (25 m) för gdalwarp – OSM-gränsens tusentals hörn gör klippningen ~3× långsammare
    ps = p.replace("clip.gpkg", "clip_orto.gpkg")
    if not os.path.exists(ps):
        sh(["ogr2ogr", "-f", "GPKG", ps, p, "-simplify", "25"])
    ds = ogr.Open(p); lyr = ds.GetLayer(); f = lyr.GetNextFeature()  # håll referenserna (GDAL-livslängd)
    g = f.GetGeometryRef().Clone()
    return ps, g

def land(knkod):
    ds = ogr.Open(SHP)
    for f in ds.GetLayer():
        if f.GetField("KnKod") == knkod:
            return f.GetGeometryRef().Clone()
    raise SystemExit(f"KnKod {knkod} saknas i SCB-filen")

def stac_items(kid, clipg):
    cache = f"/mnt/f/SPARA/Kartprogram/stac_{kid}.json"
    if os.path.exists(cache):
        return json.load(open(cache))
    e = clipg.Clone(); e.Transform(TILL_WGS); minx, maxx, miny, maxy = e.GetEnvelope()
    import urllib.request
    items, url = [], f"{STAC}?bbox={minx:.4f},{miny:.4f},{maxx:.4f},{maxy:.4f}&limit=1000"
    while url:
        with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "BygdeinventeringKartbygge/1.0"}), timeout=120) as r:
            d = json.load(r)
        for it in d.get("features", []):
            if it.get("collection", "").startswith("orto"):
                items.append({"c": it["collection"], "p": it["properties"], "g": it["geometry"],
                              "h": it.get("assets", {}).get("data", {}).get("href", "")})
        url = next((l["href"] for l in d.get("links", []) if l.get("rel") == "next"), None)
    json.dump(items, open(cache, "w"))
    return items

def planera(kid, osmnamn, knkod, minpct, fyllnad=False):
    clip_path, clipg = klipp(kid, osmnamn)
    landg = land(knkod)
    ar = {}
    for it in stac_items(kid, clipg):
        p = it["p"]; st = (p.get("spektraltyp") or "").lower()
        if st in ("ir", "cir") or re.search(r"_im\d\d\.tif$", it["h"]) or not it["h"]:
            continue
        # "Sant ortofoto" (orto-dsm-cog, ny 2026-11-13, 0,25 m på ythöjdmodell) blandas inte med vanliga ortofoton samma år
        if it["c"] == "orto-dsm-cog":
            continue
        g = ogr.CreateGeometryFromJson(json.dumps(it["g"])); g.Transform(TILL_TM)
        if not g.Intersects(clipg):
            continue
        y = str(p.get("flygar") or p.get("datetime", "")[:4])
        ar.setdefault(y, []).append({**it, "geom": g})
    tack = {}
    for y, lst in ar.items():
        u = ogr.Geometry(ogr.wkbMultiPolygon)
        for it in lst:
            g = it["geom"]   # vissa rutor (t.ex. över Kristianstad) är multipolygoner – lägg till delarna
            if ogr.GT_Flatten(g.GetGeometryType()) == ogr.wkbMultiPolygon:
                for i in range(g.GetGeometryCount()): u.AddGeometry(g.GetGeometryRef(i))
            else:
                u.AddGeometry(g)
        tack[y] = u.UnionCascaded().Intersection(landg)
    huvud = {y for y, g in tack.items() if 100 * g.GetArea() / landg.GetArea() >= minpct}
    fyll = set()
    if fyllnad:
        # Luckår (användarens beslut 2026-11-16, Osby): där ett huvudår saknar bild tas närmaste år som täcker
        # luckan med – som ETT EGET år (delvis), aldrig ihopslaget med huvudåret. Närmast först tills ≥ 95 % av luckan.
        for y in huvud:
            lucka = landg.Difference(tack[y])
            if lucka.GetArea() < 0.02 * landg.GetArea():
                continue
            kvar = lucka
            for _, y2 in sorted((abs(int(y2) - int(y)), y2) for y2 in tack if y2 != y):
                if kvar.GetArea() < 0.05 * lucka.GetArea():
                    break
                if tack[y2].Intersection(kvar).GetArea() < 0.05 * lucka.GetArea():
                    continue
                if y2 not in huvud:
                    fyll.add(y2)
                kvar = kvar.Difference(tack[y2])
    plan = []
    for y, lst in sorted(ar.items(), reverse=True):
        if y not in huvud and y not in fyll:
            continue
        pct = 100 * tack[y].GetArea() / landg.GetArea()
        best = min(float(it["p"].get("upplosning") or 1) for it in lst)
        z = 19 if best <= 0.2 else 18 if best <= 0.6 else 17
        # Äldre bilder har bara årtal (datetime = ÅÅÅÅ-01-01) -> visa bara året
        datum = sorted({(it["p"].get("datetime") or "")[:10] for it in lst if it["p"].get("datetime")} - {f"{y}-01-01"}) or [y]
        date = datum[0] if len(datum) == 1 else (f"{datum[0][:7]}/{datum[-1][:7]}" if datum[0][:7] != datum[-1][:7] else datum[0][:7])
        plan.append({"y": y, "pct": round(pct), "z": z, "upl": best, "date": date, "items": lst, "fyll": y in fyll})
    return clip_path, plan

def befintliga(kid):
    p = f"{WEB}/{kid}.json"
    d = json.load(open(p, encoding="utf-8")) if os.path.exists(p) else {}
    return {o["y"] for o in d.get("orto", {}).get("years", [])}

def ladda_ner(items, tifdir):
    os.makedirs(tifdir, exist_ok=True)
    def en(it):
        fn = os.path.join(tifdir, os.path.basename(it["h"]))
        if os.path.exists(fn) and os.path.exists(fn + ".ok"):
            return fn
        for forsok in range(4):
            hdr = fn + ".hdr"
            r = subprocess.run(["curl", "-sfL", "--netrc-file", NETRC, "--retry", "3", "-D", hdr, "-o", fn, it["h"]],
                               capture_output=True)
            if r.returncode == 0:
                lens = re.findall(r"(?im)^content-length:\s*(\d+)", open(hdr, errors="ignore").read())
                if (not lens or int(lens[-1]) == os.path.getsize(fn)) and \
                        subprocess.run(["gdalinfo", fn], capture_output=True).returncode == 0:
                    open(fn + ".ok", "w").close()
                    return fn
            time.sleep(5 * (forsok + 1))
        return None
    with ThreadPoolExecutor(8) as ex:
        res = list(ex.map(en, items))
    return [(it, f) for it, f in zip(items, res) if f], sum(1 for f in res if not f)

def packa(xyz, mbt, minz, maxz, bounds, namn):
    if os.path.exists(mbt): os.remove(mbt)
    c = sqlite3.connect(mbt)
    c.executescript("CREATE TABLE metadata(name text, value text);"
                    "CREATE TABLE tiles(zoom_level integer, tile_column integer, tile_row integer, tile_data blob);"
                    "CREATE UNIQUE INDEX tile_index on tiles(zoom_level, tile_column, tile_row);")
    for k, v in {"name": namn, "type": "overlay", "version": "1.0", "format": "webp", "minzoom": str(minz),
                 "maxzoom": str(maxz), "bounds": bounds, "attribution": "Ortofoto © Lantmäteriet"}.items():
        c.execute("insert into metadata values(?,?)", (k, v))
    n = 0
    for z in range(minz, maxz + 1):
        for xdir in glob.glob(f"{xyz}/{z}/*"):
            x = int(os.path.basename(xdir))
            for yf in glob.glob(f"{xdir}/*.webp"):
                y = int(os.path.splitext(os.path.basename(yf))[0])
                with open(yf, "rb") as f:
                    c.execute("insert into tiles values(?,?,?,?)", (z, x, (1 << z) - 1 - y, f.read()))
                n += 1
        c.commit()
    c.close()
    return n

def publicera(kid, namn, steg, fil):
    os.makedirs(WEB, exist_ok=True); os.makedirs(ORTO_WEB, exist_ok=True)
    dst = f"{ORTO_WEB}/{os.path.basename(fil)}"
    shutil.copyfile(fil, dst + ".tmp"); os.replace(dst + ".tmp", dst)
    p = f"{WEB}/{kid}.json"
    d = json.load(open(p, encoding="utf-8")) if os.path.exists(p) else {"id": kid, "name": namn}
    years = [o for o in d.setdefault("orto", {}).setdefault("years", []) if o["y"] != steg["y"]]
    o = {"y": steg["y"], "date": steg["date"], "url": f"{URL}/{os.path.basename(fil)}", "bytes": os.path.getsize(dst)}
    if steg["pct"] < 90:
        o["partial"] = True
    years.append(o)
    years.sort(key=lambda o: o["y"], reverse=True)
    d["orto"]["years"] = years
    with open(p + ".tmp", "w", encoding="utf-8") as f:
        json.dump(d, f, ensure_ascii=False, indent=2)
    os.replace(p + ".tmp", p)

def bygg(kid, namn, clip_path, steg):
    y, z = steg["y"], steg["z"]
    W = os.path.expanduser(f"~/orto_work/{kid}_{y}")
    os.makedirs(W, exist_ok=True)
    log(f"{kid} {y}: {len(steg['items'])} rutor, {steg['pct']} % täckning, upplösning {steg['upl']} m -> z{z}")
    ok, fel = ladda_ner(steg["items"], f"{W}/tif")
    log(f"{kid} {y}: nedladdat ok={len(ok)} fel={fel}")
    if fel > 0.05 * len(steg["items"]) or not ok:
        raise RuntimeError(f"för många misslyckade nedladdningar ({fel})")
    # En 3-bands-VRT per fil (pan -> grått i RGB, rgbi -> 1-3), grupperat per koordinatsystem.
    per_srs = {}
    for it, fn in ok:
        st = (it["p"].get("spektraltyp") or "").lower()
        band = ["-b", "1", "-b", "1", "-b", "1"] if st == "pan" else ["-b", "1", "-b", "2", "-b", "3"]
        srs = it["p"].get("proj:code") or "EPSG:3006"
        v = fn + ".rgb.vrt"
        sh(["gdal_translate", "-q", "-of", "VRT", *band, "-a_srs", srs, fn, v])
        per_srs.setdefault((st != "pan", srs), []).append(v)
    mosaiker = []
    for (farg, srs), lst in sorted(per_srs.items()):  # pan först, färg sist (färg vinner vid överlapp)
        lf = f"{W}/lista_{int(farg)}_{srs.replace(':', '')}.txt"
        open(lf, "w").write("\n".join(lst))
        m = lf.replace(".txt", ".vrt")
        sh(["gdalbuildvrt", "-q", "-resolution", "highest", "-input_file_list", lf, m])
        mosaiker.append(m)
    m3857 = f"{W}/m3857.vrt"
    resamp = "average" if steg["upl"] < RES[z] * 0.56 else "bilinear"  # 0,56 ≈ cos(56°): mark-m/px på z
    sh(["gdalwarp", "-q", "-overwrite", "-of", "VRT", "-t_srs", "EPSG:3857", "-tr", str(RES[z]), str(RES[z]), "-tap",
        "-r", resamp, "-srcnodata", "0 0 0", "-dstalpha", "-cutline", clip_path, "-crop_to_cutline", *mosaiker, m3857])
    xyz = f"{W}/xyz"
    shutil.rmtree(xyz, ignore_errors=True)
    log(f"{kid} {y}: gdal2tiles z10-{z} ({resamp})")
    sh(["gdal2tiles.py", "--xyz", "-z", f"10-{z}", "-r", "average", "--tiledriver=WEBP", "--webp-quality=90",
        "-x", "-w", "none", f"--processes={PROC}", m3857, xyz])
    cds = ogr.Open(clip_path); e = cds.GetLayer().GetExtent()
    lo = TILL_WGS.TransformPoint(e[0], e[2]); hi = TILL_WGS.TransformPoint(e[1], e[3])
    mbt = f"{W}/orto.mbtiles"
    n = packa(xyz, mbt, 10, z, f"{lo[0]:.4f},{lo[1]:.4f},{hi[0]:.4f},{hi[1]:.4f}", f"{kid}_orto_{y}")
    fil = f"{OUT}/{kid}_orto_{y}.pmtiles"
    sh([PMT, "convert", mbt, fil + ".tmp"]); os.replace(fil + ".tmp", fil)
    publicera(kid, namn, steg, fil)
    log(f"{kid} {y} KLAR: {n} rutor, {os.path.getsize(fil)/1e9:.2f} GB – publicerad")
    shutil.rmtree(W, ignore_errors=True)

def main():
    a = sys.argv[1:]
    lage, kid, osmnamn, knkod = a[:4]
    minpct = float(a[a.index("--min") + 1]) if "--min" in a else 50
    bara = set(a[a.index("--ar") + 1].split(",")) if "--ar" in a else None
    om = set(a[a.index("--om") + 1].split(",")) if "--om" in a else set()
    clip_path, plan = planera(kid, osmnamn, knkod, minpct, "--fyll" in a)
    finns = befintliga(kid) - om
    namn = osmnamn.replace("s kommun", "").replace(" kommun", "")
    namn = json.load(open(f"{WEB}/{kid}.json", encoding="utf-8")).get("name", namn) if os.path.exists(f"{WEB}/{kid}.json") else namn
    for s in plan:
        status = "finns" if s["y"] in finns else ("hoppar" if bara and s["y"] not in bara else "BYGGS")
        log(f"{kid} {s['y']}: {s['pct']:>3} %  {s['upl']} m  z{s['z']}  {len(s['items'])} rutor  {s['date']}  [{status}]"
            + ("  (luckår)" if s["fyll"] else ""))
    if lage != "build":
        return
    fel = []
    for s in plan:
        if s["y"] in finns or (bara and s["y"] not in bara):
            continue
        try:
            bygg(kid, namn, clip_path, s)
        except Exception as ex:
            log(f"!!! {kid} {s['y']} MISSLYCKADES: {ex}"); fel.append(s["y"])
    log(f"=== {kid} KLART, fel: {fel or 'inga'}")

if __name__ == "__main__":
    main()
