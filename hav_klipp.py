#!/usr/bin/env python3
"""Tar bort öppet hav ur en kommuns klipp-polygon.

OSM:s kommungräns går ut till territorialgränsen, så kustkommunerna fick en stor havsyta (Topografi 10 'Hav')
långt ut i havet. Här dras det hav bort som ligger mer än <meter> från land: havet (alla 'Hav'-ytor runt
kommunen, sammanslagna) krymps med <meter> och tas bort ur klipp-polygonen. Öar är hål i havsytan – de växer
med samma avstånd och blir kvar med en ring vatten runt sig (t.ex. Utklippan, Hanö). Sjöar påverkas inte.

    hav_klipp.py <clip.gpkg> <mark_sverige.gpkg> [meter=1000]

clip.gpkg (lager 'clip', EPSG:3006, en polygon) skrivs över. Ingen havsyta i närheten → ingen ändring.
"""
import os, resource, sys, time
from osgeo import ogr, osr

ogr.UseExceptions()
T0 = time.time()


def steg(s):
    """Lägesrapport till stderr med HAVDEBUG=1 (tid + största minne)."""
    if os.environ.get('HAVDEBUG'):
        print(f'    [{time.time()-T0:6.1f}s {resource.getrusage(resource.RUSAGE_SELF).ru_maxrss/1e6:5.1f} GB] {s}',
              file=sys.stderr, flush=True)
clip_path, mark_path = sys.argv[1], sys.argv[2]
m = float(sys.argv[3]) if len(sys.argv) > 3 else 1000.0

ds = ogr.Open(clip_path, 1)
lyr = ds.GetLayerByName('clip')
feat = lyr.GetNextFeature()
clip = feat.GetGeometryRef().Clone()
xmin, xmax, ymin, ymax = clip.GetEnvelope()

# Havet runt kommunen, utskuret med marginal (2 × m) så att rutans kanter inte krymper in i kommunen.
pad = 2 * m
rect = ogr.CreateGeometryFromWkt(
    f'POLYGON(({xmin-pad} {ymin-pad},{xmax+pad} {ymin-pad},{xmax+pad} {ymax+pad},{xmin-pad} {ymax+pad},{xmin-pad} {ymin-pad}))')
mark = ogr.Open(mark_path)
ml = mark.GetLayerByName('mark')
ml.SetAttributeFilter("objekttyp = 'Hav'")


def box(x0, y0, x1, y1):
    return ogr.CreateGeometryFromWkt(f'POLYGON(({x0} {y0},{x1} {y0},{x1} {y1},{x0} {y1},{x0} {y0}))')


def polys_of(g):
    if g is None or g.IsEmpty():
        return []
    if g.GetGeometryType() in (ogr.wkbPolygon, ogr.wkbPolygon25D):
        return [g.Clone()]
    # Clone: delgeometrin pekar in i föräldern, som ofta är ett temporärt resultat → segfault när den frigörs.
    return [p for i in range(g.GetGeometryCount())
            for p in polys_of(g.GetGeometryRef(i))]


# Havet krymps ruta för ruta (CELL m i sida) i stället för allt på en gång: en hel skärgård (Norrtälje,
# Stockholm) som en enda polygon med tusentals ö-hål tog över 20 GB minne. Krympningen är lokal – resultatet
# inne i en ruta beror bara på havet inom m därifrån – så varje ruta räknas på havet i rutan + 2 m marginal
# och klipps sedan tillbaka till rutan. Kustlinjen förenklas 5 m (osynligt vid 1 km krympning).
CELL = 10000.0
far_parts = ogr.Geometry(ogr.wkbMultiPolygon)
seen = set()
y = ymin - pad
while y < ymax + pad:
    x = xmin - pad
    while x < xmax + pad:
        cell = box(x, y, x + CELL, y + CELL).Intersection(rect)
        big = box(x - pad, y - pad, x + CELL + pad, y + CELL + pad)
        ml.SetSpatialFilter(big)
        parts = ogr.Geometry(ogr.wkbMultiPolygon)
        for f in ml:
            seen.add(f.GetFID())
            for p in polys_of(f.GetGeometryRef().Intersection(big)):
                parts.AddGeometry(p.SimplifyPreserveTopology(5))
        steg(f'ruta {x:.0f},{y:.0f}: {parts.GetGeometryCount()} havsdelar')
        if parts.GetGeometryCount():
            fc = parts.UnionCascaded().Buffer(-m, 8)
            for p in polys_of(fc.Intersection(cell) if fc is not None else None):
                far_parts.AddGeometry(p)
        x += CELL
    y += CELL
n = len(seen)
if n == 0:
    print('  havklipp: inget hav i närheten – oförändrad')
    sys.exit(0)

steg(f'rutor klara, {far_parts.GetGeometryCount()} delar öppet hav')
far = far_parts.UnionCascaded() if far_parts.GetGeometryCount() else None   # hav mer än m från land och öar
steg('öppet hav sammanslaget')
if far is None or far.IsEmpty():
    print('  havklipp: inget öppet hav längre än %.0f m från land – oförändrad' % m)
    sys.exit(0)
new = clip.Difference(far)
steg('differens klar')
# Smulor (havsrester mindre än en hektar) tas bort, och hål fylls igen: öppet vatten som är helt inneslutet
# av öar (t.ex. fjärdar i Karlskronas skärgård) ska visas som hav, inte som ett tomt hål i kartan.
polys = [new] if new.GetGeometryType() in (ogr.wkbPolygon, ogr.wkbPolygon25D) else \
        [new.GetGeometryRef(i) for i in range(new.GetGeometryCount())]
# Delar utan land tas också bort (havsrester vid territorialgränsen där Lantmäteriets havsyta tar slut).
ml.SetSpatialFilter(None)
ml.SetAttributeFilter("objekttyp <> 'Hav'")
def has_land(p):
    ml.SetSpatialFilter(p)
    for f in ml:
        if f.GetGeometryRef().Intersects(p):
            return True
    return False
keep = ogr.Geometry(ogr.wkbMultiPolygon)
dropped = 0
for p in polys:
    if p.GetGeometryType() not in (ogr.wkbPolygon, ogr.wkbPolygon25D) or p.GetArea() < 10000:
        continue
    outer = ogr.Geometry(ogr.wkbPolygon)
    outer.AddGeometry(p.GetGeometryRef(0))
    if len(polys) > 1 and not has_land(outer):
        dropped += 1
        continue
    keep.AddGeometry(outer)
steg(f'landkontroll klar ({len(polys)} delar)')
if dropped:
    print('  havklipp: %d del(ar) utan land borttagna' % dropped)
new = keep.UnionCascaded()
before, after = clip.GetArea(), new.GetArea()
feat.SetGeometry(new)
lyr.SetFeature(feat)
ds = None
print('  havklipp: %d havsytor, klipp-ytan %.0f → %.0f km² (−%.0f %%)' % (n, before / 1e6, after / 1e6, 100 * (1 - after / before)))
