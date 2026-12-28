# Apple Watch redesign

Approved by the founder on 2026-12-28 ("I like it … create the plan"), with one correction: tile text must stay inside the coloured tile.

- Clickable design: https://claude.ai/artifact/PqJyZBogaEVgBNkDHeQRp8
- Source and pictures: `~/AMSSolutions/watch-design-2026-12-28/` (`gen.py` holds every size and colour)

Goal: the founder and Martin use Herculex on the watch instead of any other fitness app.

## Look

- Drawn at 184 × 224 pt (44 mm). Other sizes scale by `min(width / 184, height / 224)`.
- Space Grotesk for titles and numbers, Manrope for the rest. Smallest text 11 pt.
- Black background, tiles `#161E2E`, blue `#0A84FF`, deep blue `#0063CC`, secondary text `#CBD5E1`, green `#30D158`, red `#FF453A`, amber `#FF9F0A`, purple `#BF5AF2`, cyan `#64D2FF`.
- Own concept, never Hevy's layout: the workout is a weight stack. Column = exercise, block = set.

## Do a set

- Back top left, options top right, set blocks with arrows for previous and next set.
- Weight: number, drawing, sliding strip, an arrow at each end. One arrow tap = 0.25 kg. Slow swipe or crown = 0.25 kg per step; fast = whole equipment steps (2.5 kg, dumbbell 2 kg). Barbell never under 20 kg.
- Reps: arrow at each end = 1 rep, or tap the number next to it.
- While a value changes, the number and drawing take over the top for 0.9 s. The strip does not move, so repeated taps land. Log set stays tappable.
- Bottom: live heart rate, then Log set with "Last time 30 × 9".
- Logging starts the rest. Editing an old set does not.

## Weight colours

One solid weight that grows, against the member's best 1RM on that exercise:

| Share of best | Colour | |
| --- | --- | --- |
| under 50 % | blue `#0A84FF` | easy |
| 50–60 % | green `#30D158` | light |
| 60–70 % | yellow `#FFD60A` | medium |
| 70–78 % | orange `#FF9F0A` | working |
| 78–85 % | red `#FF453A` | heavy |
| 85–92 % | brown `#A5673A` | very heavy |
| 92–100 % | purple `#BF5AF2` | near best |
| over 100 % | black, white outline | new best |

No best yet: blue. An empty bar has no plates. Barbells also say the plates in words: "25 + 5 + 2.5 a side".

## Rest

Ring goes red, orange, yellow, green with the words Tired, Recovering (30 %), Almost ready (72 %). Last 5 seconds: "Ready?" for two seconds, then 3, 2, 1 with a full circle each second. +15 and "I'm ready".

## Options

Set style, Tools, Add a set, Swap exercise, Rest time, Note, RPE. RPE only when the phone's RPE switch is on. Below them, so nothing the watch can do today is lost: More details (mini-sets, bodyweight, chains, time, distance) and Remove exercise.

Notes are one tap: Felt easy, Felt heavy, Something hurt, Machine was taken.

## Finish

- Sets left: "12 sets not done" with Keep training, Finish, Discard (second tap confirms).
- Exercise added or swapped, or a set added: "Keep in Push A?" with Keep in routine and Just today. Never saved silently.
- Neither: straight to the result.

## Heart rate and result

- Live heart rate during sets and rest.
- Result on watch and phone: average, highest, graph over the workout.
- One workout saved in Apple Health, with heart rate and active energy.
- Heart rate stays on the device. It is not sent to the cloud.

## Home and the rest

- Home: today's workout, then three tiles (calories, readiness, water). During a workout the card shows sets done, time and heart rate.
- Food, protein, water, log food, Rambler, readiness, muscles, fasting and watch face as drawn.

## Your own version

- Phone page "My watch": live preview, drag tiles, show or hide, switches for heart rate, weight colours, automatic rest, ask to keep changes, RPE.
- Hold a tile on the watch: up, down, hide.
- Colours: "Same as phone" by default, or pick one. No pop-up.
- Weight, reps and Log set are fixed.
