// Strezniski proxy za Gemini. Edini razlog, da ta funkcija obstaja, je
// `GEMINI_API_KEY` — klient ga ne sme nikoli imeti (RB-01,
// docs/rb01-gemini-secret-remediation.md).
//
// Kar tu NE sodi: pisanje v `product_catalogue`. Ta pot gre skozi
// `product_catalogue_submit()` RPC, ki bere `auth.uid()` sam — glej
// docs/edge-functions-prod-arhitektura.md. Mesanje AI proxyja s pisalno
// potjo v deljene podatke pomeni, da en deploy ogrozi oboje.
//
// Namerno brez `@supabase/supabase-js`. Edini klic v bazo je en RPC, ki ga
// `fetch` opravi v treh vrsticah; uvoz SDK-ja bi dodal hladen zagon in se
// eno odvisnost, ki se lahko razide (`jsr:...@2` se razresi na karkoli je
// takrat najnovejse v major 2).

import {
  barcodeProductPrompt,
  bodyFatPrompt,
  dreamPhysiquePrompt,
  exerciseIdentificationPrompt,
  foodPhotoPrompt,
  nutritionLabelPrompt,
  physiqueCheckinPrompt,
  programBriefPrompt,
  ramblerFoodPrompt,
  supplementPhotoPrompt,
  weeklyReportPrompt,
} from "./prompts.ts";
import { callerUserId } from "../_shared/auth.ts";
import { withCors } from "../_shared/cors.ts";
import { json } from "../_shared/json.ts";
import {
  core as coachingCore,
  KNOWLEDGE_VERSION,
  nutrition,
  recovery,
} from "./knowledge_base.ts";
import {
  PROGRAMMING_SKILLS_VERSION,
  programmingSkillInstruction,
  selectProgrammingSkills,
  validateBriefAgainstProfile,
} from "./programming_skills.ts";
import {
  assertNumbersInFacts,
  sanitizeWeeklyReportFacts,
} from "./weekly_report_guard.ts";
import {
  GeminiFailure,
  GenerationBudget,
  requestGemini,
} from "./gemini_transport.ts";
import {
  labsPrompt,
  normalizeLabsResult,
  sanitizeLabsFacts,
} from "./labs_guard.ts";
import {
  normalizeSleepCoachResult,
  sanitizeSleepCoachFacts,
  sleepCoachPrompt,
  sleepCoachSystemInstruction,
} from "./sleep_coach_guard.ts";
import {
  maxWorkoutPhotos,
  normalizeWorkoutPlanResult,
  workoutPlanPrompt,
} from "./workout_plan_guard.ts";
import {
  maxWorkoutTextChars,
  workoutPlanTextPrompt,
} from "./workout_plan_text.ts";

type GeminiKind =
  | "food_photo"
  | "nutrition_label"
  | "exercise_identification"
  | "supplement_photo"
  | "barcode_product"
  | "body_fat_estimate"
  | "dream_physique"
  | "rambler_food"
  | "program_brief"
  | "weekly_report"
  | "physique_checkin"
  | "labs_report"
  | "sleep_coach"
  | "workout_plan_photo"
  | "workout_plan_text";

type GeminiImage = {
  mimeType?: string;
  data?: string;
  label?: string;
  pose?: string;
};

type GeminiRequest = {
  kind?: GeminiKind;
  text?: string;
  mealKey?: string;
  mealSlots?: { key: string; label: string }[];
  image?: GeminiImage;
  images?: GeminiImage[];
  currentImages?: GeminiImage[];
  baselineImages?: GeminiImage[];
  checkinContext?: {
    phase?: string;
    weeksInPhase?: number;
    weightTrendKgPerWeek?: number | null;
  };
  targetImages?: GeminiImage[];
  targetImage?: GeminiImage;
  biometrics?: Record<string, unknown>;
  profileInputs?: Record<string, unknown>;
  facts?: Record<string, unknown>;
  userNote?: string | null;
  ocrText?: string;
  barcode?: string;
  privacyConsent?: {
    version?: string;
    granted?: boolean;
  };
};

type ValidImage = { mimeType: string; data: string };

const geminiApiKey = Deno.env.get("GEMINI_API_KEY");
const geminiModel = Deno.env.get("GEMINI_MODEL") ?? "gemini-4-hydrogen";

/// Model, na katerega se zatecemo, ko primarni vrne 429 (kvota) ali 503
/// (preobremenjen). Razlika med "AI ne dela" in "AI je malo slabsi".
/// Prazna vrednost izklopi fallback.
const geminiFallbackModel = Deno.env.get("GEMINI_FALLBACK_MODEL") ??
  "gemini-3.5-flash-lite";

// Namerno brana znotraj `bumpUsage()` ob vsakem klicu (ne kot modulna
// konstanta) — edini razlog je testljivost: `usage_test.ts` nastavi ti dve
// spremenljivki znotraj `Deno.test()` (izvede se ob zagonu testa, ne ob
// uvozu modula), kar modulno konstanto ne bi nikoli ujela. Produkcijsko
// obnasanje je enako: `Deno.env.get()` med hladnim zagonom funkcije je
// prakticno brezplacen in se ne spreminja med zivljenjsko dobo instance.

/// Dnevna kvota klicev na uporabnika, ce `kind` ni v `kindLimits` (npr.
/// neznan/manjkajoc `kind`). Za vseh 8 obstojecih vrst se uporabi
/// `limitForKind()` spodaj namesto te skupne stevilke.
/// Nastavljiva prek projektne skrivnosti, da je za spremembo ni treba
/// redeployati.
const dailyLimit = Number(Deno.env.get("GEMINI_DAILY_LIMIT") ?? "50");

/// Dnevna kvota na `kind`, locena (D-10, D-11) — izcrpanje ene vrste (npr.
/// `dream_physique`) ne sme nikoli blokirati druge (npr. `food_photo`) za
/// preostanek dneva. Vsaka meja je nastavljiva prek svoje projektne
/// skrivnosti; privzete vrednosti so grobo razvrscene po ceni/pogostosti
/// klica.
const kindLimits: Record<GeminiKind, number> = {
  food_photo: Number(Deno.env.get("GEMINI_LIMIT_FOOD_PHOTO") ?? "30"),
  rambler_food: Number(Deno.env.get("GEMINI_LIMIT_RAMBLER_FOOD") ?? "30"),
  nutrition_label: Number(
    Deno.env.get("GEMINI_LIMIT_NUTRITION_LABEL") ?? "30",
  ),
  barcode_product: Number(
    Deno.env.get("GEMINI_LIMIT_BARCODE_PRODUCT") ?? "30",
  ),
  exercise_identification: Number(
    Deno.env.get("GEMINI_LIMIT_EXERCISE_IDENTIFICATION") ?? "15",
  ),
  supplement_photo: Number(
    Deno.env.get("GEMINI_LIMIT_SUPPLEMENT_PHOTO") ?? "15",
  ),
  body_fat_estimate: Number(
    Deno.env.get("GEMINI_LIMIT_BODY_FAT_ESTIMATE") ?? "15",
  ),
  dream_physique: Number(Deno.env.get("GEMINI_LIMIT_DREAM_PHYSIQUE") ?? "10"),
  program_brief: Number(Deno.env.get("GEMINI_LIMIT_PROGRAM_BRIEF") ?? "10"),
  // Default 5 per day per user: a failed attempt plus retries fit, and every
  // retry costs one unit (plan 29-03, A1).
  weekly_report: Number(Deno.env.get("GEMINI_LIMIT_WEEKLY_REPORT") ?? "5"),
  physique_checkin: Number(
    Deno.env.get("GEMINI_LIMIT_PHYSIQUE_CHECKIN") ?? "5",
  ),
  labs_report: Number(Deno.env.get("GEMINI_LIMIT_LABS_REPORT") ?? "5"),
  // Default 5 per day per user: one ask a day plus a few retries.
  sleep_coach: Number(Deno.env.get("GEMINI_LIMIT_SLEEP_COACH") ?? "5"),
  // Default 15 per day per user: a long routine is several screenshots, but
  // one request, so a day of retries still fits.
  workout_plan_photo: Number(
    Deno.env.get("GEMINI_LIMIT_WORKOUT_PLAN_PHOTO") ?? "15",
  ),
  workout_plan_text: Number(
    Deno.env.get("GEMINI_LIMIT_WORKOUT_PLAN_TEXT") ?? "15",
  ),
};

