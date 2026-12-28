import { useLayoutEffect } from "react";
import { Brand } from "@/components/site/Brand";
import "./site.css";

export default function Privacy() {
  useLayoutEffect(() => {
    const title = document.title;
    document.title = "Privacy — Horizon";
    window.scrollTo({ top: 0, behavior: "instant" });
    return () => {
      document.title = title;
    };
  }, []);

  return (
    <main className="site privacy">
      <article>
        <Brand href="/" />
        <h1>Privacy</h1>
        <p>Updated December 2026</p>
        <p>
          Horizon helps you discover real places and keep a private record of your outings. You can
          start without signing up or sharing your current location.
        </p>

        <h2>Finding Sidequests</h2>
        <p>
          You can search for an area or choose to use your location. Apple MapKit supplies maps,
          place search, and previews. For time-limited Live Drops, Horizon sends the target
          coordinates to our server for local weather. We use Open-Meteo and cache weather by a
          grid rounded to a tenth of a degree. For local boundaries, Horizon requests data from
          geoBoundaries by country.
        </p>
        <p>
          To suggest Sidequests, our servers process your interests, budget, travel preferences,
          boldness, any extra context you provide, and information about the area and nearby places.
          Suggestions can also use a summary of your past choices, such as favorite categories,
          travel distances, and how challenging outings felt. Place names, identifiers, website
          domains, categories, distances and visit history can reveal your area.
        </p>
        <p>
          We use TokenRouter and Google Vertex AI to help generate suggestions from this
          information. Your journal entries and photos are separate from these requests.
        </p>

        <h2>Your map and Logbook</h2>
        <p>
          Your device stores your profile, Sidequests, unlocked places, notes, and photos. These
          records can sync through your private iCloud account. Other Horizon users can’t see them.
          Adding a photo unlocks a place without a GPS check.
        </p>

        <h2>Running the service</h2>
        <p>
          We use Google Firebase for hosting, database services, and anonymous sign-in. A random
          user ID helps us limit requests. We store daily counts linked to that ID
          with an expiration date. Our generation diagnostics record operational details
          such as counts, timings, model selection, estimated costs, and errors. They exclude the user ID, place
          names, coordinates, free-text input, and photos.
        </p>
        <p>
          We don’t sell your data, build advertising profiles, or use advertising or analytics SDKs
          in the app. Apple may collect beta usage and crash data through TestFlight. See{" "}
          <a href="https://www.apple.com/legal/privacy/" target="_blank" rel="noopener noreferrer">
            Apple’s privacy policy
          </a>
          .
        </p>

        <h2>The website</h2>
        <p>
          Our public site uses no tracking cookies or third-party analytics scripts. We count page
          views, visits, download clicks, device categories, and referring domains in daily totals.
          The counters contain no IP addresses or visitor IDs. A flag in session storage helps avoid
          counting a reload as a new visit and disappears when you close the tab. The private admin console uses Google sign-in.
        </p>

        <h2>Deleting your data</h2>
        <p>
          Open Settings from Logbook and use Delete All Data to clear your profile, Sidequests, and
          photos. Changes can sync to your other devices through iCloud. This reset preserves your
          anonymous Firebase sign-in, server counters, camera roll and some app preferences. Contact us with questions or requests about your data.
        </p>

        <h2>Children</h2>
        <p>
          Horizon is not directed at children under 13. We do not knowingly collect information from
          them.
        </p>
        <h2>Changes and contact</h2>
        <p>
          We update this page and its date when our practices change. Email{" "}
          <a href="mailto:contact@prathamsnehi.com">contact@prathamsnehi.com</a> with any questions.
        </p>
      </article>
    </main>
  );
}
