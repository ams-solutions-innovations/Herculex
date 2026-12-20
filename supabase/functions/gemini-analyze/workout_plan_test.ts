import { assertEquals } from "jsr:@std/assert@1";
import {
  maxWorkoutPhotos,
  normalizeWorkoutPlanResult,
  workoutPlanPrompt,
} from "./workout_plan_guard.ts";

// deno-lint-ignore no-explicit-any
type Json = any;

Deno.test("a workout photo reading keeps names, sets, reps and weights", () => {
  const out: Json = normalizeWorkoutPlanResult({
    title: "  Push day ",
    weightUnit: "kg",
    exercises: [{
      name: " Bench Press (Barbell) ",
      notes: "pause on the chest",
      sets: [
        { reps: 8, weight: 60 },
        { reps: 6, weight: 62.5 },
      ],
    }],
  });
  assertEquals(out.title, "Push day");
  assertEquals(out.weightUnit, "kg");
  assertEquals(out.exercises.length, 1);
  assertEquals(out.exercises[0].name, "Bench Press (Barbell)");
  assertEquals(out.exercises[0].notes, "pause on the chest");
  assertEquals(out.exercises[0].sets, [
    { reps: 8, weight: 60, durationSeconds: null },
    { reps: 6, weight: 62.5, durationSeconds: null },
  ]);
});

Deno.test("an exercise without a name is dropped, a set without numbers stays", () => {
  const out: Json = normalizeWorkoutPlanResult({
    exercises: [
      { name: "   ", sets: [{ reps: 10 }] },
      { sets: [{ reps: 10 }] },
      { name: "Plank", sets: [{ durationSeconds: 45 }, {}] },
    ],
  });
  assertEquals(out.exercises.length, 1);
  assertEquals(out.exercises[0].name, "Plank");
  assertEquals(out.exercises[0].sets[0].durationSeconds, 45);
  assertEquals(out.exercises[0].sets[1], {
    reps: null,
    weight: null,
    durationSeconds: null,
  });
});

Deno.test("numbers that cannot be real become null instead of invented values", () => {
  const out: Json = normalizeWorkoutPlanResult({
    exercises: [{
      name: "Curl",
      sets: [
        { reps: 0, weight: -5 },
        { reps: 5000, weight: 99999 },
        { reps: "10", weight: "20" },
        { reps: 9.6, weight: NaN },
        { reps: 12, weight: 0 },
      ],
    }],
  });
  const sets: Json[] = out.exercises[0].sets;
  assertEquals(sets[0], { reps: null, weight: null, durationSeconds: null });
  assertEquals(sets[1], { reps: null, weight: null, durationSeconds: null });
  // A number sent as text is not trusted either.
  assertEquals(sets[2], { reps: null, weight: null, durationSeconds: null });
  assertEquals(sets[3].reps, 10);
  assertEquals(sets[3].weight, null);
  // Zero is a real weight: bodyweight work.
  assertEquals(sets[4], { reps: 12, weight: 0, durationSeconds: null });
});

Deno.test("the reading is capped at 30 exercises and 20 sets each", () => {
  const out: Json = normalizeWorkoutPlanResult({
    exercises: Array.from({ length: 45 }, (_, i) => ({
      name: `Exercise ${i}`,
      sets: Array.from({ length: 40 }, () => ({ reps: 10 })),
    })),
  });
  assertEquals(out.exercises.length, 30);
  assertEquals(out.exercises[0].sets.length, 20);
});

Deno.test("long names and notes are cut, an unknown weight unit is dropped", () => {
  const out: Json = normalizeWorkoutPlanResult({
    weightUnit: "stone",
    exercises: [{ name: "x".repeat(300), notes: "n".repeat(900), sets: [] }],
  });
  assertEquals(out.weightUnit, null);
  assertEquals(out.exercises[0].name.length, 80);
  assertEquals(out.exercises[0].notes.length, 300);
});

Deno.test("lb is kept as lb so the app converts it once", () => {
  const out: Json = normalizeWorkoutPlanResult({
    weightUnit: "LB",
    exercises: [{ name: "Row", sets: [{ reps: 10, weight: 135 }] }],
  });
  assertEquals(out.weightUnit, "lb");
  assertEquals(out.exercises[0].sets[0].weight, 135);
});

Deno.test("a reply that is not a workout becomes an empty reading", () => {
  for (
    const raw of [{}, { exercises: "none" }, { exercises: [null, 3, "x"] }]
  ) {
    const out: Json = normalizeWorkoutPlanResult(raw);
    assertEquals(out.exercises, []);
    assertEquals(out.title, null);
  }
});

Deno.test("only the fields the app reads are returned", () => {
  const out: Json = normalizeWorkoutPlanResult({
    title: "A",
    secret: "dropped",
    exercises: [{ name: "Squat", sets: [], extra: "dropped" }],
  });
  assertEquals(Object.keys(out).sort(), ["exercises", "title", "weightUnit"]);
  assertEquals(Object.keys(out.exercises[0]).sort(), [
    "name",
    "notes",
    "sets",
  ]);
});

Deno.test("the prompt says how many images, forbids guessing and carries the note", () => {
  const one = workoutPlanPrompt(null, 1);
  const three = workoutPlanPrompt("from Instagram", 3);
  assertEquals(one.includes("one workout"), true);
  assertEquals(three.includes("3 images"), true);
  assertEquals(three.includes("from Instagram"), true);
  assertEquals(three.toLowerCase().includes("do not invent"), true);
});

Deno.test("up to six photos are read in one request", () => {
  assertEquals(maxWorkoutPhotos, 6);
});
