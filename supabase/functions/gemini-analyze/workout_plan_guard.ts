// Workouts from screenshots: the prompt and the closed shape of the reading.
//
// The model only reads what the images show. The app turns the reading into a
// review screen and nothing is saved until the user confirms, so this file
// keeps the reading small and honest: bounded counts, bounded numbers, and a
// null wherever the model was not sure instead of a made-up value.

/// Screenshots of one workout: a long routine takes several scrolls.
export const maxWorkoutPhotos = 6;

const maxExercises = 30;
const maxSetsPerExercise = 20;
const maxNameLength = 80;
const maxNotesLength = 300;
const maxTitleLength = 80;
const maxReps = 200;
const maxWeight = 1000;
const maxDurationSeconds = 7200;

export type WorkoutPlanSet = {
  reps: number | null;
  weight: number | null;
  durationSeconds: number | null;
};

export type WorkoutPlanExercise = {
  name: string;
  notes: string | null;
  sets: WorkoutPlanSet[];
};

export type WorkoutPlanReading = {
  title: string | null;
  weightUnit: "kg" | "lb" | null;
  exercises: WorkoutPlanExercise[];
};

export function workoutPlanPrompt(
  userNote: string | null | undefined,
  imageCount: number,
): string {
  const note = userNote?.trim()
    ? `Note from the user about these images: "${userNote.trim()}"`
    : "";
  const images = imageCount > 1
    ? `The ${imageCount} images are screenshots or photos of one workout or
routine, in order, for example consecutive scrolls of one screen. Join them into
one list and do not repeat an exercise that appears at the end of one image and
the start of the next.`
    : `The image is a screenshot or photo of one workout or routine.`;
  return `
You read workout screenshots (a routine from Hevy or another training app, an
Instagram or website plan, a handwritten or printed gym plan) for a training log.
${images}
${note}

Extract, for each exercise in the order shown:
- name: the exercise name exactly as written, in its own language.
- sets: one entry per set. If the image says "3 x 10" or "3 sets of 10", write
  three entries with reps 10. A rep range such as "8-10" becomes its upper
  number.
- weight: the number shown for that set, or null when none is shown.
- durationSeconds: for timed work such as a plank or cardio, in seconds, else null.
- notes: a short note shown with the exercise, or null.
Also return the workout title if one is shown, else null, and weightUnit: "kg"
or "lb" as printed next to the weights, or null when no weights are shown.

Rules:
- Do not invent. If something is not visible, use null. Never fill in typical
  weights, reps or sets, and never add an exercise the images do not show.
- Skip warm-up advice, ads, app buttons and other text that is not an exercise.
- If the images contain no workout, return an empty exercises list.

Return ONLY a JSON object:
{
  "title": "Push day",
  "weightUnit": "kg",
  "exercises": [
    {
      "name": "Bench Press (Barbell)",
      "notes": null,
      "sets": [
        { "reps": 8, "weight": 60, "durationSeconds": null },
        { "reps": 8, "weight": 60, "durationSeconds": null }
      ]
    }
  ]
}
`;
}

function cleanText(value: unknown, max: number): string | null {
  if (typeof value !== "string") return null;
  const text = value.trim().replace(/\s+/g, " ");
  return text.length === 0 ? null : text.slice(0, max);
}

/// A real number inside [min, max], or null. A number sent as text is not
/// trusted: the prompt asks for numbers, so text means the model improvised.
function boundedNumber(
  value: unknown,
  min: number,
  max: number,
): number | null {
  if (typeof value !== "number" || !Number.isFinite(value)) return null;
  return value >= min && value <= max ? value : null;
}

function normalizeSet(raw: unknown): WorkoutPlanSet {
  const set = raw && typeof raw === "object"
    ? raw as Record<string, unknown>
    : {};
  const reps = boundedNumber(set.reps, 1, maxReps);
  const duration = boundedNumber(set.durationSeconds, 1, maxDurationSeconds);
  return {
    reps: reps === null ? null : Math.round(reps),
    // Zero is a real weight: bodyweight work.
    weight: boundedNumber(set.weight, 0, maxWeight),
    durationSeconds: duration === null ? null : Math.round(duration),
  };
}

function normalizeExercise(raw: unknown): WorkoutPlanExercise | null {
  if (!raw || typeof raw !== "object") return null;
  const exercise = raw as Record<string, unknown>;
  const name = cleanText(exercise.name, maxNameLength);
  if (name === null) return null;
  const sets = Array.isArray(exercise.sets) ? exercise.sets : [];
  return {
    name,
    notes: cleanText(exercise.notes, maxNotesLength),
    sets: sets.slice(0, maxSetsPerExercise).map(normalizeSet),
  };
}

/// Whitelists the model's reply. Never throws: a reply that is not a workout
/// is an empty reading, which the app shows as "nothing found".
export function normalizeWorkoutPlanResult(raw: unknown): WorkoutPlanReading {
  const reply = raw && typeof raw === "object"
    ? raw as Record<string, unknown>
    : {};
  const unit = typeof reply.weightUnit === "string"
    ? reply.weightUnit.trim().toLowerCase()
    : "";
  const exercises = Array.isArray(reply.exercises) ? reply.exercises : [];
  return {
    title: cleanText(reply.title, maxTitleLength),
    weightUnit: unit === "kg" || unit === "lb" ? unit : null,
    exercises: exercises
      .map(normalizeExercise)
      .filter((e): e is WorkoutPlanExercise => e !== null)
      .slice(0, maxExercises),
  };
}
