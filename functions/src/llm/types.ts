import { GenerationMode } from "../types";
import { LlmProviderId } from "../config";

export type ProviderId = LlmProviderId;
export type LlmStage = GenerationMode;

export interface TokenUsage {
  inputTokens?: number;
  outputTokens?: number;
  totalTokens?: number;
}

export interface RoutingAttempt {
  provider: ProviderId;
  model: string;
  ok: boolean;
  latencyMs: number;
  error?: string;
  usage?: TokenUsage;
  estimatedCostUsd?: number;
}

export interface RoutingResult<T> {
  object: T;
  providerUsed: ProviderId;
  modelUsed: string;
  attempts: number;
  latencyMs: number;
  attemptLog: RoutingAttempt[];
  fallbackReason?: string;
}
