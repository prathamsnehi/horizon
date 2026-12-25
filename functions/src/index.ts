import { setGlobalOptions } from "firebase-functions";

setGlobalOptions({ maxInstances: 10 });

export { generateQuests } from "./controllers/quests";
export { trackEvent } from "./controllers/siteMetrics";
