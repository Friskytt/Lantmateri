import sqlite3, os, sys, glob
xyz, out, minz, maxz = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4])
if os.path.exists(out):
    os.remove(out)
c = sqlite3.connect(out)
c.executescript("""
CREATE TABLE metadata(name text, value text);
CREATE TABLE tiles(zoom_level integer, tile_column integer, tile_row integer, tile_data blob);
CREATE UNIQUE INDEX tile_index on tiles(zoom_level, tile_column, tile_row);
""")
bounds = os.environ.get('TILE_BOUNDS', '14.3,55.85,16.1,56.6')
name = os.environ.get('TILE_NAME', 'lantmateri')
meta = {'name':name,'type':'baselayer','version':'1.0',
        'description':'Lantmateriet topografisk','format':'png',
        'minzoom':str(minz),'maxzoom':str(maxz),'bounds':bounds}
for k,v in meta.items():
    c.execute('insert into metadata values(?,?)', (k,v))
n = 0
for z in range(minz, maxz+1):
    for xdir in glob.glob(f'{xyz}/{z}/*'):
        if not os.path.isdir(xdir): continue
        x = int(os.path.basename(xdir))
        for yf in glob.glob(f'{xdir}/*.png'):
            y = int(os.path.splitext(os.path.basename(yf))[0])
            tms_y = (2**z - 1) - y     # XYZ -> TMS (MBTiles använder TMS)
            with open(yf,'rb') as f:
                c.execute('insert into tiles values(?,?,?,?)', (z, x, tms_y, sqlite3.Binary(f.read())))
            n += 1
    c.commit()
print('packed', n, 'tiles')
c.close()
