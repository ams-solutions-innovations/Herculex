export type AiErrorCode =
  | "timeout"
  | "unavailable"
  | "quota"
  | "authorization"
  | "invalid_input"
  | "invalid_response"
  | "configuration"
  | "provider_quota";

export class GeminiFailure extends Error {
  constructor(
    readonly code: AiErrorCode,
    message: string,
    readonly status = 503,
    readonly retryable = false,
    readonly retryAfterSeconds?: number,
  ) {
    super(message);
    this.name = "GeminiFailure";
  }
}

/** One shared budget also bounds grounded -> structured fallback calls. */
export class GenerationBudget {
  attempts = 0;
  readonly startedAt: number;
  deadline: number;
  firstAttemptMs = 45_000;
  constructor(
    public kind = "unknown",
    readonly requestId: string = crypto.randomUUID(),
    readonly now: () => number = Date.now,
    timeoutMs = 70_000,
  ) {
    this.startedAt = now();
    this.deadline = this.startedAt + timeoutMs;
  }
  remaining() {
    return this.deadline - this.now();
  }
  /** Tightens the budget for a caller that gives up sooner than usual. */
  limit(totalMs: number, firstAttemptMs: number) {
    this.deadline = this.startedAt + totalMs;
    this.firstAttemptMs = firstAttemptMs;
  }
}

function transportFailure(error: unknown): GeminiFailure {
  if (error instanceof GeminiFailure) return error;
  if (
    error instanceof DOMException &&
    ["TimeoutError", "AbortError"].includes(error.name)
  ) {
    return new GeminiFailure(
      "timeout",
      "Herculex AI took too long. Your input is kept; please try again.",
      504,
      true,
    );
  }
  return new GeminiFailure(
    "unavailable",
    "Herculex AI could not connect. Please try again shortly.",
    503,
    true,
  );
}

type ProviderError = { status?: string; reasons: string[]; message?: string };

/** What Google says went wrong. Logged for the operator, never sent on. */
async function providerError(response: Response): Promise<ProviderError> {
  try {
    const error = JSON.parse(await response.text())?.error;
    const details = Array.isArray(error?.details) ? error.details : [];
    return {
      status: typeof error?.status === "string" ? error.status : undefined,
      reasons: details.map((detail: { reason?: unknown }) => detail?.reason)
        .filter((reason: unknown) => typeof reason === "string"),
      message: typeof error?.message === "string"
        ? error.message.slice(0, 200)
        : undefined,
    };
  } catch {
    return { reasons: [] };
  }
}

/** A bad key or project is ours to fix, whatever status Google picks. */
function isSetupFault(status: number, error: ProviderError): boolean {
  if ([401, 403, 404].includes(status)) return true;
  return status === 400 &&
    (error.status === "FAILED_PRECONDITION" ||
      error.reasons.some((reason) => reason.startsWith("API_KEY")));
}

export async function requestGemini({
  primaryModel,
  fallbackModel,
  bodyForModel,
  apiKey,
  budget = new GenerationBudget(),
  maxAttempts = 2,
  fetcher = fetch,
  wait = (ms: number) =>
    new Promise<void>((resolve) => setTimeout(resolve, ms)),
}: {
  primaryModel: string;
  fallbackModel: string;
  apiKey: string;
  bodyForModel: (model: string) => string;
  budget?: GenerationBudget;
  /** How many of the budget's two attempts this call may use. */
  maxAttempts?: number;
  fetcher?: typeof fetch;
  wait?: (ms: number) => Promise<void>;
}): Promise<{ root: Record<string, unknown>; modelVersion: string }> {
  let failure = new GeminiFailure(
    "timeout",
    "Herculex AI took too long. Please try again.",
    504,
    true,
  );
  const backupModel = fallbackModel || primaryModel;
  const lastAttempt = Math.min(2, budget.attempts + maxAttempts);
  while (budget.attempts < lastAttempt && budget.remaining() > 0) {
    const model = budget.attempts === 0 ? primaryModel : backupModel;
    const attempt = ++budget.attempts;
    const started = budget.now();
    let status: number | undefined;
    let refusal: ProviderError | undefined;
    try {
      const response = await fetcher(
        `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`,
        {
          method: "POST",
          headers: {
            "Content-Type": "application/json",
            "x-goog-api-key": apiKey,
          },
          body: bodyForModel(model),
          signal: AbortSignal.timeout(
            Math.max(
              1,
              Math.min(
                attempt === 1 ? budget.firstAttemptMs : 20_000,
                budget.remaining(),
              ),
            ),
          ),
        },
      );
      status = response.status;
      if (!response.ok) {
        const retryable = [408, 429, 500, 502, 503, 504].includes(
          response.status,
        );
        const retryHeader = response.headers.get("retry-after");
        const seconds = retryHeader == null ? NaN : Number(retryHeader);
        const dateSeconds = retryHeader == null
          ? NaN
          : (Date.parse(retryHeader) - budget.now()) / 1000;
        const retryAfter = Number.isFinite(seconds)
          ? Math.max(0, seconds)
          : Number.isFinite(dateSeconds)
          ? Math.max(0, dateSeconds)
          : undefined;
        refusal = await providerError(response);
        if (isSetupFault(response.status, refusal)) {
          throw new GeminiFailure(
            "configuration",
            "Herculex AI is temporarily unavailable. Please try again later.",
          );
        }
        if (response.status === 429) {
          throw new GeminiFailure(
            "provider_quota",
            "Herculex AI is currently at capacity. Your input is kept; please try again later.",
            503,
            true,
            retryAfter,
          );
        }
        throw new GeminiFailure(
          retryable ? "unavailable" : "invalid_input",
          retryable
            ? "Herculex AI is busy. Your input is kept; please try again shortly."
            : "Herculex AI could not process this input. Please check it and try again.",
          retryable ? 503 : 400,
          retryable,
          retryAfter,
        );
      }
      let root: unknown;
      try {
        root = await response.json();
      } catch (error) {
        if (error instanceof DOMException) throw error;
        throw new GeminiFailure(
          "invalid_response",
          "Herculex AI returned an incomplete response. Please try again.",
          502,
          true,
        );
      }
      if (!root || typeof root !== "object" || Array.isArray(root)) {
        throw new GeminiFailure(
          "invalid_response",
          "Herculex AI returned an incomplete response. Please try again.",
          502,
          true,
        );
      }
      console.log("gemini attempt", {
        requestId: budget.requestId,
        kind: budget.kind,
        model,
        attempt,
        status,
        durationMs: budget.now() - started,
        outcome: "success",
      });
      return { root: root as Record<string, unknown>, modelVersion: model };
    } catch (error) {
      failure = transportFailure(error);
      console.warn("gemini attempt", {
        requestId: budget.requestId,
        kind: budget.kind,
        model,
        attempt,
        status,
        durationMs: budget.now() - started,
        outcome: failure.code,
        provider: refusal,
      });
      if (
        !failure.retryable || failure.code === "invalid_response" ||
        budget.attempts >= lastAttempt
      ) throw failure;
      const asked = failure.retryAfterSeconds == null
        ? undefined
        : Math.ceil(failure.retryAfterSeconds * 1000);
      // A long wait asked for by one model says nothing about another.
      const delay = asked == null || (backupModel !== model && asked > 5000)
        ? 500 + Math.floor(Math.random() * 500)
        : asked;
      if (delay >= budget.remaining()) throw failure;
      await wait(delay);
    }
  }
  throw failure;
}