/// Vrne dnevno mejo za `kind`; neznan ali manjkajoc `kind` pade nazaj na
/// skupni `dailyLimit` (varnostna mreza, ne uveljavljena omejitev).
export function limitForKind(kind: string | undefined): number {
  if (kind && Object.prototype.hasOwnProperty.call(kindLimits, kind)) {
    return kindLimits[kind as GeminiKind];
  }
  return dailyLimit;
}

/// Prikazna imena za D-14 sporocila o preseženi kvoti — poimenujejo tocno
/// tisto funkcijo, ki je trenutno omejena, namesto splosnega "AI analize".
const kindDisplayNames: Record<GeminiKind, string> = {
  food_photo: "Photo food scans",
  rambler_food: "Voice/text food logging",
  nutrition_label: "Nutrition label scans",
  barcode_product: "Barcode lookups",
  exercise_identification: "Exercise identification scans",
  supplement_photo: "Supplement scans",
  body_fat_estimate: "Body fat estimates",
  dream_physique: "Dream Physique comparisons",
  program_brief: "Program design briefs",
  weekly_report: "Weekly report summaries",
  physique_checkin: "Physique check-ins",
  labs_report: "Labs explanations",
  sleep_coach: "Sleep coach replies",
  workout_plan_photo: "Workout photo scans",
  workout_plan_text: "Pasted workout readings",
};

/// Najvecja base64 dolzina ene slike (~1,9 MB izvirnika, ker je base64
/// +33 %). Prej 12 MB, kar je bilo brez koristi: Gemini slike interno
/// skalira, tako da je edini ucinek vecje slike vec prenesenih bajtov in
/// vec zaracunanih tokenov. Klient ze slika pri maxWidth 1024 / q85, torej
/// je ta meja daljno nad tem, kar posilja.
const maxImageBase64 = 2_600_000;

/// Zgornja meja stevila slik na zahtevek. Brez nje lahko en zahtevek sam
/// preseze 150-sekundni wall-clock limit funkcije.
const maxImages = 4;

/// Photos of one meal: the package, its nutrition table and the plate.
const maxFoodPhotos = 3;

const dreamPhysiqueConsentVersion = "dream_physique_images_v1";
const labsConsentVersion = "labs_summary_v1";

/// Front, side and back: the poses a check-in set may hold, one of each.
const checkinPoses = new Set(["front", "side", "back"]);
const maxCheckinImagesPerSet = checkinPoses.size;

const imageKinds = new Set<GeminiKind>(["dream_physique", "physique_checkin"]);

/// Shared consent gate for every image-bearing physique kind. Returns the
/// 400 message, or null when the request may proceed.
export function imageConsentError(payload: GeminiRequest): string | null {
  const isBodyFatWithImages =
    payload.kind === "body_fat_estimate" &&
    ((Array.isArray(payload.images) && payload.images.length > 0) ||
      Boolean(payload.image));
  if (!payload.kind || (!imageKinds.has(payload.kind) && !isBodyFatWithImages)) {
    return null;
  }
  if (
    payload.privacyConsent?.granted === true &&
    payload.privacyConsent.version === dreamPhysiqueConsentVersion
  ) {
    return null;
  }
  if (payload.kind === "dream_physique") {
    return "Confirm the current Dream Physique photo privacy notice before uploading images.";
  }
  if (isBodyFatWithImages) {
    return "Confirm the current photo privacy notice before uploading body fat images.";
  }
  return "Confirm the current photo privacy notice before uploading check-in images.";
}

const canonicalProgrammingMuscleIds = new Set([
  "chest",
  "back",
  "lats",
  "traps",
  "front_delts",
  "side_delts",
  "rear_delts",
  "biceps",
  "triceps",
  "forearms",
  "abs",
  "obliques",
  "neck",
  "quads",
  "hamstrings",
  "glutes",
  "calves",
  "adductors",
  "abductors",
]);

const programmingPriorities = new Set(["high", "medium", "maintenance"]);

// Canonical id vocabularies for the `program_brief` kind (Phase 27) — mirror
// `SplitType`/`PeriodizationModel`/`DayStressRole`'s Dart `.id` values
// byte-for-byte (lib/features/programs/domain/split_template.dart,
// periodization.dart, programming_models.dart). Any value outside these sets
// is rejected, never silently defaulted (D-02) — this is the server-side
// first line of the two-tier defense; the Dart ProgramBrief.fromJson parser
// (plan 27-03) is the authoritative second line.
const canonicalSplitTypeIds = new Set([
  "full_body",
  "full_body_linear",
  "full_body_ab",
  "full_body_ab_gpp",
  "crossfit",
  "upper_lower",
  "upper_lower_full_body",
  "ppl",
  "ab",
  "abc",
  "bro",
  "custom",
]);

const canonicalPeriodizationModelIds = new Set([
  "none",
  "linear",
  "concurrent",
  "block",
  "max_effort",
]);

// Mirrors `TrainingFocus` and the isolation techniques of
// `TrainingPreferencesBrief` in Dart.
const canonicalTrainingFocusIds = new Set(["balanced", "intensity", "variety"]);
const canonicalIsolationTechniqueIds = new Set([
  "straight_sets",
  "myo_reps",
  "drop_sets",
  "two_to_failure",
  "forced_reps",
]);

const canonicalDayStressRoleIds = new Set([
  "intensity",
  "volume",
  "dynamic_technique",
  "mixed",
]);

if (import.meta.main) {
  // withCors answers the preflight and checks the browser origin.
  Deno.serve(withCors(handleRequest));
}

