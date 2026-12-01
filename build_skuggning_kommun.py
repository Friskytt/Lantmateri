# Terrängskuggning (Lantmäteriets markhöjdmodell, laserdata 1 m, via STAC) per kommun
#   -> <id>_skuggning.pmtiles + "skuggning" i <id>.json
#
#   python3 -I build_skuggning_kommun.py plan  <id> "<OSM-namn>"
#   python3 -I build_skuggning_kommun.py build <id> "<OSM-namn>" [--om]
#
# Varför: i terrängskuggningen syns husgrunder, stenmurar, odlingsrösen, hålvägar och gamla åkrar under skogen –
# det bästa hjälpmedlet för att hitta försvunna torp. Markhöjdmodellen är öppna data (CC BY 4.0) men hämtas
# med samma inloggning som flygfotona (dl1.lantmateriet.se).
#
# Så görs den:
#  - Höjdrutorna (10 × 10 km, 1 m) som rör kommungränsen + 1 km laddas ner och läggs ihop.
#  - gdaldem hillshade -multidirectional: belysning från flera håll, så att strukturer syns oavsett riktning
#    (en ensam nordvästsol döljer murar som går i solens riktning). Höjden överdrivs 2 ggr – husgrunder är låga.
#  - Rutor till z17 (≈ 0,67 m/px på marken vid 56° N – höjdmodellens 1 m utnyttjas fullt), WEBP, klippt efter
#    kommungränsen med genomskinligt utanför. Samma packning och publicering som flygfotona.
#  - Finns "skuggning" redan i <id>.json byggs den inte om (--om tvingar).
import json, os, shutil, sys, time, urllib.request
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))   # -I tar bort skriptmappen ur sökvägen
import build_orto_kommun as o
from osgeo import ogr

STAC = "https://api.lantmateriet.se/stac-hojd/v1/search"
Z = 17
ZFAKTOR = "2"

def hojd_items(kid, clipg):
    cache = f"/mnt/f/SPARA/Kartprogram/stac_hojd_{kid}.json"
    if os.path.exists(cache):
        return json.load(open(cache))
    e = clipg.Clone(); e.Transform(o.TILL_WGS); minx, maxx, miny, maxy = e.GetEnvelope()
    items, url = [], f"{STAC}?collections=dtm-cog&bbox={minx:.4f},{miny:.4f},{maxx:.4f},{maxy:.4f}&limit=1000"
    while url:
        with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "BygdeinventeringKartbygge/1.0"}), timeout=120) as r:
            d = json.load(r)
        for it in d.get("features", []):
            h = it.get("assets", {}).get("data", {}).get("href", "")
            if not h:
                continue
            g = ogr.CreateGeometryFromJson(json.dumps(it["geometry"])); g.Transform(o.TILL_TM)
            if g.Intersects(clipg):
                items.append({"id": it["id"], "h": h, "p": it.get("properties", {})})
        url = next((l["href"] for l in d.get("links", []) if l.get("rel") == "next"), None)
    json.dump(items, open(cache, "w"))
    return items

def manifest_lager(kid, suffix, namn, url, storlek, maxzoom, attribution):
    """Lägger in/uppdaterar ett överlager i manifest.json – katalogen som mobilen (och datorns äldre karta) läser.
    Där laddas filen ner till enheten och visas som överlager med egen genomskinlighet."""
    p = os.path.dirname(o.WEB) + "/manifest.json"
    m = json.load(open(p, encoding="utf-8"))
    k = next((k for l in m["lan"] for k in l["kommuner"] if k["id"] == kid), None)
    if k is None:
        o.log(f"{kid}: finns inte i manifest.json – mobilen får inte lagret"); return
    mid = f"kommun/{kid}_{suffix}"
    k["maps"] = [x for x in k["maps"] if x["id"] != mid] + [
        {"id": mid, "name": namn, "type": "overlay", "url": url, "bytes": storlek, "maxzoom": maxzoom, "attribution": attribution}]
    bak = p + ".bak_" + time.strftime("%Y%m%d")
    if not os.path.exists(bak):
        shutil.copyfile(p, bak)
    with open(p + ".tmp", "w", encoding="utf-8") as f:
        json.dump(m, f, ensure_ascii=False, indent=1)
    os.replace(p + ".tmp", p)

