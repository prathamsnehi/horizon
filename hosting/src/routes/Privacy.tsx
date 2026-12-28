import { useLayoutEffect } from "react";
import { Link } from "react-router-dom";
import { color, font, layout } from "../lib/tokens";

const UPDATED = "December 2026";
const CONTACT = "contact@prathamsnehi.com";

const h2: React.CSSProperties = {
  fontFamily: font.display,
  fontSize: 20,
  fontWeight: 800,
  letterSpacing: "-.01em",
  color: color.ink,
  margin: "44px 0 12px",
};
const p: React.CSSProperties = {
  margin: "0 0 14px",
  fontSize: 16,
  lineHeight: 1.7,
  color: color.inkBody,
};

export default function Privacy() {
  useLayoutEffect(() => {
    const b = document.body;
    const prev = b.getAttribute("style");
    b.style.background = color.paper;
    b.style.color = color.ink;
    b.style.fontFamily = font.body;
    const prevTitle = document.title;
    document.title = "Privacy — Horizon";
    return () => {
      if (prev === null) b.removeAttribute("style");
      else b.setAttribute("style", prev);
      document.title = prevTitle;
    };
  }, []);

  return (
    <div className="hz-site" style={{ background: color.paper, minHeight: "100%" }}>
      <div
        style={{
          maxWidth: 720,
          margin: "0 auto",
          padding: `clamp(48px,8vw,96px) ${layout.gutter} clamp(64px,10vw,120px)`,
        }}
      >
        <Link
          to="/"
          style={{
            display: "inline-flex",
            alignItems: "center",
            gap: 10,
            textDecoration: "none",
            marginBottom: 40,
          }}
        >
          <span
            aria-hidden
            style={{
              width: 22,
              height: 11,
              background: color.peach,
              borderRadius: "22px 22px 0 0",
              display: "block",
            }}
          />
          <span
            style={{
              fontFamily: font.display,
              fontWeight: 800,
              fontSize: 18,
              letterSpacing: "-.01em",
              textTransform: "lowercase",
              color: color.ink,
            }}
          >
            Horizon
          </span>
        </Link>

        <h1
          style={{
            fontFamily: font.display,
            fontSize: "clamp(34px,5vw,48px)",
            fontWeight: 800,
            letterSpacing: "-.03em",
            lineHeight: 1.05,
            textTransform: "lowercase",
            color: color.ink,
            margin: "0 0 12px",
          }}
        >
          Privacy
        </h1>
        <p style={{ ...p, color: color.inkFaint, marginBottom: 36 }}>
          Last updated {UPDATED}
        </p>

        <p style={p}>
          You can explore without signing up. Horizon uses an anonymous Firebase
          account to limit requests. Your Sidequest photos and journal entries
          are private and aren’t sent to the services that generate Sidequests.
        </p>
        <h2 style={h2}>Your map and memories</h2>
        <p style={p}>
          Horizon stores your profile, places, progress, photos and notes on your
          device. When iCloud sync is enabled, these can also sync through your
          private Apple CloudKit database.
        </p>
        <p style={p}>
          You can select an area manually or give Horizon permission to use your
          location. Apple Maps supplies place search and map imagery. To download
          local boundaries, Horizon requests data from geoBoundaries by country.
        </p>
        <h2 style={h2}>How Sidequests are generated</h2>
        <p style={p}>
          Horizon sends requests through Google Firebase. Depending on the
          request, these can include your interests, budget, travel preferences,
          optional text, recent activity summaries, local time, selected area
          and nearby places. Place details such as names, identifiers, website
          domains, categories, distances and visit history can reveal your area.
        </p>
        <p style={p}>
          We use AI models through TokenRouter and Google Vertex AI to turn
          these details into Sidequests. For Live Drops, Firebase also receives
          the selected area’s coordinates. Our server rounds them to a tenth
          of a degree to request weather from Open-Meteo.
        </p>
        <p style={p}>
          Firebase stores daily request counts tied to your anonymous account
          with an expiration date. Separate diagnostic records include request
          summaries, response times, model providers and estimated costs. We
          exclude account IDs, coordinates, place lists, prompts and generated
          text from those records.
        </p>
        <h2 style={h2}>The website</h2>
        <p style={p}>
          We count page views, visits and download clicks by day, along with
          device categories and referring domains. We use a browser session
          flag to count visits. These counters don’t store visitor IDs.
          The private admin console uses Google sign-in.
        </p>
        <p style={p}>
          If you install through TestFlight, Apple additionally collects beta
          engagement and crash data under{" "}
          <a
            href="https://www.apple.com/legal/privacy/"
            target="_blank"
            rel="noopener noreferrer"
            style={{ color: color.rust }}
          >
            Apple&rsquo;s privacy policy
          </a>
          . That is outside our control.
        </p>

        <h2 style={h2}>Deleting your data</h2>
        <p style={p}>
          Choose Delete All Data in Settings to remove your Horizon profile,
          Sidequests and saved photos. If you use iCloud, deletions can sync
          to your other devices. This leaves your camera roll, some app
          preferences, anonymous Firebase account and server counters intact.
          Contact us below with questions about deletion.
        </p>

        <h2 style={h2}>Children</h2>
        <p style={p}>
          Horizon sends people to real places and is not directed at children under
          13. We do not knowingly collect information from them.
        </p>

        <h2 style={h2}>Changes</h2>
        <p style={p}>
          If what the app collects changes, this page changes with it, and the date
          at the top moves. Questions are welcome at{" "}
          <a href={`mailto:${CONTACT}`} style={{ color: color.rust }}>
            {CONTACT}
          </a>
          .
        </p>
      </div>
    </div>
  );
}
