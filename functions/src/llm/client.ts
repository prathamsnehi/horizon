import { createOpenAICompatible } from "@ai-sdk/openai-compatible";
import { createVertex } from "@ai-sdk/google-vertex";
import type { generateText } from "ai";
import {
  DEFAULT_GCP_PROJECT,
  LUNA_MODEL,
  PRIMARY_LLM_PROVIDER,
  tokenrouterApiKey,
  VERTEX_LOCATION,
  VERTEX_MODEL,
} from "../config";
import { ProviderId } from "./types";

export const COMPLETION_TOKEN_CAP = 2048;

export function modelIdFor(provider: ProviderId): string {
  return provider === "tokenrouter" ? LUNA_MODEL : VERTEX_MODEL;
}

export function providerOrder(
  primary: ProviderId = PRIMARY_LLM_PROVIDER,
): [ProviderId, ProviderId] {
  return primary === "tokenrouter"
    ? ["tokenrouter", "vertex"]
    : ["vertex", "tokenrouter"];
}

export function resolveGcpProject(): string {
  return (
    process.env.GOOGLE_VERTEX_PROJECT ??
    process.env.GCLOUD_PROJECT ??
    process.env.GOOGLE_CLOUD_PROJECT ??
    DEFAULT_GCP_PROJECT
  );
}

export function vertexGlobalBaseUrl(project: string = resolveGcpProject()): string {
  return `https://aiplatform.googleapis.com/v1/projects/${project}/locations/${VERTEX_LOCATION}/publishers/google`;
}

export function createLunaModel(apiKey: string) {
  return createOpenAICompatible({
    name: "tokenrouter",
    baseURL: "https://api.tokenrouter.com/v1",
    apiKey,
    supportsStructuredOutputs: true,
    transformRequestBody: ({ max_tokens, ...body }) => ({
      ...body,
      ...(max_tokens != null ? { max_completion_tokens: max_tokens } : {}),
      reasoning_effort: "none",
    }),
  })(LUNA_MODEL);
}

export function createVertexModel(project: string = resolveGcpProject()) {
  return createVertex({
    project,
    location: VERTEX_LOCATION,
    baseURL: vertexGlobalBaseUrl(project),
  })(VERTEX_MODEL);
}

let lunaModel: ReturnType<typeof createLunaModel> | undefined;
let vertexModel: ReturnType<typeof createVertexModel> | undefined;

export function resolveModel(provider: ProviderId) {
  if (provider === "tokenrouter") {
    return (lunaModel ??= createLunaModel(tokenrouterApiKey.value()));
  }
  return (vertexModel ??= createVertexModel());
}

export function providerOptions(
  provider: ProviderId,
): NonNullable<Parameters<typeof generateText>[0]["providerOptions"]> {
  if (provider === "tokenrouter") {
    return {
      tokenrouter: {
        strictJsonSchema: true,
        reasoningEffort: "none",
      },
    };
  }
  return {
    googleVertex: {
      structuredOutputs: true,
      thinkingConfig: {
        thinkingLevel: "minimal",
      },
    },
  };
}

export function resetModelsForTesting(): void {
  lunaModel = undefined;
  vertexModel = undefined;
}