export async function handleRequest(req: Request): Promise<Response> {
  // Started before anything else, so quota and generation share one deadline.
  const budget = new GenerationBudget();
  if (req.method !== "POST") {
    return json({ error: "Method not allowed." }, 405);
  }

  if (!geminiApiKey) {
    return json(
      { error: "Herculex AI is not configured on the server." },
      503,
    );
  }

  // `verify_jwt = true` (config.toml) pomeni, da je platforma podpis in
  // veljavnost ze preverila — zahtevek z neveljavnim zetonom do sem sploh
  // ne pride. Zato je branje `sub` dovolj; `auth.getUser()` bi dodal se en
  // omrezni obhod na avtentikacijski streznik pri VSAKEM klicu, plus nov
  // nacin odpovedi, za nic dodatnega zagotovila.
  const userId = callerUserId(req.headers.get("Authorization"));
  if (!userId) {
    return json({ error: "Unauthorized." }, 401);
  }

  let payload: GeminiRequest;
  try {
    payload = await req.json();
  } catch {
    return json({ error: "Invalid JSON request." }, 400);
  }

  // Everything that can be refused is refused before a quota unit is spent.
  if (
    typeof payload?.kind !== "string" ||
    !Object.prototype.hasOwnProperty.call(kindLimits, payload.kind)
  ) {
    return invalidInput("Unsupported Herculex AI analysis kind.");
  }
  budget.kind = payload.kind;
  // LabsAiService gives up after 45 s, so the server has to answer sooner.
  if (payload.kind === "labs_report") budget.limit(40_000, 25_000);
  const requestError = validateRequestImages(payload) ??
    missingInputError(payload);
  if (requestError) return invalidInput(requestError);

  const consentError = imageConsentError(payload);
  if (consentError) {
    return json({ error: consentError }, 400);
  }

  // WR-04: a malformed weekly_report request must not spend a quota unit,
  // so facts are validated and sanitised BEFORE bumpUsage.
  let weeklyFacts: Record<string, unknown> | null = null;
  if (payload.kind === "weekly_report") {
    const prepared = prepareWeeklyReportRequest(payload);
    if ("error" in prepared) {
      return json({ error: prepared.error }, prepared.status);
    }
    weeklyFacts = prepared.facts;
  }
  let labsFacts: Record<string, unknown> | null = null;
  if (payload.kind === "labs_report") {
    const prepared = prepareLabsReportRequest(payload);
    if ("error" in prepared) return invalidInput(prepared.error);
    labsFacts = prepared.facts;
  }
  // The closed aggregate contract is checked before a quota unit is spent.
  let sleepCoachFacts: Record<string, unknown> | null = null;
  if (payload.kind === "sleep_coach") {
    const facts = sanitizeSleepCoachFacts(payload.facts);
    if (!facts) return invalidInput("Sleep facts are missing or invalid.");
    sleepCoachFacts = facts;
  }

  const quota = await bumpUsage(
    userId,
    payload.kind,
    limitForKind(payload.kind),
  );
  if ("error" in quota) {
    return json(
      { error: quota.error, code: "unavailable", retryable: true },
      503,
    );
  }
  if (!quota.allowed) {
    const featureName = kindDisplayNames[payload.kind];
    const manualFallback = payload.kind === "food_photo" ||
        payload.kind === "rambler_food"
      ? ", or log this meal manually"
      : "";
    return json(
      {
        error:
          `Today's ${featureName} (${quota.limit}/day) are used up — try again tomorrow${manualFallback}.`,
        code: "quota",
        retryable: false,
        used: quota.used,
        limit: quota.limit,
      },
      429,
    );
  }

  try {
    switch (payload.kind) {
      case "food_photo": {
        const rawPhotos = payload.images && payload.images.length > 0
          ? payload.images
          : (payload.image ? [payload.image] : []);
        const photos = validateImages(rawPhotos, maxFoodPhotos);
        if ("error" in photos) return json({ error: photos.error }, 400);
        const { result, modelVersion } = await generateJson({
          budget,
          images: photos.images,
          promptText: foodPhotoPrompt(payload.userNote, photos.images.length),
          temperature: 0.2,
        });
        // Tells the app how many photos this reading is really based on.
        return json({
          result: { ...result, photosAnalyzed: photos.images.length },
          provenance: { modelVersion },
        });
      }

      case "workout_plan_photo": {
        const screenshots = validateImages(
          payload.images ?? [],
          maxWorkoutPhotos,
        );
        if ("error" in screenshots) {
          return json({ error: screenshots.error }, 400);
        }
        const { result, modelVersion } = await generateJson({
          budget,
          images: screenshots.images,
          promptText: workoutPlanPrompt(
            payload.userNote,
            screenshots.images.length,
          ),
          temperature: 0.1,
        });
        // The reading is whitelisted here; the app never sees model-invented
        // fields. An empty list means the images held no workout.
        return json({
          result: {
            ...normalizeWorkoutPlanResult(result),
            photosAnalyzed: screenshots.images.length,
          },
          provenance: { modelVersion },
        });
      }

      case "workout_plan_text": {
        const { result, modelVersion } = await generateJson({
          budget,
          images: [],
          promptText: workoutPlanTextPrompt(payload.text!.trim()),
          temperature: 0.1,
        });
        return json({
          result: normalizeWorkoutPlanResult(result),
          provenance: { modelVersion },
        });
      }

      case "nutrition_label": {
        const image = validateImage(payload.image);
        if ("error" in image) return json({ error: image.error }, 400);
        const { result, modelVersion } = await generateJson({
          budget,
          images: [image],
          promptText: nutritionLabelPrompt(payload.ocrText ?? ""),
          temperature: 0.1,
        });
        return json({ result, provenance: { modelVersion } });
      }

      case "exercise_identification": {
        const image = validateImage(payload.image);
        if ("error" in image) return json({ error: image.error }, 400);
        const { result, modelVersion } = await generateJson({
          budget,
          images: [image],
          promptText: exerciseIdentificationPrompt(),
          temperature: 0.1,
        });
        const name = typeof result.identifiedName === "string"
          ? result.identifiedName.trim()
          : "Unknown";
        return json({
          text: name || "Unknown",
          result,
          provenance: { modelVersion },
        });
      }

      case "supplement_photo": {
        const image = validateImage(payload.image);
        if ("error" in image) return json({ error: image.error }, 400);
        const { result, modelVersion } = await generateJson({
          budget,
          images: [image],
          promptText: supplementPhotoPrompt(payload.userNote),
          temperature: 0.1,
        });
        return json({ result, provenance: { modelVersion } });
      }

      case "barcode_product": {
        const image = validateImage(payload.image);
        if ("error" in image) return json({ error: image.error }, 400);
        const barcode = payload.barcode?.trim();
        if (!barcode) return json({ error: "Barcode is required." }, 400);

        const { result, groundingSources, modelVersion } =
          await generateGroundedJson({
            budget,
            image,
            promptText: barcodeProductPrompt(barcode, payload.userNote),
          });
        // `groundingSources` je edini dokaz, ki ga ta pot proizvede. Klient
        // ga nese naprej v `product_catalogue_submissions`; brez njega je
        // sporna skupna stevilka nepreverljiva.
        return json({ result, groundingSources, provenance: { modelVersion } });
      }

      case "body_fat_estimate": {
        const rawImages = payload.images && payload.images.length > 0
          ? payload.images
          : (payload.image ? [payload.image] : []);
        if (rawImages.length === 0) {
          return json(
            {
              error: "At least one image is required for body fat estimation.",
            },
            400,
          );
        }
        const validated = validateImages(rawImages);
        if ("error" in validated) return json({ error: validated.error }, 400);

        const { result, modelVersion } = await generateJson({
          budget,
          images: validated.images,
          promptText: bodyFatPrompt(payload.biometrics, payload.userNote),
          temperature: 0.2,
        });
        return json({ result, provenance: { modelVersion } });
      }

      case "dream_physique": {
        const currentRaw = payload.currentImages &&
            payload.currentImages.length > 0
          ? payload.currentImages
          : (payload.image ? [payload.image] : []);
        if (currentRaw.length === 0) {
          return json({ error: "Current physique image is required." }, 400);
        }
        const targetRaw =
          payload.targetImages && payload.targetImages.length > 0
            ? payload.targetImages
            : (payload.targetImage ? [payload.targetImage] : []);
        if (targetRaw.length === 0) {
          return json(
            { error: "At least one target/dream physique image is required." },
            400,
          );
        }
        const validatedTarget = validateImages(targetRaw, maxImages - 1);
        if ("error" in validatedTarget) {
          return json({ error: validatedTarget.error }, 400);
        }
        const validatedCurrent = validateImages(
          currentRaw,
          maxImages - validatedTarget.images.length,
        );
        if ("error" in validatedCurrent) {
          return json({ error: validatedCurrent.error }, 400);
        }

        // Vrstni red je pomemben: najprej trenutna postava, nato ciljna.
        const allImages = [
          ...validatedCurrent.images,
          ...validatedTarget.images,
        ];

        const generated = await generateJson({
          budget,
          images: allImages,
          promptText: dreamPhysiquePrompt(payload.biometrics, payload.userNote),
          temperature: 0.2,
        });
        const result = normalizeDreamPhysiqueResult(generated.result);
        const response = json({
          result,
          privacy: {
            consentVersion: dreamPhysiqueConsentVersion,
            processor: "Google Gemini",
            imagesPersistedByHerculex: false,
          },
          provenance: { modelVersion: generated.modelVersion },
        });
        response.headers.set("Cache-Control", "no-store");
        return response;
      }

      case "physique_checkin": {
        // Counts and poses were checked by validateRequestImages.
        const baselineRaw = payload.baselineImages ?? [];
        const currentRaw = payload.currentImages ?? [];
        const validatedBaseline = validateImages(
          baselineRaw,
          maxCheckinImagesPerSet,
        );
        if ("error" in validatedBaseline) {
          return json({ error: validatedBaseline.error }, 400);
        }
        const validatedCurrent = validateImages(
          currentRaw,
          maxCheckinImagesPerSet,
        );
        if ("error" in validatedCurrent) {
          return json({ error: validatedCurrent.error }, 400);
        }

        // Order matters: baseline photos first, then the current ones.
        const generated = await generateJson({
          budget,
          images: [...validatedBaseline.images, ...validatedCurrent.images],
          promptText: physiqueCheckinPrompt(
            {
              ...(payload.checkinContext ?? {}),
              baselineCount: validatedBaseline.images.length,
              currentCount: validatedCurrent.images.length,
              baselinePoses: baselineRaw.map((p) => p.pose ?? "unspecified"),
              currentPoses: currentRaw.map((p) => p.pose ?? "unspecified"),
            },
            payload.userNote,
          ),
          temperature: 0.2,
          systemInstruction: coachingCore,
        });
        const result = normalizePhysiqueCheckinResult(generated.result);
        const response = json({
          result,
          privacy: {
            consentVersion: dreamPhysiqueConsentVersion,
            processor: "Google Gemini",
            imagesPersistedByHerculex: false,
          },
          provenance: {
            modelVersion: generated.modelVersion,
            knowledgeVersion: KNOWLEDGE_VERSION,
          },
        });
        response.headers.set("Cache-Control", "no-store");
        return response;
      }

      case "rambler_food": {
        const text = payload.text?.trim() || payload.userNote?.trim() || "";
        const photos = validateImages(payload.images ?? [], maxFoodPhotos);
        if ("error" in photos) return json({ error: photos.error }, 400);
        const { result, modelVersion } = await generateJson({
          budget,
          images: photos.images,
          promptText: ramblerFoodPrompt(text, payload.mealKey, {
            photoCount: photos.images.length,
            mealSlots: payload.mealSlots,
          }),
          temperature: 0.1,
        });
        return json({ result, provenance: { modelVersion } });
      }

      case "program_brief": {
        if (
          !payload.profileInputs || typeof payload.profileInputs !== "object"
        ) {
          return json({ error: "profileInputs is required." }, 400);
        }
        const skills = selectProgrammingSkills(payload.profileInputs);
        const generated = await generateJson({
          budget,
          images: [],
          promptText: programBriefPrompt(
            payload.profileInputs,
            payload.userNote,
          ),
          temperature: 0.2,
          systemInstruction: [coachingCore, programmingSkillInstruction(skills)]
            .join("\n\n"),
        });
        const result = normalizeProgramBriefResult(generated.result);
        validateBriefAgainstProfile(result, payload.profileInputs);
        return json({
          result,
          provenance: {
            modelVersion: generated.modelVersion,
            knowledgeVersion: KNOWLEDGE_VERSION,
            programmingSkillsVersion: PROGRAMMING_SKILLS_VERSION,
            programmingSkills: skills.map((skill) => skill.id),
          },
        });
      }

      case "weekly_report": {
        if (!weeklyFacts) {
          return json({ error: "facts is required." }, 400);
        }
        const generated = await generateJson({
          budget,
          images: [],
          promptText: weeklyReportPrompt(weeklyFacts),
          temperature: 0.3,
          systemInstruction: weeklyReportSystemInstruction(),
        });
        const result = normalizeWeeklyReportResult(
          generated.result,
          weeklyFacts,
        );
        return json({
          result,
          provenance: {
            modelVersion: generated.modelVersion,
            knowledgeVersion: KNOWLEDGE_VERSION,
          },
        });
      }

      case "labs_report": {
        if (!labsFacts) return invalidInput("facts is required.");
        const generated = await generateJson({
          budget,
          images: [],
          promptText: labsPrompt(labsFacts),
          temperature: 0.2,
        });
        return json({
          result: normalizeLabsResult(generated.result),
          provenance: { modelVersion: generated.modelVersion },
        });
      }

      case "sleep_coach": {
        if (!sleepCoachFacts) return invalidInput("facts is required.");
        // A reply the guard refuses is written once more, inside the same
        // quota unit: the member did nothing wrong and the limit is small.
        let refusal: GeminiFailure | null = null;
        for (let attempt = 0; attempt < 2; attempt++) {
          const generated = await generateJson({
            budget,
            images: [],
            promptText: sleepCoachPrompt(sleepCoachFacts),
            temperature: 0.3,
            systemInstruction: sleepCoachSystemInstruction(),
          });
          try {
            return json({
              result: normalizeSleepCoachResult(
                generated.result,
                sleepCoachFacts,
              ),
              provenance: { modelVersion: generated.modelVersion },
            });
          } catch (error) {
            if (!(error instanceof GeminiFailure) || error.status !== 422) {
              throw error;
            }
            refusal = error;
          }
        }
        throw refusal;
      }

      default:
        return invalidInput("Unsupported Herculex AI analysis kind.");
    }
  } catch (error) {
    // Anything that is not already typed failed while reading the model's
    // reply (a normalizer refusing it).
    const failure = error instanceof GeminiFailure
      ? error
      : incompleteResponse();
    console.error("gemini-analyze failed", {
      requestId: budget.requestId,
      kind: payload.kind,
      code: failure.code,
      attempts: budget.attempts,
      durationMs: budget.now() - budget.startedAt,
      ...(error instanceof GeminiFailure ? {} : { error: String(error) }),
    });
    return json({
      error: failure.message,
      code: failure.code,
      retryable: failure.retryable,
      requestId: budget.requestId,
      retryAfterSeconds: failure.retryAfterSeconds,
    }, failure.status);
  }
}

