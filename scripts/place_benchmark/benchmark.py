"""Blind comparison of provider recommendations. Run with Python 3.9+ on macOS."""
import argparse
import json
import math
import os
from pathlib import Path
import secrets
import subprocess
import sys
import tempfile
import unicodedata
from urllib.error import HTTPError
from urllib.parse import urlencode
from urllib.request import build_opener, HTTPRedirectHandler, Request

HERE = Path(__file__).resolve().parent
CITIES = {
    "Minneapolis": (44.9778, -93.2650),
    "Saint Paul": (44.9537, -93.0900),
    "San Francisco": (37.7749, -122.4194),
}
# Same searches for both engines. Use provider-native ordering for each intent.
SEARCHES = [
    ("Local favorite", "bakery", "RATING"),
    ("Local favorite", "restaurant", "RATING"),
    ("Photogenic", "scenic overlook", "RELEVANCE"),
    ("Photogenic", "botanical garden", "RELEVANCE"),
    ("Icon", "landmark", "POPULARITY"),
    ("Personal interest", "independent bookstore", "RELEVANCE"),
]
RADIUS = 7000


def service_key():
    key = os.getenv("FOURSQUARE_SERVICE_KEY", "").strip()
    env = HERE.parents[1] / ".env"
    if not key and env.exists():
        for line in env.read_text().splitlines():
            name, _, value = line.partition("=")
            if name.strip() == "FOURSQUARE_SERVICE_KEY":
                key = value.strip().strip("\"'")
                break
    if not key or not key.isascii() or any(c.isspace() for c in key):
        raise ValueError("Fill FOURSQUARE_SERVICE_KEY in the repo root .env with the raw service key.")
    return key


def mapkit(probes):
    with tempfile.TemporaryDirectory() as tmp:
        binary = str(Path(tmp) / "search")
        subprocess.run(["swiftc", "-parse-as-library", str(HERE / "search.swift"), "-o", binary],
                       check=True, timeout=120)
        response = subprocess.run([binary], input=json.dumps(probes), stdout=subprocess.PIPE,
                                  text=True, check=True, timeout=180)
        return json.loads(response.stdout)


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


def foursquare(probe, sort, key):
    params = dict(ll=f"{probe['lat']},{probe['lon']}", radius=probe["radius"],
                  query=probe["query"], fields="name,latitude,longitude", sort=sort, limit=10)
    req = Request("https://places-api.foursquare.com/places/search?" + urlencode(params),
                  headers={"Authorization": "Bearer " + key, "X-Places-Api-Version": "2025-06-17",
                           "Accept": "application/json"})
    try:
        with build_opener(NoRedirect).open(req, timeout=20) as response:
            rows = json.load(response).get("results")
    except HTTPError as exc:
        raise RuntimeError(f"Foursquare HTTP {exc.code} for {probe['query']}. Check key, access and quota.") from None
    if not isinstance(rows, list):
        raise ValueError("Unexpected Foursquare response. No ballot created.")
    return rows


def distance(probe, place):
    lat, lon, y, x = map(math.radians, (probe["lat"], probe["lon"],
                                       place["latitude"], place["longitude"]))
    a = math.sin((y-lat)/2)**2 + math.cos(lat)*math.cos(y)*math.sin((x-lon)/2)**2
    return 12742000 * math.asin(math.sqrt(min(1, a)))


def deck(probes, batches):
    seen, cards = set(), []
    for (intent, query, _), probe, batch in zip(SEARCHES, probes, batches):
        for place in batch[:10]:
            name = " ".join((place.get("name") or "").split())
            identity = "".join(c for c in unicodedata.normalize("NFKD", name.casefold()) if c.isalnum())
            if not identity or identity in seen:
                continue
            if place.get("latitude") is None or place.get("longitude") is None:
                continue
            meters = distance(probe, place)
            if meters > probe["radius"]:
                continue
            seen.add(identity)
            cards.append(f"{intent} ({query}) — {name} · {meters/1000:.1f} km")
            break
    return cards


def ballot(results):
    answers, lines = {}, ["Horizon • Which deck would you explore?", "Sources include Apple Maps and Foursquare.",
                          "Distances from the search center. Vote A, B, tie or neither for each city."]
    for city, decks in results.items():
        providers = list(decks)
        secrets.SystemRandom().shuffle(providers)
        answers[city] = dict(zip("AB", providers))
        lines.append(f"\n{city}")
        for label, provider in answers[city].items():
            lines.append(f"\nDeck {label}")
            lines.extend("  " + card for card in decks[provider] or ["No matches within range"])
    return "\n".join(lines), answers


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    modes = parser.add_mutually_exclusive_group(required=True)
    modes.add_argument("--check-mapkit", action="store_true", help="Check live coverage without revealing names")
    modes.add_argument("--compare", action="store_true", help="Run both services, up to 18 Foursquare requests")
    modes.add_argument("--reveal", metavar="RUN", help="Show a saved answer key after voting")
    parser.add_argument("--city", choices=CITIES, help="Limit to one search center")
    args = parser.parse_args()
    folder = HERE / "answers"
    if args.reveal:
        if not args.reveal.isalnum():
            parser.error("Invalid run ID")
        print((folder / (args.reveal + ".json")).read_text())
        return
    key = service_key() if args.compare else None
    cities = [c for c in CITIES if not args.city or c == args.city]
    probes = [dict(query=q, lat=CITIES[c][0], lon=CITIES[c][1], radius=RADIUS)
              for c in cities for _, q, _ in SEARCHES]
    batches = mapkit(probes)
    if len(batches) != len(probes):
        raise ValueError("Incomplete MapKit response.")
    results = {}
    for index, city in enumerate(cities):
        span = slice(index * len(SEARCHES), (index + 1) * len(SEARCHES))
        local = probes[span]
        apple = deck(local, batches[span])
        if not key:
            print(f"{city}: {len(apple)}/{len(SEARCHES)} MapKit searches yielded distinct in-range picks")
            continue
        fsq = [foursquare(p, sort, key) for p, (_, _, sort) in zip(local, SEARCHES)]
        results[city] = {"Apple Maps": apple, "Foursquare": deck(local, fsq)}
    if key:
        text, answers = ballot(results)
        run = secrets.token_hex(4)
        folder.mkdir(mode=0o700, exist_ok=True)
        with (folder / (run + ".json")).open("x") as file:
            json.dump(answers, file, indent=2)
        print(f"Run {run}\n{text}")


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError, RuntimeError, subprocess.SubprocessError) as exc:
        sys.exit(str(exc))
