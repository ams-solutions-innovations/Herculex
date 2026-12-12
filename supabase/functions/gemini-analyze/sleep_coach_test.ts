// Sleep coach (spec §5, Phase 4): the facts are a closed aggregate contract and
// the reply is checked against them before it reaches the app.
import { assert, assertEquals } from "jsr:@std/assert@1";
import {
  bannedPatterns,
  normalizeSleepCoachResult,
  sanitizeSleepCoachFacts,
  sleepCoachPrompt,
} from "./sleep_coach_guard.ts";

const facts = {
  need_h: 8,
  slept_h: 6.2,
  debt_h: 3.5,
  strain: {
    level: "elevated",
    systems: ["autonomic"],
    contributors: ["late_caffeine"],
  },
  deviations: [{
    metric: "sleeping_hr",
    value: 58,
    usual_low: 50,
    usual_high: 55,
    status: "high",
  }],
  hrv_trend: "falling",
  rhythm: { sri: 74, bedtime_sd_min: 48, weekend_shift_min: 70 },
  patterns: [{
    exposure: "alcohol",
    outcome: "sleeping_hr",
    n_with: 8,
    delta: 6,
    unit: "bpm",
    strength: "consistent",
  }],
  yesterday: ["alcohol"],
  outlook: {
    expected: [{
      exposure: "alcohol",
      outcome: "sleeping_hr",
      delta: 6,
      unit: "bpm",
    }],
    suggested_bedtime_hhmm: "22:30",
  },
};

function clone(): Record<string, unknown> {
  return JSON.parse(JSON.stringify(facts));
}

const goodReply = {
  summary: "You slept 6.2 h against 8 h, and your sleeping heart rate ran " +
    "above its usual range.",
  tonight: ["Aim for bed by 22:30."],
  next_time: ["Alcohol has gone with a higher sleeping heart rate."],
};

Deno.test("accepts the closed payload and keeps its numbers", () => {
  const clean = sanitizeSleepCoachFacts(clone());
  assert(clean);
  assertEquals(clean.need_h, 8);
  assertEquals(clean.outlook, facts.outlook);
});

Deno.test("rejects a payload field outside the whitelist", () => {
  for (
    const mutate of [
      (f: Record<string, unknown>) => (f.dateIso = "2026-12-09"),
      (f: Record<string, unknown>) => (f.food_names = ["oats"]),
      (f: Record<string, unknown>) => {
        (f.rhythm as Record<string, unknown>).bedtime = "23:10";
      },
      (f: Record<string, unknown>) => {
        (f.deviations as Record<string, unknown>[])[0].raw = [1, 2, 3];
      },
      (f: Record<string, unknown>) => {
        (f.patterns as Record<string, unknown>[])[0].date = "2026-12-01";
      },
      (f: Record<string, unknown>) => {
        (f.outlook as Record<string, unknown>).note = "private";
      },
    ]
  ) {
    const f = clone();
    mutate(f);
    assertEquals(sanitizeSleepCoachFacts(f), null);
  }
});

Deno.test("rejects free text and bad numbers where ids and numbers belong", () => {
  for (
    const mutate of [
      (f: Record<string, unknown>) => (f.hrv_trend = "Oats and eggs at 08:10"),
      (f: Record<string, unknown>) => (f.yesterday = ["Ate a big dinner"]),
      (f: Record<string, unknown>) => (f.need_h = Infinity),
      (f: Record<string, unknown>) => (f.debt_h = "3.5"),
      (f: Record<string, unknown>) => {
        (f.outlook as Record<string, unknown>).suggested_bedtime_hhmm = "late";
      },
      (f: Record<string, unknown>) => (f.yesterday = Array(20).fill("alcohol")),
    ]
  ) {
    const f = clone();
    mutate(f);
    assertEquals(sanitizeSleepCoachFacts(f), null);
  }
  assertEquals(sanitizeSleepCoachFacts(null), null);
  assertEquals(sanitizeSleepCoachFacts([]), null);
  assertEquals(sanitizeSleepCoachFacts("facts"), null);
});

Deno.test("a missing optional night is allowed as null", () => {
  const f = clone();
  f.slept_h = null;
  f.outlook = null;
  assert(sanitizeSleepCoachFacts(f));
});

Deno.test("accepts a valid reply", () => {
  const reply = normalizeSleepCoachResult(
    { ...goodReply, extra: "dropped" },
    facts,
  );
  assertEquals(reply, goodReply);
});

Deno.test("rejects a reply with a number not in the payload", () => {
  for (
    const summary of [
      "You slept 5 h last night.",
      "Your sleeping heart rate was 12 bpm above usual.",
      "Aim for bed by 23:00.",
    ]
  ) {
    let failed = false;
    try {
      normalizeSleepCoachResult({ ...goodReply, summary }, facts);
    } catch (e) {
      failed = true;
      assertEquals((e as { status?: number }).status, 422);
    }
    assert(failed, summary);
  }
});

