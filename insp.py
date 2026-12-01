import sqlite3, sys
c = sqlite3.connect('/root/blekinge.mbtiles')
def q(s):
    try: return c.execute(s).fetchall()
    except Exception as e: return 'ERR: ' + str(e)
print('tiles :', q('select count(*) from tiles'))
print('map   :', q('select count(*) from map'))
print('images:', q('select count(*) from images'))
print('zooms :', q('select zoom_level,count(*) from map group by zoom_level order by zoom_level'))
print('meta  :', q('select name,value from metadata'))