function invalidInput(message: string): Response {
  return json(
    { error: message, code: "invalid_input", retryable: false },
    400,
  );
}

function incompleteResponse(): GeminiFailure {
  return new GeminiFailure(
    "invalid_response",
    "Herculex AI returned an incomplete response. Your input is kept; please try again.",
    502,
    true,
  );
}

/** Inputs besides photos that a kind cannot work without. */
function missingInputError(payload: GeminiRequest): string | null {
  const filled = (value: unknown) =>
    typeof value === "string" && value.trim().length > 0;
  switch (payload.kind) {
    case "barcode_product":
      return filled(payload.barcode) ? null : "Barcode is required.";
    case "rambler_food":
      return filled(payload.text) || filled(payload.userNote) ||
          (Array.isArray(payload.images) && payload.images.length > 0)
        ? null
        : "Describe the food or add a photo.";
    case "program_brief":
      return payload.profileInputs && typeof payload.profileInputs === "object"
        ? null
        : "profileInputs is required.";
    case "workout_plan_text":
      if (!filled(payload.text)) return "Workout text is required.";
      return payload.text!.trim().length <= maxWorkoutTextChars
        ? null
        : "That text is too long. Paste one workout at a time.";
    default:
      return null;
  }
}

/** Validates image counts, types, sizes and poses before quota is spent. */
export function validateRequestImages(payload: GeminiRequest): string | null {
  const check = (images: unknown, limit: number): string | null => {
    if (!Array.isArray(images)) return "Image is required.";
    const result = validateImages(images, limit);
    return "error" in result ? result.error : null;
  };
  const listOrSingle = (list?: GeminiImage[], single?: GeminiImage) =>
    list && list.length > 0 ? list : single ? [single] : [];

  switch (payload.kind) {
    case "physique_checkin": {
      for (const images of [payload.baselineImages, payload.currentImages]) {
        if (!Array.isArray(images) || images.length < 1) {
          return "Baseline and current photos are required.";
        }
        const error = check(images, maxCheckinImagesPerSet);
        if (error) return error;
      }
      // Older app versions send no pose at all.
      const poses = (images?: GeminiImage[]) =>
        (images ?? []).flatMap((image) =>
          image.pose === undefined ? [] : [image.pose]
        );
      const baseline = poses(payload.baselineImages);
      const current = poses(payload.currentImages);
      if ([...baseline, ...current].some((pose) => !checkinPoses.has(pose))) {
        return "Each photo pose must be front, side or back.";
      }
      // Only the current set is one photo per pose: a new goal stores every
      // starting photo as "front".
      if (new Set(current).size !== current.length) {
        return "Each current photo needs a different pose.";
      }
      return null;
    }
    case "dream_physique": {
      const current = listOrSingle(payload.currentImages, payload.image);
      const target = listOrSingle(payload.targetImages, payload.targetImage);
      if (current.length === 0) return "Current physique image is required.";
      if (target.length === 0) {
        return "At least one target/dream physique image is required.";
      }
      return check([...current, ...target], maxImages);
    }
    case "body_fat_estimate": {
      const images = listOrSingle(payload.images, payload.image);
      if (images.length === 0) {
        return "At least one image is required for body fat estimation.";
      }
      return check(images, maxImages);
    }
    case "food_photo": {
      // Old apps send one `image`; newer ones send `images` (and the first
      // photo as `image` too, so a server that predates `images` still works).
      const photos = listOrSingle(payload.images, payload.image);
      if (photos.length === 0) return "Image is required.";
      return check(photos, maxFoodPhotos);
    }
    case "rambler_food": {
      // Photos are optional here: the meal can be described in words only.
      if (!payload.images || payload.images.length === 0) return null;
      return check(payload.images, maxFoodPhotos);
    }
    case "workout_plan_photo": {
      // Screenshots only ever come as a list; there is no legacy single field.
      if (!payload.images || payload.images.length === 0) {
        return "Image is required.";
      }
      return check(payload.images, maxWorkoutPhotos);
    }
    case "nutrition_label":
    case "exercise_identification":
    case "supplement_photo":
    case "barcode_product": {
      const result = validateImage(payload.image);
      return "error" in result ? result.error : null;
    }
    default:
      return null;
  }
}

