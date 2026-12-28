import { trackDownloadClick } from "@/lib/analytics";
import { DOWNLOAD_URL } from "@/lib/links";

export function Brand({ href = "#top" }: { href?: string }) {
  return (
    <a href={href} className="brand">
      <img src="/favicon.svg" width="36" height="32" alt="" />
      Horizon
    </a>
  );
}

export function Download({ compact = false }: { compact?: boolean }) {
  return (
    <a
      href={DOWNLOAD_URL}
      target="_blank"
      rel="noopener noreferrer"
      className={compact ? "download compact" : "download"}
      onClick={trackDownloadClick}
    >
      {compact ? (
        <>
          Get Horizon{" "}
          <svg viewBox="0 0 20 20" width="17" aria-hidden="true">
            <path d="M4 16 16 4M5 4h11v11" stroke="currentColor" strokeWidth="2" fill="none" />
          </svg>
        </>
      ) : (
        <>
          <svg viewBox="0 0 24 24" width="22" fill="currentColor" aria-hidden="true">
            <path d="M17.1 1c.1 1.3-.4 2.6-1.2 3.5-.9 1-2.2 1.7-3.5 1.6-.1-1.2.5-2.6 1.3-3.4.9-1 2.3-1.6 3.4-1.7ZM21 17c-.5 1.6-1.3 3-2.3 4.3-1.3 1.6-2.2 2-4 1.2-1.8-.8-2.9-.7-4.6 0-1.8.8-2.7.3-4-1.3C3.2 17.5 1.6 11.4 5 8.1c1.2-1.2 3.3-2 5.5-1.2l2 .7c1.1 0 2.5-1.2 4.6-1.1 1.6.1 3 .8 4 2.2-3.7 2.2-3.2 6.6-.1 8.3Z" />
          </svg>{" "}
          Join TestFlight
        </>
      )}
    </a>
  );
}
