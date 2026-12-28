"""Assemble a private, offline comparison from the reviewed bdf9dc25 session."""
import json
from pathlib import Path
import re
from benchmark import CITIES, SEARCHES

ROOT = Path(__file__).parent
DATA = ROOT / 'answers'
RUN = 'bdf9dc25'


def load_rows(name):
    return [json.loads(s) for s in (DATA / name).read_text().splitlines()]


def build():
    providers = json.loads((DATA / f'{RUN}.json').read_text())
    decks = json.loads((DATA / f'{RUN}-ballot.json').read_text())
    prompts = [s.split('|') for s in (DATA / 'prompts.txt').read_text().splitlines()]
    rows = load_rows('preview.jsonl')
    retry = load_rows('retry.jsonl')
    # Manual place matches for this run. Discard ambiguous or unrelated matches.
    rows[0], rows[2] = retry[:2]
    rows[17] = rows[22] = None
    notes = {2:'Parent venue · Guthrie Theater',15:'Market entrance',19:'Como Regional Park'}
    assert len(rows) == len(prompts) == sum(len(deck) for city in decks for deck in city) == 31
    i = 0
    rounds = []
    for city, pair in zip(CITIES, decks):
        result = dict(city=city, sources=list(providers[city].values()), decks=[])
        for deck in pair:
            cards = []
            for (name, km), (_, query, _) in zip(deck, SEARCHES):
                title, action = prompts[i]
                meta = rows[i] or {}
                category = re.sub(r'(?<=[a-z])(?=[A-Z])', ' ', (meta.get('category') or '').replace('MKPOICategory',''))
                cards.append(dict(id=i, name=name, km=km, query=query, title=title, action=action,
                                  apple=meta, kind=category, note=notes.get(i)))
                i += 1
            result['decks'].append(cards)
        rounds.append(result)
    # Escape markup delimiters in all provider strings, even if the file stays local.
    payload = json.dumps(rounds, ensure_ascii=True).replace('<', r'\u003c')
    html = (ROOT / 'comparison.html').read_text().replace('/*DATA*/[]', payload)
    (DATA / 'horizon.html').write_text(html)


if __name__ == '__main__':
    build()
