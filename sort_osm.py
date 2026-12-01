# Sorterar en Overpass-XML (relationer först, "out skel qt") till OSM-standardordning
# noder -> vägar -> relationer, stigande id, dubbletter bort. Krävs av GDAL:s OSM-drivrutin.
#   python3 -I sort_osm.py in.osm ut.osm
import sys
import xml.etree.ElementTree as ET

root = ET.parse(sys.argv[1]).getroot()
grupper = {"node": {}, "way": {}, "relation": {}}
for el in root:
    if el.tag in grupper:
        grupper[el.tag].setdefault(int(el.get("id")), el)
ut = ET.Element("osm", version="0.6", generator="sort_osm.py")
for tag in ("node", "way", "relation"):
    for i in sorted(grupper[tag]):
        ut.append(grupper[tag][i])
ET.ElementTree(ut).write(sys.argv[2], encoding="UTF-8", xml_declaration=True)
print({t: len(g) for t, g in grupper.items()})