def publicera(kid, namn, fil, datum):
    os.makedirs(o.ORTO_WEB, exist_ok=True)
    dst = f"{o.ORTO_WEB}/{os.path.basename(fil)}"
    shutil.copyfile(fil, dst + ".tmp"); os.replace(dst + ".tmp", dst)
    p = f"{o.WEB}/{kid}.json"
    d = json.load(open(p, encoding="utf-8")) if os.path.exists(p) else {"id": kid, "name": namn}
    d["skuggning"] = {"name": "Terrängskuggning", "url": f"{o.URL}/{os.path.basename(fil)}", "bytes": os.path.getsize(dst),
                      "date": datum, "maxzoom": Z, "attribution": "Markhöjdmodell © Lantmäteriet (CC BY 4.0)"}
    with open(p + ".tmp", "w", encoding="utf-8") as f:
        json.dump(d, f, ensure_ascii=False, indent=2)
    os.replace(p + ".tmp", p)
    manifest_lager(kid, "skuggning", "Terrängskuggning mjuk (1 m)", d["skuggning"]["url"], d["skuggning"]["bytes"], Z, d["skuggning"]["attribution"])

def main():
    a = sys.argv[1:]
    lage, kid, osmnamn = a[:3]
    clip_path, clipg = o.klipp(kid, osmnamn)
    items = hojd_items(kid, clipg)
    p = f"{o.WEB}/{kid}.json"
    d = json.load(open(p, encoding="utf-8")) if os.path.exists(p) else {}
    finns = "skuggning" in d
    namn = d.get("name", osmnamn.replace("s kommun", "").replace(" kommun", ""))
    o.log(f"{kid}: {len(items)} höjdrutor (10 km, 1 m) -> z{Z}  [{'finns' if finns and '--om' not in a else 'BYGGS'}]")
    if lage != "build" or (finns and "--om" not in a):
        return
    W = os.path.expanduser(f"~/orto_work/{kid}_skuggning")
    os.makedirs(W, exist_ok=True)
    ok, fel = o.ladda_ner(items, f"{W}/tif")
    o.log(f"{kid}: nedladdat ok={len(ok)} fel={fel}")
    if fel > 0.05 * len(items) or not ok:
        raise SystemExit(f"för många misslyckade nedladdningar ({fel})")
    lf = f"{W}/lista.txt"
    open(lf, "w").write("\n".join(fn for _, fn in ok))
    o.sh(["gdalbuildvrt", "-q", "-a_srs", "EPSG:3006", "-input_file_list", lf, f"{W}/hojd.vrt"])
    o.log(f"{kid}: terrängskuggning (flera ljusriktningar, höjd ×{ZFAKTOR})")
    o.sh(["gdaldem", "hillshade", "-q", "-multidirectional", "-z", ZFAKTOR, "-compute_edges",
          "-co", "COMPRESS=DEFLATE", "-co", "TILED=YES", "-co", "BIGTIFF=IF_SAFER", f"{W}/hojd.vrt", f"{W}/skugga.tif"],
         env={**os.environ, "GDAL_CACHEMAX": "2048"})
    o.sh(["gdal_translate", "-q", "-of", "VRT", "-b", "1", "-b", "1", "-b", "1", f"{W}/skugga.tif", f"{W}/skugga_rgb.vrt"])
    res = o.RES[Z]
    o.sh(["gdalwarp", "-q", "-overwrite", "-of", "VRT", "-t_srs", "EPSG:3857", "-tr", str(res), str(res), "-tap", "-r", "bilinear",
          "-srcnodata", "0 0 0", "-dstalpha", "-cutline", clip_path, "-crop_to_cutline", f"{W}/skugga_rgb.vrt", f"{W}/m3857.vrt"])
    xyz = f"{W}/xyz"
    shutil.rmtree(xyz, ignore_errors=True)
    o.log(f"{kid}: gdal2tiles z10-{Z}")
    o.sh(["gdal2tiles.py", "--xyz", "-z", f"10-{Z}", "-r", "average", "--tiledriver=WEBP", "--webp-quality=85",
          "-x", "-w", "none", f"--processes={o.PROC}", f"{W}/m3857.vrt", xyz])
    cds = ogr.Open(clip_path); e = cds.GetLayer().GetExtent()
    lo = o.TILL_WGS.TransformPoint(e[0], e[2]); hi = o.TILL_WGS.TransformPoint(e[1], e[3])
    mbt = f"{W}/skuggning.mbtiles"
    n = o.packa(xyz, mbt, 10, Z, f"{lo[0]:.4f},{lo[1]:.4f},{hi[0]:.4f},{hi[1]:.4f}", f"{kid}_skuggning")
    fil = f"{o.OUT}/{kid}_skuggning.pmtiles"
    o.sh([o.PMT, "convert", mbt, fil + ".tmp"]); os.replace(fil + ".tmp", fil)
    datum = max((str(it["p"].get("datetime") or "")[:4] for it in items), default="") or time.strftime("%Y")
    publicera(kid, namn, fil, datum)
    o.log(f"{kid} skuggning KLAR: {n} rutor, {os.path.getsize(fil)/1e9:.2f} GB – publicerad")
    shutil.rmtree(W, ignore_errors=True)

if __name__ == "__main__":
    main()
