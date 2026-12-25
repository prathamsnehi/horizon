const mockGenerateText = jest.fn();
const mockCreateOpenAICompatible = jest.fn((opts: unknown) => (modelId: string) => ({
  provider: "tokenrouter",
  modelId,
  opts,
}));
const mockCreateVertex = jest.fn((opts: unknown) => (modelId: string) => ({
  provider: "vertex",
  modelId,
  opts,
}));

jest.mock("ai", () => ({
  generateText: (...args: unknown[]) => mockGenerateText(...args),
  Output: { object: ({ schema }: { schema: unknown }) => ({ schema }) },
}));

jest.mock("@ai-sdk/openai-compatible", () => ({
  createOpenAICompatible: (opts: unknown) => mockCreateOpenAICompatible(opts),
}));

jest.mock("@ai-sdk/google-vertex", () => ({
  createVertex: (opts: unknown) => mockCreateVertex(opts),
}));

const mockResolveModel = jest.fn((provider: string) => ({ provider }));

jest.mock("../../llm/client", () => {
  const actual = jest.requireActual("../../llm/client");
  return {
    ...actual,
    resolveModel: (provider: string) => mockResolveModel(provider),
  };
});

import { z } from "zod";
import {
  isCircuitOpen,
  parseRetryAfterMs,
  resetCircuitBreakerForTesting,
} from "../../llm/circuitBreaker";
import {
  createLunaModel,
  createVertexModel,
  providerOptions,
  providerOrder,
  vertexGlobalBaseUrl,
} from "../../llm/client";
import {
  classifyProviderError,
  generateStructured,
  GenerationUnavailable,
} from "../../llm/router";

const testSchema = z.object({ ok: z.boolean() });

