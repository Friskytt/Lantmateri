#!/usr/bin/env python3
# Slår upp en kommun som kunden skrivit fritt ("Olofström", "olofstroms kommun", "Malmö stad" …) för byggkön.
#   python3 -I kommun_slaa.py "<fritext>"
# Skriver  id|OSM-namn|KnKod|Namn  och avslutar med 0, eller ett felmeddelande på svenska och 1.
# Källor: syd_kommuner.txt + grans/lan_*.txt (id|OSM-namn|Namn) + Blekinge nedan, KnKod ur SCB-filen.
import glob, os, sys, unicodedata
from osgeo import ogr
ogr.UseExceptions()

LM = os.path.dirname(os.path.abspath(__file__))
BLEKINGE = [("karlshamn", "Karlshamns kommun", "Karlshamn"), ("karlskrona", "Karlskrona kommun", "Karlskrona"),
            ("olofstrom", "Olofströms kommun", "Olofström"), ("ronneby", "Ronneby kommun", "Ronneby"),
            ("solvesborg", "Sölvesborgs kommun", "Sölvesborg")]

def fold(s):
    s = unicodedata.normalize("NFKD", s.lower()).encode("ascii", "ignore").decode()
    s = " ".join(s.replace("-", " ").split())
    for suf in (" kommun", " stad", " kommune"):
        if s.endswith(suf):
            s = s[: -len(suf)]
    return s.strip()

def kommuner():
    rader = list(BLEKINGE)
    for f in [f"{LM}/syd_kommuner.txt"] + sorted(glob.glob(f"{LM}/grans/lan_*.txt")):
        for line in open(f, encoding="utf-8"):
            p = line.strip().split("|")
            if len(p) == 3 and p[0]:
                rader.append(tuple(p))
    return {r[0]: r for r in rader}.values()

def knkod(namn):
    ds = ogr.Open(f"{LM}/scb_kommun/Kommun_Sweref99TM.shp")
    for f in ds.GetLayer():
        if fold(f.GetField("KnNamn")) == fold(namn):
            return f.GetField("KnKod")
    return None

def main():
    q = fold(" ".join(sys.argv[1:]))
    if not q:
        sys.exit("Ingen kommun angiven.")
    alla = list(kommuner())
    def nycklar(r):
        kid, osm, namn = r
        o = fold(osm)
        return {kid.replace("_", " "), fold(namn), o, o[:-1] if o.endswith("s") else o}
    hit = [r for r in alla if q in nycklar(r) or (q.endswith("s") and q[:-1] in nycklar(r))]
    if not hit:
        hit = [r for r in alla if any(k.startswith(q) for k in nycklar(r))] if len(q) >= 4 else []
    if len(hit) != 1:
        namn = ", ".join(sorted(r[2] for r in hit)[:8])
        sys.exit(f"Hittar ingen kommun som heter \"{sys.argv[1]}\"." if not hit else f"\"{sys.argv[1]}\" kan vara flera kommuner: {namn}.")
    kid, osm, namn = hit[0]
    kn = knkod(namn)
    if not kn:
        sys.exit(f"{namn} saknas i SCB:s kommunfil (KnKod).")
    if not os.path.exists(os.path.expanduser(f"~/build_topo/{kid}/clip.gpkg")):
        sys.exit(f"{namn} har ingen kommungräns i ~/build_topo/{kid}/clip.gpkg – topokartan måste byggas först.")
    print(f"{kid}|{osm}|{kn}|{namn}")

if __name__ == "__main__":
    main()
