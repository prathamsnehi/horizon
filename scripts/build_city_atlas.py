"""Build offline city seeds with uv run --with 'pyshp<3' --with shapely --with pycountry python scripts/build_city_atlas.py."""
from pathlib import Path
import csv
import io
import json
import subprocess
import tempfile
import urllib.request
import zipfile

import pycountry
import shapefile
from shapely.geometry import shape

OUTPUT = Path(__file__).resolve().parents[1] / "ios/horizon/Resources/WorldAtlas"
CENSUS = "https://www2.census.gov/geo/tiger/GENZ2024/shp/cb_2024_us_{}_500k.zip"


def pack(name, records):
    source = json.dumps(records, ensure_ascii=False, separators=(',', ':')).encode()
    compressed = subprocess.check_output(['swift', '-e', '''
import Foundation
let raw = FileHandle.standardInput.readDataToEndOfFile()
let packed = try (raw as NSData).compressed(using: .lzfse)
FileHandle.standardOutput.write(packed as Data)
'''], input=source)
    (OUTPUT / (name + '.cities')).write_bytes(compressed)
    print(name, len(records), len(compressed))


def census(path, metro):
    records = []
    with shapefile.Reader(str(path)) as reader:
        for entry in reader.iterShapeRecords():
            row = entry.record
            geometry = shape(entry.shape.__geo_interface__).simplify(0.001 if not metro else 0.005)
            parts = geometry.geoms if geometry.geom_type == 'MultiPolygon' else [geometry]
            center = max(parts, key=lambda p: p.area).representative_point()
            polygons = [[[[round(x, 4), round(y, 4)] for x, y in ring.coords]
                         for ring in [part.exterior, *part.interiors]] for part in parts]
            name = row.NAME.split(',')[0] if metro else row.NAME
            records.append([row.GEOID, name, round(center.y, 5), round(center.x, 5),
                            round(row.ALAND / 1e6, 2), json.dumps(polygons, separators=(',', ':'))])
    return records


def main(folder):
    for name, url in [('cities', 'https://download.geonames.org/export/dump/cities5000.zip'),
                      ('cbsa', CENSUS.format('cbsa')), ('place', CENSUS.format('place'))]:
        path = folder / f'hz-{name}.zip'
        if not path.exists():
            urllib.request.urlretrieve(url, path)
    pack('MetroUS', census(folder / 'hz-cbsa.zip', True))
    places = census(folder / 'hz-place.zip', False)
    # Bound peak memory on the phone by decoding only nearby groups of places.
    bins = {}
    for row in places:
        bins.setdefault(int(row[3] // 10), []).append(row)
    for group, rows in bins.items():
        pack(f'PlacesUS{group}', rows)
    codes = {c.alpha_2: c.alpha_3 for c in pycountry.countries}
    with zipfile.ZipFile(folder / 'hz-cities.zip') as archive:
        rows = csv.reader(io.TextIOWrapper(archive.open('cities5000.txt')), delimiter='\t', quoting=csv.QUOTE_NONE)
        pack('CityCenters', [[r[0], r[1], float(r[4]), float(r[5]), int(r[14]), codes.get(r[8], 'XKX')]
                             for r in rows if r[7] not in ('PPLX', 'PPLQ', 'PPLH')])


if __name__ == '__main__':
    with tempfile.TemporaryDirectory() as root:
        main(Path(root))