describe("LLM client config, circuit breaker, and failover router", () => {
  beforeEach(() => {
    mockGenerateText.mockReset();
    mockResolveModel.mockClear();
    resetCircuitBreakerForTesting();
  });

  it("configures Vertex global v1 baseURL and googleVertex minimal thinking options", () => {
    expect(vertexGlobalBaseUrl("horizon-sidequests")).toBe(
      "https://aiplatform.googleapis.com/v1/projects/horizon-sidequests/locations/global/publishers/google",
    );
    expect(providerOptions("vertex")).toEqual({
      googleVertex: {
        structuredOutputs: true,
        thinkingConfig: { thinkingLevel: "minimal" },
      },
    });
    expect(providerOptions("tokenrouter")).toEqual({
      tokenrouter: { strictJsonSchema: true, reasoningEffort: "none" },
    });
    expect(providerOrder("tokenrouter")).toEqual(["tokenrouter", "vertex"]);
    expect(providerOrder("vertex")).toEqual(["vertex", "tokenrouter"]);

    createLunaModel("test-key");
    const lunaCall = mockCreateOpenAICompatible.mock.calls[0]?.[0] as {
      transformRequestBody: (b: Record<string, unknown>) => Record<string, unknown>;
    };
    expect(
      lunaCall.transformRequestBody({ max_tokens: 512, messages: [] }),
    ).toEqual({
      max_completion_tokens: 512,
      messages: [],
      reasoning_effort: "none",
    });

    createVertexModel("horizon-sidequests");
    expect(mockCreateVertex).toHaveBeenCalledWith({
      project: "horizon-sidequests",
      location: "global",
      baseURL:
        "https://aiplatform.googleapis.com/v1/projects/horizon-sidequests/locations/global/publishers/google",
    });
  });

  it("parses Retry-After numeric seconds and HTTP dates with bounds", () => {
    const now = 1_700_000_000_000;
    expect(parseRetryAfterMs({ "retry-after": "45" }, now)).toBe(45_000);
    expect(parseRetryAfterMs({ "Retry-After": "1" }, now)).toBe(5_000);
    expect(parseRetryAfterMs({ "retry-after": "9999" }, now)).toBe(300_000);
    const futureDate = new Date(now + 60_000).toUTCString();
    expect(parseRetryAfterMs({ "retry-after": futureDate }, now)).toBe(60_000);
    expect(parseRetryAfterMs(undefined, now)).toBe(30_000);
  });

  it("classifies transient vs non-transient errors accurately", () => {
    expect(classifyProviderError({ statusCode: 429 }).transient).toBe(true);
    expect(classifyProviderError({ statusCode: 503 }).transient).toBe(true);
    expect(classifyProviderError({ name: "TimeoutError" }).transient).toBe(true);
    expect(classifyProviderError({ statusCode: 400 }).transient).toBe(false);
    expect(classifyProviderError({ statusCode: 401 }).transient).toBe(false);
    expect(
      classifyProviderError({ name: "AI_NoObjectGeneratedError" }).transient,
    ).toBe(false);
  });

  it("succeeds on primary TokenRouter with maxRetries: 0", async () => {
    mockGenerateText.mockResolvedValueOnce({
      output: { ok: true },
      usage: { inputTokens: 120, outputTokens: 40, totalTokens: 160 },
    });

    const result = await generateStructured("area", {
      schema: testSchema,
      prompt: "test prompt",
    });

    expect(result.providerUsed).toBe("tokenrouter");
    expect(result.modelUsed).toBe("openai/gpt-6-luna");
    expect(result.attempts).toBe(1);
    expect(result.fallbackReason).toBeUndefined();
    expect(mockGenerateText).toHaveBeenCalledWith(
      expect.objectContaining({
        maxRetries: 0,
        providerOptions: {
          tokenrouter: { strictJsonSchema: true, reasoningEffort: "none" },
        },
      }),
    );
  });

  it("trips TokenRouter circuit on 429 and fails over immediately to Vertex AI", async () => {
    mockGenerateText
      .mockRejectedValueOnce({
        statusCode: 429,
        responseHeaders: { "retry-after": "45" },
      })
      .mockResolvedValueOnce({
        output: { ok: true },
        usage: { inputTokens: 100, outputTokens: 50, totalTokens: 150 },
      });

    const first = await generateStructured("area", {
      schema: testSchema,
      prompt: "first",
    });

    expect(first.providerUsed).toBe("vertex");
    expect(first.modelUsed).toBe("gemini-3.1-flash-lite");
    expect(first.attempts).toBe(2);
    expect(first.fallbackReason).toBe("provider_http_429");
    expect(isCircuitOpen("tokenrouter")).toBe(true);
    expect(isCircuitOpen("vertex")).toBe(false);

    // Subsequent call skips open TokenRouter circuit immediately!
    mockGenerateText.mockResolvedValueOnce({
      output: { ok: true },
      usage: { inputTokens: 90, outputTokens: 30, totalTokens: 120 },
    });
    const second = await generateStructured("spot", {
      schema: testSchema,
      prompt: "second",
    });
    expect(second.providerUsed).toBe("vertex");
    expect(second.attempts).toBe(1);
    expect(second.fallbackReason).toBe("tokenrouter_circuit_open");
  });

  it("fails fast without failing over or tripping circuit on 400 / schema errors", async () => {
    mockGenerateText.mockRejectedValueOnce({ statusCode: 400 });

    await expect(
      generateStructured("area", { schema: testSchema, prompt: "bad" }),
    ).rejects.toThrow("provider_http_400");

    expect(mockGenerateText).toHaveBeenCalledTimes(1);
    expect(isCircuitOpen("tokenrouter")).toBe(false);
  });

  it("throws GenerationUnavailable when both providers fail transiently", async () => {
    mockGenerateText
      .mockRejectedValueOnce({ statusCode: 503 })
      .mockRejectedValueOnce({ name: "TimeoutError" });

    await expect(
      generateStructured("area", { schema: testSchema, prompt: "outage" }),
    ).rejects.toBeInstanceOf(GenerationUnavailable);

    expect(isCircuitOpen("tokenrouter")).toBe(true);
    expect(isCircuitOpen("vertex")).toBe(true);
  });
});
