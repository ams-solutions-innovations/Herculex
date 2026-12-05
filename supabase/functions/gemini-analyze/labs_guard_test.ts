import {
  labsPrompt,
  normalizeLabsResult,
  sanitizeLabsFacts,
} from "./labs_guard.ts";
function assert(value: unknown): asserts value {
  if (!value) throw new Error("Assertion failed");
}
Deno.test("Labs aggregate contract excludes raw logs, names, notes and injected keys", () => {
  const facts = sanitizeLabsFacts({
    notes: "private",
    findings: [{
      category: "sleep",
      support: "Collecting data",
      observedDays: 4,
      raw: [1, 2],
      name: "private",
      before: null,
      after: null,
      delta: null,
      q: null,
      coverage: .2,
    }],
  });
  assert(facts);
  assert(!JSON.stringify(facts).includes("private"));
  assert(!JSON.stringify(facts).includes("raw"));
  assert(labsPrompt(facts).includes("observational"));
});
Deno.test("Labs rejects unknown categories, support levels and nonfinite numbers", () => {
  assert(
    sanitizeLabsFacts({
      findings: [{ category: "medical", support: "Collecting data" }],
    }) === null,
  );
  assert(
    sanitizeLabsFacts({
      findings: [{ category: "sleep", support: "Proven cause" }],
    }) === null,
  );
  assert(
    sanitizeLabsFacts({
      findings: [{
        category: "sleep",
        support: "Collecting data",
        before: Infinity,
      }],
    }) === null,
  );
  assert(
    sanitizeLabsFacts({ findings: Array.from({ length: 13 }, () => ({})) }) ===
      null,
  );
});

Deno.test("Labs reply keeps only a bounded, number-free explanation", () => {
  const good = {
    summary: "  Sleep logging is still sparse.  ",
    suggestions: ["Keep logging.", "Change one thing."],
    extra: true,
  };
  assert(
    JSON.stringify(normalizeLabsResult(good)) ===
      JSON.stringify({
        summary: "Sleep logging is still sparse.",
        suggestions: ["Keep logging.", "Change one thing."],
      }),
  );
  for (
    const bad of [
      { ...good, summary: "" },
      { ...good, summary: "x".repeat(701) },
      { ...good, suggestions: ["One only."] },
      { ...good, suggestions: ["a", "b", "c", "d"] },
      { ...good, suggestions: ["a", "x".repeat(301)] },
      { ...good, suggestions: ["a", 7] },
      { ...good, summary: "Sleep rose by 40 minutes." },
      { ...good, suggestions: ["Sleep 8 hours.", "Keep logging."] },
    ]
  ) {
    let threw = false;
    try {
      normalizeLabsResult(bad);
    } catch {
      threw = true;
    }
    assert(threw);
  }
});
