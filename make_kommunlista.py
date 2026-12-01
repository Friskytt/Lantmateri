# Matchar manifestets kommuner (län-koder) mot OSM-gränsernas namn -> "id|OSM-namn|Visningsnamn" per rad.
#   python3 make_kommunlista.py <manifest.json> <osm_namn.txt> <länkod>... > lista.txt
# osm_namn.txt = en rad per OSM-relation (name), t.ex. från ogrinfo.
import json, sys

manifest, namnfil, lan = sys.argv[1], sys.argv[2], sys.argv[3:]
osm = [l.strip() for l in open(namnfil, encoding="utf-8") if l.strip()]
m = json.load(open(manifest, encoding="utf-8"))
fel = 0
for kod in lan:
    for L in m["lan"]:
        if L["id"] != kod:
            continue
        for k in L["kommuner"]:
            nm = k["name"]
            hit = [o for o in osm if o in (nm + " kommun", nm + "s kommun", nm + " stad", nm + "s Stad")
                   or (nm == "Falun" and o == "Falu kommun")]
            if len(hit) != 1:
                print(f"SAKNAS/TVETYDIG: {k['id']} {nm} -> {hit}", file=sys.stderr); fel += 1
                continue
            print(f"{k['id']}|{hit[0]}|{nm}")
sys.exit(1 if fel else 0)
