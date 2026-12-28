import { useEffect, useRef, useState } from "react";
import Lenis from "lenis";
import { Link } from "react-router-dom";
import { Brand, Download } from "@/components/site/Brand";
import { MapArt } from "@/components/site/MapArt";
import { Tour } from "@/components/site/Tour";
import { trackPageview } from "@/lib/analytics";
import "./site.css";

const memories = [
  ["alps", "First light", "Hike to a viewpoint before the sun reaches the valley."],
  ["river", "Across the river", "Cross a bridge and stop halfway to watch the boats."],
  ["fuji", "A higher view", "Climb the steps to a pagoda and frame the peak beyond it."],
  ["surf", "Golden hour", "Walk the shoreline until the last patch of sun disappears."],
];

function Planet({ paused }: { paused: boolean }) {
  const canvas = useRef<HTMLCanvasElement>(null);
  const globe = useRef<ReturnType<typeof import("@/components/site/globe").mountGlobe>>(undefined);
  const [selected, select] = useState<string>();

  useEffect(() => {
    let active = true;
    import("@/components/site/globe")
      .then(({ mountGlobe }) => {
        if (!active || !canvas.current) return;
        globe.current = mountGlobe(canvas.current);
        globe.current?.pause(canvas.current.dataset.paused === "true");
      })
      .catch(() => {
        /* The static Earth remains visible without WebGL. */
      });
    return () => {
      active = false;
      globe.current?.dispose();
    };
  }, []);
  useEffect(() => {
    globe.current?.pause(paused);
  }, [paused]);

  return (
    <>
      <div className="sky">
        <canvas ref={canvas} data-paused={paused} aria-hidden="true" />
      </div>
      <div className="route">
        <svg viewBox="0 0 1000 300" preserveAspectRatio="none" aria-hidden="true">
          <path d="M-30 279 Q38 164 132 197 C216 238 217 67 332 101 S521 247 634 155 S763 62 856 192 Q930 236 1030 187" />
        </svg>
        {memories.map(([id, place, idea]) => (
          <button
            key={id}
            className={"memory " + id}
            aria-label={place + ". " + idea}
            aria-expanded={selected === id}
            onClick={(event) => {
              event.currentTarget.focus({ preventScroll: true });
              select(selected === id ? undefined : id);
            }}
            onBlur={() => select(undefined)}
            onKeyDown={(event) => {
              if (event.key === "Escape") select(undefined);
            }}
          >
            <span className="stem" />
            <img src={"/earth/" + id + ".webp"} alt="" />
            <span className="example">
              <strong>{place}</strong>
              {idea}
            </span>
          </button>
        ))}
      </div>
    </>
  );
}

export default function Home() {
  const [preference] = useState(() => matchMedia("(prefers-reduced-motion: reduce)"));
  const [paused, setPaused] = useState(preference.matches);
  useEffect(() => {
    if (paused) return;
    const scroll = new Lenis({
      autoRaf: true,
      anchors: { duration: 1.2 },
      duration: 1.1,
      easing: (time) => Math.min(1, 1.001 - 2 ** (-10 * time)),
    });
    return () => scroll.destroy();
  }, [paused]);

  useEffect(() => {
    // Resolve the initial fragment after the route and its styles have mounted.
    if (!window.location.hash) return;
    const target = document.getElementById(window.location.hash.slice(1));
    if (!target) return;
    const frame = requestAnimationFrame(() => target.scrollIntoView({ behavior: "instant" }));
    return () => cancelAnimationFrame(frame);
  }, []);

  useEffect(() => {
    trackPageview();
    const update = () => setPaused(preference.matches);
    preference.addEventListener("change", update);
    return () => preference.removeEventListener("change", update);
  }, [preference]);

  return (
    <main id="top" className="site">
      <section className="hero" data-paused={paused}>
        <header className="wrap">
          <Brand />
          <nav aria-label="Main">
            <a href="#steps">How it works</a>
            <Download compact />
          </nav>
        </header>
        <div className="intro">
          <h1>
            Unlock your <em>world.</em>
          </h1>
          <p>
            Discover Sidequests at real places near you. Add a photo to clear the fog on your map.
          </p>
          <div className="actions" id="get">
            <Download />
            <a href="#steps" className="watch">
              <svg width="18" viewBox="0 0 20 20" aria-hidden="true">
                <path
                  d="M10 2v15M3 10l7 7 7-7"
                  stroke="currentColor"
                  strokeWidth="1.8"
                  fill="none"
                />
              </svg>
              See it work
            </a>
          </div>
        </div>
        <Planet paused={paused} />
        <a href="#steps" className="scroll">
          Scroll to explore
          <svg viewBox="0 0 24 24" width="22" aria-hidden="true">
            <path d="m5 9 7 7 7-7" stroke="currentColor" strokeWidth="1.6" fill="none" />
          </svg>
        </a>
        <button
          className="motion-toggle"
          aria-label={paused ? "Animate globe" : "Pause animation"}
          onClick={() => setPaused(!paused)}
        >
          <svg width="16" viewBox="0 0 16 16" fill="currentColor" aria-hidden="true">
            <path d={paused ? "M4 2 14 8 4 14Z" : "M4 3h2.5v10H4zM10 3h2.5v10H10z"} />
          </svg>
        </button>
      </section>
      <div className="tour-shell">
        <div className="tour-nav">
          <div className="wrap">
            <Brand />
            <Download compact />
          </div>
        </div>
        <Tour paused={paused} />
      </div>
      <section className="ending">
        <MapArt kind="terrain" paused={paused} />
        <MapArt kind="compass" paused={paused} />
        <h2>
          Where to <em>next?</em>
        </h2>
        <Download />
        <p>Free on iPhone · iOS 18.6 or later</p>
      </section>
      <footer className="wrap">
        <Brand />
        <span>© {new Date().getFullYear()} Horizon</span>
        <Link to="/privacy">Privacy</Link>
      </footer>
    </main>
  );
}
