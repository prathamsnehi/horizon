import io
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
from urllib.error import HTTPError

import benchmark as b


class BenchmarkTests(unittest.TestCase):
    def test_no_padding_or_duplicate_names(self):
        probe = dict(lat=45, lon=-93, radius=7000)
        place = dict(name="A Café", latitude=45, longitude=-93)
        batches = [[dict(place, latitude=40), place], [dict(place, name="A CAFE!")], []]
        self.assertEqual(b.deck([probe]*3, batches), ["Local favorite (bakery) — A Café · 0.0 km"])

    def test_failed_provider_is_not_an_empty_deck(self):
        with patch.object(b, "build_opener") as opener:
            opener.return_value.open.side_effect = HTTPError("url", 401, "", {}, None)
            with self.assertRaisesRegex(RuntimeError, "401"):
                b.foursquare(dict(query="park", lat=0, lon=0, radius=7000), "RELEVANCE", "fake")

    def test_full_round_and_reveal(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(b, "HERE", Path(tmp)), \
                patch.object(b, "service_key", return_value="fake"), \
                patch.object(b, "mapkit") as apple, patch.object(b, "build_opener") as opener, \
                patch.object(b.sys, "argv", ["benchmark.py", "--compare"]), \
                patch.object(b.sys, "stdout", new_callable=io.StringIO) as out:
            def row(probe, suffix):
                return dict(name=probe["query"] + suffix, latitude=probe["lat"], longitude=probe["lon"])
            def search(probes):
                opener.return_value.open.side_effect = [
                    io.BytesIO(json.dumps({"results": [row(p, " Two")]}).encode()) for p in probes]
                return [[row(p, " One")] for p in probes]
            apple.side_effect = search
            b.main()
            self.assertEqual(opener.return_value.open.call_count, 18)
            run = out.getvalue().splitlines()[0].split()[1]
            answers = json.loads((Path(tmp) / "answers" / (run + ".json")).read_text())
            self.assertEqual(set(answers), set(b.CITIES))
            for section, city in zip(out.getvalue().split("\nDeck A\n")[1:], b.CITIES):
                a, other = section.split("\nDeck B\n")
                for label, deck in [("A", a), ("B", other)]:
                    suffix = " One" if answers[city][label] == "Apple Maps" else " Two"
                    self.assertEqual(deck.count(suffix), 6)
            self.assertNotIn("fake", out.getvalue())
            with patch.object(b.sys, "argv", ["benchmark.py", "--reveal", run]), \
                    patch.object(b.sys, "stdout", new_callable=io.StringIO) as reveal:
                b.main()
                self.assertEqual(json.loads(reveal.getvalue()), answers)