/** Consent and the closed aggregate contract, both checked before quota. */
export function prepareLabsReportRequest(
  payload: GeminiRequest,
): { facts: Record<string, unknown> } | { error: string } {
  if (
    payload.privacyConsent?.granted !== true ||
    payload.privacyConsent.version !== labsConsentVersion
  ) {
    return { error: "Confirm the current Labs AI privacy notice first." };
  }
  const facts = sanitizeLabsFacts(payload.facts);
  return facts ? { facts } : { error: "Labs facts are missing or invalid." };
}

// Dream Physique is the only image workflow whose output can later influence
// programming. Validate and whitelist its response here instead of trusting a
// model-generated object. This also strips any accidental training-experience
// inference before the response reaches the app.
export function normalizeDreamPhysiqueResult(
  raw: Record<string, unknown>,
): Record<string, unknown> {
  // The programming profile augments the visual analysis; it must never turn
  // an otherwise usable comparison into a failed request. Gemini can omit a
  // nested rationale or uncertainty even when the required comparison fields
  // are complete. The client already treats this profile as optional and
  // offers the user normal program controls without it.
  let programmingProfile: Record<string, unknown> | null = null;
  try {
    programmingProfile = normalizeProgrammingProfile(raw.programmingProfile);
  } catch (error) {
    console.warn(
      "Ignoring incomplete Dream Physique programming profile",
      String(error),
    );
  }

  // Older clients consume the compact `musclePriorities` list while newer
  // prompts may return only the canonical `programmingProfile` list. Keep the
  // wire contract stable by deriving the compact list from the validated
  // profile when Gemini omits the legacy field.
  const rawLegacyPriorities = Array.isArray(raw.musclePriorities)
    ? raw.musclePriorities
    : programmingProfile?.musclePriorities;
  if (!Array.isArray(rawLegacyPriorities) || rawLegacyPriorities.length === 0) {
    throw new Error(
      "Dream Physique response has no usable muscle priorities. Ask Gemini to return musclePriorities or programmingProfile.musclePriorities.",
    );
  }
  const musclePriorities = rawLegacyPriorities.map((item) => {
    const value = objectValue(item, "legacy muscle priority");
    const priority = requiredPriority(value.priority);
    const group = typeof value.group === "string" && value.group.trim()
      ? value.group
      : typeof value.muscleId === "string" && value.muscleId.trim()
      ? muscleGroupLabel(value.muscleId)
      : null;
    const focus = typeof value.focus === "string" && value.focus.trim()
      ? value.focus
      : typeof value.rationale === "string" && value.rationale.trim()
      ? value.rationale
      : null;
    return {
      group: requiredString(group, "muscle priority group"),
      priority,
      focus: requiredString(focus, "muscle priority focus"),
    };
  });

  return {
    // Preserve the established client contract while only returning known
    // fields. In particular, experience-level guesses are never forwarded.
    estimatedMonths: requiredNumber(raw.estimatedMonths, "estimatedMonths"),
    timeframeRange: requiredString(raw.timeframeRange, "timeframeRange"),
    weightChangeKg: requiredNumber(raw.weightChangeKg, "weightChangeKg"),
    leanMuscleGainKg: requiredNumber(
      raw.leanMuscleGainKg,
      "leanMuscleGainKg",
    ),
    fatLossKg: requiredNumber(raw.fatLossKg, "fatLossKg"),
    targetBfPercent: requiredNumber(raw.targetBfPercent, "targetBfPercent"),
    currentEstimatedBf: requiredNumber(
      raw.currentEstimatedBf,
      "currentEstimatedBf",
    ),
    musclePriorities,
    nutritionStrategy: requiredString(
      raw.nutritionStrategy,
      "nutritionStrategy",
    ),
    trainingAdvice: requiredString(raw.trainingAdvice, "trainingAdvice"),
    overallAssessment: requiredString(
      raw.overallAssessment,
      "overallAssessment",
    ),
    targetAestheticStyle: requiredString(
      raw.targetAestheticStyle,
      "targetAestheticStyle",
    ),
    ...(programmingProfile != null ? { programmingProfile } : {}),
    ...optionalBfConfidence(raw),
  };
}

function optionalBfConfidence(
  raw: Record<string, unknown>,
): Record<string, unknown> {
  const out: Record<string, unknown> = {};
  const min = raw.currentBfRangeMin;
  const max = raw.currentBfRangeMax;
  if (
    typeof min === "number" && typeof max === "number" &&
    Number.isFinite(min) && Number.isFinite(max) &&
    min >= 3 && max <= 70 && min <= max
  ) {
    out.currentBfRangeMin = min;
    out.currentBfRangeMax = max;
  }
  if (
    raw.assessmentConfidence === "low" ||
    raw.assessmentConfidence === "medium" ||
    raw.assessmentConfidence === "high"
  ) {
    out.assessmentConfidence = raw.assessmentConfidence;
  }
  return out;
}

function stripPercentages(text: string): string {
  return text
    .replace(/\d+(?:[.,]\d+)?\s*(?:%|per\s?cent|percent)/gi, "")
    .replace(/%/g, "")
    .replace(/\s+/g, " ")
    .trim();
}

