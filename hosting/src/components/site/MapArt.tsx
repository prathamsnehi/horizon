import { useEffect, useRef } from "react";

export function MapArt({ kind, paused }: { kind: "terrain" | "compass"; paused: boolean }) {
  const canvas = useRef<HTMLCanvasElement>(null);
  useEffect(() => {
    const element = canvas.current!;
    let dispose: (() => void) | undefined;
    let active = true;
    const observer = new IntersectionObserver(
      ([entry]) => {
        if (!entry.isIntersecting) return;
        observer.disconnect();
        import("./scenery")
          .then(({ mountScenery }) => {
            if (active) dispose = mountScenery(element, kind, paused);
          })
          .catch(() => {
            /* Decorative artwork is optional. */
          });
      },
      { rootMargin: "200px" },
    );
    observer.observe(element);
    return () => {
      active = false;
      observer.disconnect();
      dispose?.();
    };
  }, [kind, paused]);
  return <canvas className={kind} ref={canvas} aria-hidden="true" />;
}
