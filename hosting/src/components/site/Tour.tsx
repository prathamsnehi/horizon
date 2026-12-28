import { useEffect, useRef, useState } from "react";
import { motion, useMotionValueEvent, useScroll, useSpring, type MotionValue } from "motion/react";

const screens = [
  {
    id: "explore",
    title: "Pin a Sidequest",
    caption:
      "Pick an area and swipe right on a place that catches your eye. Pin as many as you like.",
  },
  {
    id: "unlock",
    title: "Clear the fog",
    caption:
      "Head out, open your pin, and add a photo. Tap Unlock & Complete to light up the streets around you.",
  },
  {
    id: "logbook",
    title: "Keep the memory",
    caption:
      "Revisit the view from the bridge. Your photos and notes live in a private Logbook and on your map.",
  },
  {
    id: "globe",
    title: "Zoom out",
    caption:
      "See your progress across US states, regions, and countries. Every Sidequest adds a little more light.",
  },
];
const STEP_VH = 320;
const mobileQuery = "(max-width: 859px)";

function Caption({ index }: { index: number }) {
  return (
    <div className="tour-copy">
      <span>See it work · 0{index + 1}</span>
      <h2>{screens[index].title}.</h2>
      <p>{screens[index].caption}</p>
    </div>
  );
}

function Poster({ index }: { index: number }) {
  return (
    <img src={`/showcase/${screens[index].id}.jpg`} alt={screens[index].title} decoding="async" />
  );
}

function MobilePhone({ index, paused }: { index: number; paused: boolean }) {
  const frame = useRef<HTMLDivElement>(null);
  const video = useRef<HTMLVideoElement>(null);
  const [entered, setEntered] = useState(false);
  const [visible, setVisible] = useState(false);
  const [ready, setReady] = useState(false);
  const [blocked, setBlocked] = useState(false);
  const [failed, setFailed] = useState(false);

  useEffect(() => {
    const observer = new IntersectionObserver(
      ([entry]) => {
        const inView = entry.intersectionRatio >= 0.2;
        setVisible(inView);
        if (inView) setEntered(true);
      },
      { threshold: 0.2 },
    );
    observer.observe(frame.current!);
    return () => observer.disconnect();
  }, []);

  const showVideo = entered && !paused && !failed;
  function play() {
    void video.current?.play().catch((error: DOMException) => {
      if (error.name !== "AbortError") setBlocked(true);
    });
  }

  useEffect(() => {
    if (visible && showVideo) play();
    else video.current?.pause();
    if (!showVideo) setReady(false);
  }, [visible, showVideo]);

  return (
    <div className="tour-phone" ref={frame}>
      {showVideo && (
        <video
          ref={video}
          muted
          playsInline
          loop
          preload="auto"
          src={`/showcase/${screens[index].id}.mp4`}
          aria-label={screens[index].title + " app demonstration"}
          onError={() => setFailed(true)}
          onPlaying={() => {
            setBlocked(false);
            const media = video.current;
            if (media?.requestVideoFrameCallback) {
              media.requestVideoFrameCallback(() => setReady(true));
            } else setReady(true);
          }}
        />
      )}
      {(!showVideo || !ready) && <Poster index={index} />}
      {showVideo && blocked && <button onClick={play}>Play demo</button>}
    </div>
  );
}

// Match the original four equal scroll intervals. The final frame stays in
// the last clip even when the visitor has scrolled beyond the pinned section.
function position(progress: number) {
  return Math.min(screens.length - 0.0001, Math.max(0, progress * screens.length));
}

function ScrubClip({ index, progress }: { index: number; progress: MotionValue<number> }) {
  const ref = useRef<HTMLVideoElement>(null);
  const [ready, setReady] = useState(false);

  // Seek once per decoded frame. While the decoder is busy, let intermediate
  // scroll events pass and pick up the latest position in onSeeked.
  function seek() {
    const video = ref.current;
    if (!video?.duration || video.seeking || !video.buffered.length) return;
    const local = position(progress.get()) - index;
    if (local < 0 || local >= 1) return;
    const time = Math.min(video.duration - 0.01, video.duration * local);
    for (let i = 0; i < video.buffered.length; i++) {
      if (video.buffered.start(i) <= time && video.buffered.end(i) >= time) {
        if (Math.abs(video.currentTime - time) > 1 / 120) video.currentTime = time;
        else if (video.readyState >= 2) setReady(true);
        return;
      }
    }
  }
  useMotionValueEvent(progress, "change", seek);

  return (
    <>
      <video
        ref={ref}
        src={`/showcase/${screens[index].id}.mp4`}
        muted
        playsInline
        preload="auto"
        aria-label={screens[index].title + " app demonstration"}
        onLoadedData={seek}
        onProgress={seek}
        onCanPlayThrough={seek}
        onSeeked={() => {
          setReady(true);
          seek();
        }}
        onError={() => setReady(false)}
      />
      {!ready && <Poster index={index} />}
    </>
  );
}

function DesktopTour({ paused }: { paused: boolean }) {
  const section = useRef<HTMLDivElement>(null);
  const { scrollYProgress } = useScroll({ target: section, offset: ["start start", "end end"] });
  const [index, setIndex] = useState(0);
  useMotionValueEvent(scrollYProgress, "change", (p) => setIndex(Math.floor(position(p))));
  const next = screens[index + 1];
  const swap = paused
    ? { duration: 0 }
    : { type: "spring" as const, stiffness: 120, damping: 20, mass: 0.9 };

  return (
    <div ref={section} style={{ height: `${screens.length * STEP_VH}vh` }}>
      <div className="tour-pin">
        <div className="tour-row" style={{ flexDirection: index % 2 ? "row-reverse" : "row" }}>
          <motion.div className="tour-phone" layout="position" transition={swap}>
            {paused ? (
              <Poster index={index} />
            ) : (
              <ScrubClip key={index} index={index} progress={scrollYProgress} />
            )}
          </motion.div>
          <motion.div className="tour-caption" layout="position" transition={swap}>
            <motion.div
              key={index}
              initial={paused ? false : { opacity: 0, y: 10 }}
              animate={{ opacity: 1, y: 0 }}
              transition={{ duration: paused ? 0 : 0.4, ease: [0.16, 1, 0.3, 1] }}
            >
              <Caption index={index} />
            </motion.div>
          </motion.div>
        </div>
        {next && !paused && (
          <video
            className="tour-prefetch"
            key={next.id}
            aria-hidden="true"
            tabIndex={-1}
            src={`/showcase/${next.id}.mp4`}
            muted
            playsInline
            preload="auto"
          />
        )}
      </div>
    </div>
  );
}

export function Tour({ paused }: { paused: boolean }) {
  const [mobile, setMobile] = useState(() => matchMedia(mobileQuery).matches);
  const { scrollYProgress } = useScroll();
  const progress = useSpring(scrollYProgress, { stiffness: 140, damping: 30, mass: 0.3 });
  useEffect(() => {
    const query = matchMedia(mobileQuery);
    const update = () => setMobile(query.matches);
    query.addEventListener("change", update);
    return () => query.removeEventListener("change", update);
  }, []);

  return (
    <section id="steps" aria-label="How it works">
      <motion.div
        className="tour-progress"
        aria-hidden="true"
        style={{ scaleX: paused ? scrollYProgress : progress }}
      />
      {mobile ? (
        <ol className="tour-list" role="list">
          {screens.map(({ id }, index) => (
            <li key={id}>
              <Caption index={index} />
              <MobilePhone index={index} paused={paused} />
            </li>
          ))}
        </ol>
      ) : (
        <DesktopTour paused={paused} />
      )}
    </section>
  );
}