// Whitelists the check-in evidence. Percentages are stripped from free text
// and unknown keys (percent, probability, experienceLevel...) are dropped.
export function normalizePhysiqueCheckinResult(
  raw: Record<string, unknown>,
): Record<string, unknown> {
  const band = objectValue(raw.directionBand, "directionBand");
  let low = requiredNumber(band.low, "directionBand.low");
  let high = requiredNumber(band.high, "directionBand.high");
  low = Math.max(-1, Math.min(1, low));
  high = Math.max(-1, Math.min(1, high));
  if (low > high) [low, high] = [high, low];

  const confidence = raw.confidence === "low" ||
      raw.confidence === "medium" || raw.confidence === "high"
    ? raw.confidence
    : "low";

  const reason = stripPercentages(requiredString(raw.reason, "reason"))
    .slice(0, 280).trim();
  if (reason.length === 0) throw new Error("Missing reason.");

  const limitations = Array.isArray(raw.limitations)
    ? raw.limitations
      .filter((item): item is string => typeof item === "string")
      .map((item) => stripPercentages(item).slice(0, 160).trim())
      .filter(Boolean)
      .slice(0, 3)
    : [];

  return { directionBand: { low, high }, confidence, reason, limitations };
}

function normalizeProgrammingProfile(
  raw: unknown,
): Record<string, unknown> | null {
  if (!raw || typeof raw !== "object" || Array.isArray(raw)) return null;
  const profile = raw as Record<string, unknown>;
  const schemaVersion = requiredNumber(
    profile.schemaVersion,
    "programmingProfile.schemaVersion",
  );
  if (!Number.isInteger(schemaVersion) || schemaVersion !== 1) {
    throw new Error("Unsupported Dream Physique programming profile version.");
  }

  const overallConfidence = confidenceValue(
    profile.overallConfidence,
    "programmingProfile.overallConfidence",
  );
  if (
    !Array.isArray(profile.musclePriorities) ||
    profile.musclePriorities.length === 0
  ) {
    throw new Error("Dream Physique programming profile has no priorities.");
  }

  const structuredPriorities = profile.musclePriorities.map((item) => {
    const value = objectValue(item, "programming muscle priority");
    const muscleId = requiredString(value.muscleId, "muscleId");
    if (!canonicalProgrammingMuscleIds.has(muscleId)) {
      throw new Error(`Unknown canonical muscle id: ${muscleId}`);
    }
    return {
      muscleId,
      priority: requiredPriority(value.priority),
      confidence: confidenceValue(value.confidence, "priority confidence"),
      rationale: requiredString(value.rationale, "priority rationale"),
      uncertainties: stringArray(value.uncertainties, "priority uncertainties"),
    };
  });

  return {
    schemaVersion,
    overallConfidence,
    musclePriorities: structuredPriorities,
    uncertainties: stringArray(
      profile.uncertainties,
      "programmingProfile.uncertainties",
    ),
  };
}

// Herculex AI's program design brief (Phase 27, `program_brief` kind). This
// is the server-side first line of the D-02 two-tier defense — the Dart
// `ProgramBrief.fromJson` parser (plan 27-03) is the authoritative gate the
// app actually trusts; this function exists so a malformed/hallucinated
// brief never even leaves the server. Every enum field is checked against a
// canonical id Set and the whole brief is rejected (thrown, never returned)
// on the first miss — no field is ever silently defaulted.
export function normalizeProgramBriefResult(
  raw: Record<string, unknown>,
): Record<string, unknown> {
  const splitType = requiredString(raw.splitType, "splitType");
  if (!canonicalSplitTypeIds.has(splitType)) {
    throw new Error(`Unknown splitType: ${splitType}`);
  }

  const periodizationModel = requiredString(
    raw.periodizationModel,
    "periodizationModel",
  );
  if (!canonicalPeriodizationModelIds.has(periodizationModel)) {
    throw new Error(`Unknown periodizationModel: ${periodizationModel}`);
  }

  if (!Array.isArray(raw.dayRoles) || raw.dayRoles.length === 0) {
    throw new Error("Program brief has no dayRoles.");
  }
  const dayRoles = raw.dayRoles.map((item) => {
    const value = objectValue(item, "program brief day role");
    const role = requiredString(value.role, "dayRoles[].role");
    if (!canonicalDayStressRoleIds.has(role)) {
      throw new Error(`Unknown dayRoles[].role: ${role}`);
    }
    const dayIndex = requiredNumber(value.dayIndex, "dayRoles[].dayIndex");
    if (!Number.isInteger(dayIndex) || dayIndex < 0 || dayIndex > 6) {
      throw new Error(
        "Program brief day indices must be whole numbers from 0 to 6.",
      );
    }
    return {
      dayIndex,
      role,
      focus: requiredString(value.focus, "dayRoles[].focus"),
      rationale: requiredString(value.rationale, "dayRoles[].rationale"),
    };
  });

  if (
    !Array.isArray(raw.musclePriorities) || raw.musclePriorities.length === 0
  ) {
    throw new Error("Program brief has no musclePriorities.");
  }
  if (new Set(dayRoles.map((day) => day.dayIndex)).size !== dayRoles.length) {
    throw new Error("Program brief contains duplicate day indices.");
  }
  const musclePriorities = raw.musclePriorities.map((item) => {
    const value = objectValue(item, "program brief muscle priority");
    const muscleId = requiredString(value.muscleId, "muscleId");
    if (!canonicalProgrammingMuscleIds.has(muscleId)) {
      throw new Error(`Unknown canonical muscle id: ${muscleId}`);
    }
    return {
      muscleId,
      priority: requiredPriority(value.priority),
      confidence: confidenceValue(value.confidence, "priority confidence"),
      rationale: requiredString(value.rationale, "priority rationale"),
      uncertainties: stringArray(
        value.uncertainties,
        "priority uncertainties",
      ),
    };
  });

  let trainingPreferences: Record<string, unknown> | undefined;
  if (raw.trainingPreferences !== undefined && raw.trainingPreferences !== null) {
    const value = objectValue(
      raw.trainingPreferences,
      "program brief training preferences",
    );
    const focus = requiredString(value.focus, "trainingPreferences.focus");
    if (!canonicalTrainingFocusIds.has(focus)) {
      throw new Error(`Unknown trainingPreferences.focus: ${focus}`);
    }
    const technique = requiredString(
      value.isolationTechnique,
      "trainingPreferences.isolationTechnique",
    );
    if (!canonicalIsolationTechniqueIds.has(technique)) {
      throw new Error(
        `Unknown trainingPreferences.isolationTechnique: ${technique}`,
      );
    }
    trainingPreferences = {
      focus,
      isolationTechnique: technique,
      rationale: requiredString(
        value.rationale,
        "trainingPreferences.rationale",
      ),
    };
  }

  return {
    splitType,
    periodizationModel,
    dayRoles,
    musclePriorities,
    phaseIntent: requiredString(raw.phaseIntent, "phaseIntent"),
    ...(trainingPreferences ? { trainingPreferences } : {}),
  };
}

const maxWeeklyReportFactsChars = 8000;
const maxWeeklyReportSummaryChars = 700;
const maxWeeklyReportSuggestionChars = 300;

/// Weekly report (Phase 29, RPT-02): the corpus segments that ground the
/// narrative. Programming is deliberately excluded - the report never
/// prescribes training.
export function weeklyReportSystemInstruction(): string {
  return [coachingCore, nutrition, recovery].join("\n\n");
}

/// Facts must be a plain object no larger than 8000 serialized characters.
/// Checked before any prompt is built or model call is made (T-29-10).
export function isValidWeeklyReportFacts(
  facts: unknown,
): facts is Record<string, unknown> {
  if (!facts || typeof facts !== "object" || Array.isArray(facts)) return false;
  try {
    return JSON.stringify(facts).length <= maxWeeklyReportFactsChars;
  } catch {
    return false;
  }
}

