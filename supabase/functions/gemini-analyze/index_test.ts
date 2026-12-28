import { assertEquals } from "jsr:@std/assert@1";
import { buildSystemInstruction, generate } from "./index.ts";

function jsonResponse(status: number, body: unknown): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

const geminiModel = Deno.env.get("GEMINI_MODEL") ?? "gemini-4-hydrogen";
const geminiFallbackModel = Deno.env.get("GEMINI_FALLBACK_MODEL") ??
  "gemini-3.5-flash-lite";

Deno.test("buildSystemInstruction returns undefined for empty text and the wrapped shape otherwise", () => {
  assertEquals(buildSystemInstruction(undefined), undefined);
  assertEquals(buildSystemInstruction(""), undefined);
  assertEquals(buildSystemInstruction("x"), { parts: [{ text: "x" }] });
});

Deno.test("generate() reports the primary model when the first call succeeds", async () => {
  const originalFetch = globalThis.fetch;
  try {
    globalThis.fetch = (() => {
      return Promise.resolve(
        jsonResponse(200, {
          candidates: [{ content: { parts: [{ text: "ok" }] } }],
        }),
      );
    }) as typeof fetch;

    const result = await generate({
      images: [],
      promptText: "hello",
      temperature: 0.1,
    });

    assertEquals(result.modelVersion, geminiModel);
  } finally {
    globalThis.fetch = originalFetch;
  }
});

Deno.test("generate() falls back to the fallback model on a 503 and reports it", async () => {
  const originalFetch = globalThis.fetch;
  try {
    let callCount = 0;
    globalThis.fetch = (() => {
      callCount += 1;
      if (callCount === 1) {
        return Promise.resolve(jsonResponse(503, { error: { message: "overloaded" } }));
      }
      return Promise.resolve(
        jsonResponse(200, {
          candidates: [{ content: { parts: [{ text: "ok" }] } }],
        }),
      );
    }) as typeof fetch;

    const result = await generate({
      images: [],
      promptText: "hello",
      temperature: 0.1,
    });

    assertEquals(result.modelVersion, geminiFallbackModel);
  } finally {
    globalThis.fetch = originalFetch;
  }
});

/** The requests generate() sends when the provider answers with `statuses`. */
async function sentBy(statuses: number[]) {
  const originalFetch = globalThis.fetch;
  // deno-lint-ignore no-explicit-any
  const sent: { url: string; config: any }[] = [];
  try {
    globalThis.fetch = ((url: string | URL | Request, init?: RequestInit) => {
      sent.push({
        url: String(url),
        config: JSON.parse(String(init?.body)).generationConfig,
      });
      const status = statuses[sent.length - 1];
      return Promise.resolve(
        jsonResponse(status, {
          candidates: [{ content: { parts: [{ text: "ok" }] } }],
        }),
      );
    }) as typeof fetch;
    await generate({ images: [], promptText: "hello", temperature: 0.1 });
    return sent;
  } finally {
    globalThis.fetch = originalFetch;
  }
}

Deno.test("Gemini 4 Hydrogen is asked with low thinking and no sampling settings", async () => {
  const [first] = await sentBy([200]);

  assertEquals(first.url.includes("/models/gemini-4-hydrogen:generateContent"), true);
  // Its default is `high`, which is slower and costs more.
  assertEquals(first.config.thinkingConfig, { thinkingLevel: "low" });
  assertEquals("temperature" in first.config, false);
});

Deno.test("the backup model keeps its temperature and low thinking", async () => {
  const [, backup] = await sentBy([503, 200]);

  assertEquals(backup.url.includes("/models/gemini-3.5-flash-lite:generateContent"), true);
  assertEquals(backup.config.temperature, 0.1);
  assertEquals(backup.config.thinkingConfig, { thinkingLevel: "low" });
});