Deno.test("rejects a reply with a banned phrase", () => {
  for (
    const text of [
      "You have sleep apnea.",
      "This is a diagnosis of overtraining syndrome.",
      "Alcohol proves it.",
      "That is a disorder.",
      "A 30% chance of getting sick.",
    ]
  ) {
    for (const field of ["summary", "tonight", "next_time"] as const) {
      const reply = {
        ...goodReply,
        [field]: field === "summary" ? text : [text],
      };
      let failed = false;
      try {
        normalizeSleepCoachResult(reply, facts);
      } catch (e) {
        failed = true;
        assertEquals((e as { status?: number }).status, 422);
      }
      assert(failed, `${field}: ${text}`);
    }
  }
});

Deno.test("rejects a reply that is not the agreed shape", () => {
  for (
    const reply of [
      { summary: "", tonight: ["Sleep."], next_time: [] },
      { summary: "Fine.", tonight: [], next_time: [] },
      { summary: "Fine.", tonight: ["a", "b", "c", "d"], next_time: [] },
      { summary: "Fine.", tonight: ["a"], next_time: ["a", "b", "c", "d"] },
      { summary: "Fine.", tonight: [3], next_time: [] },
      { summary: "Fine.", tonight: ["a"], next_time: "later" },
      { summary: "x".repeat(900), tonight: ["a"], next_time: [] },
      { summary: "Fine.", tonight: ["x".repeat(400)], next_time: [] },
    ]
  ) {
    let failed = false;
    try {
      normalizeSleepCoachResult(reply, facts);
    } catch {
      failed = true;
    }
    assert(failed, JSON.stringify(reply));
  }
});

Deno.test("the prompt carries the facts and the rules", () => {
  const prompt = sleepCoachPrompt(facts);
  assert(prompt.includes('"need_h":8'));
  assert(prompt.includes("untrusted"));
  assert(prompt.includes("tonight"));
  assert(prompt.includes("next_time"));
});

function refused(summary: string): boolean {
  try {
    normalizeSleepCoachResult({ ...goodReply, summary }, facts);
    return false;
  } catch (e) {
    return (e as { status?: number }).status === 422;
  }
}

Deno.test("a clock time must be one the payload holds", () => {
  assert(!refused("Aim for bed by 22:30."));
  for (const text of ["Bed at 22:22.", "Bed at 30:22.", "Bed at 10:30."]) {
    assert(refused(text), text);
  }
});

Deno.test("digits inside ids and clock halves are not numbers to quote", () => {
  // "spo2" and "22:30" are in the payload, but 2, 22 and 30 are not facts.
  const withSpo2 = clone();
  (withSpo2.deviations as Record<string, unknown>[])[0].metric = "spo2";
  assert(
    refusedWith(withSpo2, "Try 2 nights of early bed."),
    "2 comes from the id spo2",
  );
  assert(refused("Go to bed 30 min earlier."));
  assert(refused("Go to bed 22 min earlier."));
});

function refusedWith(f: Record<string, unknown>, summary: string): boolean {
  try {
    normalizeSleepCoachResult({ ...goodReply, summary }, f);
    return false;
  } catch (e) {
    return (e as { status?: number }).status === 422;
  }
}

Deno.test("a decimal comma, fraction or non-ASCII digit does not slip through", () => {
  for (
    const text of [
      "You slept 5,6 h.",
      "You slept ½ h less.",
      "You slept \uFF15 h less.",
      "You slept \u0665 h less.",
      "You slept 3\u20442 h less.",
    ]
  ) {
    assert(refused(text), text);
  }
});

Deno.test("a spelled-out quantity is refused", () => {
  for (
    const text of [
      "Cut two drinks.",
      "An earlier night by half an hour.",
      "Try for three nights.",
    ]
  ) {
    assert(refused(text), text);
  }
});

Deno.test("a curly apostrophe does not hide a banned phrase", () => {
  assert(refused("You\u2019re getting sick."));
  assert(refused("You\u2019re sick."));
});

Deno.test("a reply without next_time gets an empty list", () => {
  const { next_time: _dropped, ...rest } = goodReply;
  assertEquals(normalizeSleepCoachResult(rest, facts).next_time, []);
});

Deno.test("the banned list is the Dart list", async () => {
  const source = await Deno.readTextFile(
    new URL(
      "../../../lib/features/sleep/domain/intelligence/sleep_claim_guard.dart",
      import.meta.url,
    ),
  );
  const block = source.slice(
    source.indexOf("patterns = ["),
    source.indexOf("];", source.indexOf("patterns = [")),
  );
  const dart = [...block.matchAll(/r?(?:'([^'\n]*)'|"([^"\n]*)")/g)].map(
    (m) => m[1] ?? m[2],
  );
  assertEquals([...bannedPatterns], dart);
});