/// WR-04/WR-05: validates and re-sanitises the facts of a weekly_report
/// request. Runs before the quota call so a bad request costs nothing.
export function prepareWeeklyReportRequest(
  payload: { facts?: unknown },
): { error: string; status: number } | { facts: Record<string, unknown> } {
  if (!isValidWeeklyReportFacts(payload.facts)) {
    return { error: "facts is required.", status: 400 };
  }
  const facts = sanitizeWeeklyReportFacts(payload.facts);
  if (!facts) {
    return { error: "facts is invalid.", status: 400 };
  }
  return { facts };
}

/// Structural gate for the weekly report narrative (T-29-12). Throws on the
/// first deviation; the Dart client parser remains the authoritative gate.
export function normalizeWeeklyReportResult(
  raw: Record<string, unknown>,
  facts?: Record<string, unknown>,
): { summary: string; suggestions: string[] } {
  const summary = requiredString(raw.summary, "summary");
  if (summary.length > maxWeeklyReportSummaryChars) {
    throw new Error(
      `summary exceeds ${maxWeeklyReportSummaryChars} characters.`,
    );
  }
  if (
    !Array.isArray(raw.suggestions) || raw.suggestions.length < 2 ||
    raw.suggestions.length > 3
  ) {
    throw new Error("suggestions must be an array of 2 to 3 strings.");
  }
  const suggestions = raw.suggestions.map((item, index) => {
    const text = requiredString(item, `suggestions[${index}]`);
    if (text.length > maxWeeklyReportSuggestionChars) {
      throw new Error(
        `suggestions[${index}] exceeds ${maxWeeklyReportSuggestionChars} characters.`,
      );
    }
    return text;
  });
  // WR-05: every number must occur in the facts the model was given.
  if (facts) assertNumbersInFacts(summary, suggestions, facts);
  return { summary, suggestions };
}

function objectValue(value: unknown, label: string): Record<string, unknown> {
  if (!value || typeof value !== "object" || Array.isArray(value)) {
    throw new Error(`Invalid ${label}.`);
  }
  return value as Record<string, unknown>;
}

function requiredString(value: unknown, label: string): string {
  if (typeof value !== "string" || value.trim().length === 0) {
    throw new Error(`Missing ${label}.`);
  }
  return value.trim();
}

function requiredNumber(value: unknown, label: string): number {
  if (typeof value === "number" && Number.isFinite(value)) return value;
  if (typeof value === "string" && value.trim().length > 0) {
    const parsed = Number(value);
    if (Number.isFinite(parsed)) return parsed;
  }
  {
    throw new Error(`Missing ${label}.`);
  }
}

function muscleGroupLabel(muscleId: string): string {
  return muscleId
    .split("_")
    .filter(Boolean)
    .map((part) => part.charAt(0).toUpperCase() + part.slice(1))
    .join(" ");
}

function confidenceValue(value: unknown, label: string): number {
  const confidence = requiredNumber(value, label);
  if (confidence < 0 || confidence > 1) {
    throw new Error(`${label} must be between 0 and 1.`);
  }
  return confidence;
}

function requiredPriority(value: unknown): string {
  const priority = requiredString(value, "priority");
  if (!programmingPriorities.has(priority)) {
    throw new Error(`Invalid programming priority: ${priority}`);
  }
  return priority;
}

function stringArray(value: unknown, label: string): string[] {
  if (!Array.isArray(value) || value.some((item) => typeof item !== "string")) {
    throw new Error(`Invalid ${label}.`);
  }
  return value.map((item) => (item as string).trim()).filter(Boolean);
}

// ── Kvota ──────────────────────────────────────────────────────────────

/// Steje klic v `public.ai_usage` prek `ai_usage_bump` (migracija 0021,
/// na kind-scoped naslednik 0018-ove razlicice) in pove, ali je dovoljen.
///
/// Steje se PRED klicem na Gemini. Ce bi steli po uspehu, bi bila kvota
/// obvod za vsakogar, ki zna sprozati zahtevke, ki padejo — zato neuspesen
/// klic uporabnika stane eno enoto. To je namerno.
///
/// D-13: ce RPC ne uspe (baza nedosegljiva, ne-200 odgovor), poskusimo se
/// enkrat; ce odpovesta oba poskusa, zahtevek zavrnemo (fail CLOSED) za
/// vseh 8 vrst brez izjeme. To obrne prejsnjo fail-open odlocitev iz
/// 0018 — izpad stetja ne sme vec pomeniti brezplacnih klicev.
export async function bumpUsage(
  userId: string,
  kind: string,
  limit: number,
): Promise<
  { allowed: boolean; used: number; limit: number } | { error: string }
> {
  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!supabaseUrl || !serviceRoleKey) {
    return {
      error: "Herculex AI usage tracking is not configured on the server.",
    };
  }

  for (let attempt = 0; attempt < 2; attempt++) {
    try {
      const response = await fetch(
        `${supabaseUrl}/rest/v1/rpc/ai_usage_bump`,
        {
          method: "POST",
          headers: {
            "Content-Type": "application/json",
            "apikey": serviceRoleKey,
            "Authorization": `Bearer ${serviceRoleKey}`,
          },
          body: JSON.stringify({
            p_user_id: userId,
            p_kind: kind,
            p_daily_limit: limit,
          }),
          signal: AbortSignal.timeout(5000),
        },
      );

      if (!response.ok) {
        console.warn("ai_usage_bump failed", {
          attempt,
          status: response.status,
          body: await response.text(),
        });
        continue;
      }

      // RPC vrne jsonb `{allowed, used, limit}`. Preverjati je treba
      // `body.allowed`, ne `body !== false` — objekt ni nikoli `false`, zato
      // bi taksno preverjanje vedno reklo "dovoljeno".
      const body = await response.json();
      return {
        allowed: body?.allowed !== false,
        used: Number(body?.used ?? 0),
        limit: Number(body?.limit ?? limit),
      };
    } catch (error) {
      console.warn("ai_usage_bump threw", { attempt, error: String(error) });
    }
  }

  return {
    error:
      "Herculex AI usage tracking is unavailable. Please try again shortly.",
  };
}

// ── Validacija slik ────────────────────────────────────────────────────

function validateImage(
  raw: GeminiImage | undefined,
): ValidImage | { error: string } {
  const mimeType = raw?.mimeType;
  const data = raw?.data;
  if (!mimeType || !data) {
    return { error: "Image is required." };
  }
  if (!["image/jpeg", "image/png", "image/webp"].includes(mimeType)) {
    return { error: "Unsupported image type." };
  }
  if (data.length > maxImageBase64) {
    return { error: "Image is too large. Compress it before uploading." };
  }
  return { mimeType, data };
}

function validateImages(
  raw: GeminiImage[],
  limit = maxImages,
): { images: ValidImage[] } | { error: string } {
  if (raw.length > limit) {
    return { error: `At most ${limit} images are allowed.` };
  }
  const images: ValidImage[] = [];
  for (const img of raw) {
    const validated = validateImage(img);
    if ("error" in validated) return { error: validated.error };
    images.push(validated);
  }
  return { images };
}

// ── Gemini ─────────────────────────────────────────────────────────────

async function generateJson({
  budget,
  images,
  promptText,
  temperature,
  systemInstruction,
}: {
  budget: GenerationBudget;
  images: ValidImage[];
  promptText: string;
  temperature: number;
  systemInstruction?: string;
}): Promise<{ result: Record<string, unknown>; modelVersion: string }> {
  const { text, modelVersion } = await generate({
    budget,
    images,
    promptText,
    temperature,
    responseMimeType: "application/json",
    systemInstruction,
  });
  let parsed: unknown;
  try {
    parsed = JSON.parse(text);
  } catch {
    throw incompleteResponse();
  }
  if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
    throw incompleteResponse();
  }
  return { result: parsed as Record<string, unknown>, modelVersion };
}

