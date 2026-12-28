"""Run the separate Places UI Kit sample on a booted iPhone simulator."""
import argparse
import json
import os
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parent
BUNDLE = 'com.prathamsnehi.horizonplacespreview'
SEARCHES = [
    ('George Latimer Central Library Saint Paul MN', 'reading room'),
    ('Spyhouse Coffee at Emery Hotel Minneapolis MN', 'indoor seating'),
    ('FRGMNT Coffee Open Book 1011 Washington Ave S Minneapolis MN', 'interior'),
    ('FIKA Cafe American Swedish Institute Minneapolis MN', 'patio'),
    ('Backstory Coffee Roasters 528 Washington Ave N Minneapolis MN', 'interior plants'),
    ('The Interval at Long Now Fort Mason San Francisco CA', 'library interior'),
    ('Presidio Tunnel Tops San Francisco CA', 'Golden Gate Bridge'),
    ('Cable Car Museum 1201 Mason St San Francisco CA', 'winding wheels'),
    ('Sightglass Coffee 270 7th St San Francisco CA', 'roastery interior'),
    ('Delah Coffee 370 4th St San Francisco CA', 'Yemeni coffee'),
]


def launch():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('simulator', help='Booted simulator UDID')
    parser.add_argument('--skip-build', action='store_true')
    modes = {'photo': 'Photo', 'filtered': 'Filtered · Pro', 'check': 'Check place'}
    parser.add_argument('--mode', choices=modes, default='photo')
    parser.add_argument('--card', type=int, choices=range(1, len(SEARCHES)+1), default=1)
    args = parser.parse_args()
    key = next((v.partition('=')[2].strip().strip('"\'') for v in
                (ROOT.parents[2] / '.env').read_text().splitlines()
                if v.startswith('GOOGLE_PLACES_IOS_KEY=')), '')
    if not key:
        parser.error('Fill GOOGLE_PLACES_IOS_KEY in the root .env')
    cards = json.JSONDecoder().raw_decode((ROOT.parent / 'curated.html').read_text().split('const cards=')[1])[0]
    assert len(cards) == len(SEARCHES)
    for card, (query, term) in zip(cards, SEARCHES):
        card['search'], card['filter'] = query, term
    cards[0]['task'] = 'Find a printer’s mark above your seat and finish one chapter. Step outside for a photo of the library façade.'
    build = Path('/private/tmp/horizon-google-build')
    if not args.skip_build:
        subprocess.run(['xcodebuild', '-quiet', '-project', 'GooglePreview.xcodeproj',
                        '-scheme', 'GooglePreview', '-destination', 'id=' + args.simulator,
                        '-derivedDataPath', str(build), 'CODE_SIGNING_ALLOWED=NO', 'build'], cwd=ROOT, check=True)
    sim = ['xcrun', 'simctl']
    subprocess.run(sim + ['install', args.simulator, str(build / 'Build/Products/Debug-iphonesimulator/GooglePreview.app')], check=True)
    data = subprocess.check_output(sim + ['get_app_container', args.simulator, BUNDLE, 'data'], text=True).strip()
    (Path(data) / 'Documents/cards.json').write_text(json.dumps(cards))
    subprocess.run(sim + ['launch', '--terminate-running-process', args.simulator, BUNDLE],
                   env={**os.environ, 'SIMCTL_CHILD_PREVIEW_KEY': key,
                        'SIMCTL_CHILD_PREVIEW_INDEX': str(args.card - 1),
                        'SIMCTL_CHILD_PREVIEW_MODE': modes[args.mode]}, check=True)


if __name__ == '__main__':
    launch()