/// Ovije prosto besedilo v REST obliko `system_instruction` (snake_case,
/// sosednji kljuc `contents`-u). Vrne `undefined`, ce ni kaj vbrizgati — noben
/// od 8 obstojecih `kind`-ov tega se ne pocne (D-04); ta funkcija samo dokazuje
/// pot, ki jo bo Faza 27+ uporabila za injekcijo `knowledge_base.ts` segmentov.
export function buildSystemInstruction(
  text?: string,
): { parts: { text: string }[] } | undefined {
  if (!text) return undefined;
  return { parts: [{ text }] };
}

export async function generate({
  budget = new GenerationBudget(),
  images,
  promptText,
  temperature,
  responseMimeType,
  tools,
  systemInstruction,
  maxAttempts,
}: {
  budget?: GenerationBudget;
  maxAttempts?: number;
  images: ValidImage[];
  promptText: string;
  temperature: number;
  responseMimeType?: string;
  tools?: Record<string, unknown>[];
  systemInstruction?: string;
}): Promise<
  { text: string; groundingSources: string[]; modelVersion: string }
> {
  const parts: Record<string, unknown>[] = [{ text: promptText }];
  for (const img of images) {
    parts.push({
      inline_data: { mime_type: img.mimeType, data: img.data },
    });
  }

  // Retries, the backup model and the deadline live in gemini_transport.ts.
  const { root: rawRoot, modelVersion } = await requestGemini({
    primaryModel: geminiModel,
    fallbackModel: geminiFallbackModel,
    apiKey: geminiApiKey ?? "",
    budget,
    maxAttempts,
    bodyForModel: (model) =>
      JSON.stringify({
        contents: [{ parts }],
        // `response_mime_type` (strukturirani JSON nacin) in search-grounding
        // `tools` se na tem API-ju izkljucujeta — klicatelji podajo eno ali
        // drugo, nikoli obojega (glej generateGroundedJson).
        ...(tools ? { tools } : {}),
        ...(systemInstruction
          ? { system_instruction: buildSystemInstruction(systemInstruction) }
          : {}),
        generationConfig: {
          // Gemini 4 ignores sampling settings, rejects out-of-range ones and
          // Google asks for them to be left out.
          ...(model.startsWith("gemini-4") ? {} : { temperature }),
          // `low` is accepted by both default models; `minimal` is not. Left
          // out, Gemini 4 would think at `high`.
          ...(/^gemini-[34]/.test(model)
            ? { thinkingConfig: { thinkingLevel: "low" } }
            : {}),
          ...(responseMimeType
            ? { response_mime_type: responseMimeType }
            : {}),
        },
      }),
  });

  // The provider's JSON is checked field by field below.
  // deno-lint-ignore no-explicit-any
  const root = rawRoot as any;
  const candidate = root?.candidates?.[0];
  const answer = candidate?.content?.parts;
  const text = Array.isArray(answer)
    ? answer
      .filter((part) => part?.thought !== true)
      .filter((part) => typeof part?.text === "string")
      .map((part) => part.text)
      .join("")
    : "";
  if (text.trim().length === 0) {
    // Prazen odgovor je skoraj vedno varnostni filter, ne okvara. Razlog
    // je v `finishReason`, in brez njega v logu se ugiba.
    console.warn("gemini empty response", {
      requestId: budget.requestId,
      finishReason: candidate?.finishReason ?? "unknown",
    });
    throw incompleteResponse();
  }

  // Poraba tokenov v log. `ai_usage` steje klice, ne tokenov, in dokler ne
  // ves, kateri `kind` porabi koliko, ne ves, kaj te AI dejansko stane.
  const usage = root?.usageMetadata;
  if (usage) {
    console.log("gemini usage", {
      requestId: budget.requestId,
      model: modelVersion,
      prompt: usage.promptTokenCount,
      output: usage.candidatesTokenCount,
      total: usage.totalTokenCount,
    });
  }

  return {
    text,
    groundingSources: extractGroundingSources(candidate),
    modelVersion,
  };
}

/// Izlusci URL-je, ki jih je grounded iskanje dejansko prebralo.
function extractGroundingSources(candidate: unknown): string[] {
  try {
    // deno-lint-ignore no-explicit-any
    const chunks = (candidate as any)?.groundingMetadata?.groundingChunks;
    if (!Array.isArray(chunks)) return [];
    const urls: string[] = [];
    for (const chunk of chunks) {
      const uri = chunk?.web?.uri;
      if (typeof uri === "string" && uri.startsWith("http")) urls.push(uri);
    }
    // Zgornja meja: to gre v `submissions.payload` in ni razloga, da bi
    // ena oddaja nosila deset kilobajtov URL-jev.
    return urls.slice(0, 10);
  } catch {
    return [];
  }
}

/// Grounded iskanje za `barcode_product`: `tools` in strukturirani JSON
/// nacin se izkljucujeta, zato tu prosimo za grounded prosto besedilo z
/// izrecnim navodilom za ograjen JSON in ga izluscimo. Ce grounding odpove
/// ali besedilo ne vsebuje parsljivega JSON-a, pade nazaj na ungrounded
/// strukturiran klic, ki raje vrne `{"found": false}` kot ugiba.
async function generateGroundedJson({
  budget,
  image,
  promptText,
}: {
  budget: GenerationBudget;
  image: ValidImage;
  promptText: string;
}): Promise<
  {
    result: Record<string, unknown>;
    groundingSources: string[];
    modelVersion: string;
  }
> {
  try {
    const { text, groundingSources, modelVersion } = await generate({
      budget,
      // One try with search; the second is kept for the plain lookup.
      maxAttempts: 1,
      images: [image],
      promptText,
      temperature: 0.1,
      tools: [{ google_search: {} }],
    });
    const parsed = extractJsonObject(text);
    if (parsed) return { result: parsed, groundingSources, modelVersion };
    throw new Error("Grounded response did not contain valid JSON.");
  } catch (error) {
    // Both calls draw on the same two attempts. A rejected server key fails
    // the same way twice, and a spent budget leaves nothing to fall back with.
    if (error instanceof GeminiFailure) {
      if (error.code === "configuration" || budget.attempts >= 2) throw error;
    } else if (budget.attempts >= 2) {
      throw incompleteResponse();
    }
    console.error(
      "Grounded barcode lookup failed, falling back",
      String(error),
    );
    const { result, modelVersion } = await generateJson({
      budget,
      images: [image],
      promptText:
        `${promptText}\n\nIf you cannot identify this product, return exactly {"found": false} instead of guessing.`,
      temperature: 0.1,
    });
    // Namerno prazno: ungrounded odgovor NIMA virov, in prazen seznam je
    // bolj posten kot seznam, ki izgleda, kot da je bil preverjen.
    return { result, groundingSources: [], modelVersion };
  }
}

function extractJsonObject(text: string): Record<string, unknown> | null {
  const fenced = text.match(/```(?:json)?\s*([\s\S]*?)```/i);
  const candidate = fenced ? fenced[1] : text;
  const start = candidate.indexOf("{");
  const end = candidate.lastIndexOf("}");
  if (start === -1 || end === -1 || end <= start) return null;
  try {
    const parsed = JSON.parse(candidate.slice(start, end + 1));
    if (parsed && typeof parsed === "object" && !Array.isArray(parsed)) {
      return parsed as Record<string, unknown>;
    }
  } catch {
    // neveljaven JSON — null spodaj
  }
  return null;
}
