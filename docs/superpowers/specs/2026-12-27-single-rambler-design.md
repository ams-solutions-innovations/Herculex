# One Rambler for words, voice and photos

Founder, 2026-12-27 (approved).

**Why:** a photo could not be explained, the Rambler took no photo, and one
request could only fill one meal.

**Goals:** one screen takes text, voice and up to three photos; named meals
land in their slots; foods already in the database use its numbers; reachable
from the Nutrition screen; a scanned barcode asks for the amount at once.

**Approaches:** (a) one Rambler for everything, chosen; (b) keep the photo
screen and add photos and meals to the Rambler, which leaves two places for
one job.

**How**
- `rambler_food` takes optional `images` and `mealSlots` and returns a
  `mealKey` per food. Additive: older apps keep working.
- Matching runs on the phone (`food_match.dart`), so it costs no AI call.
  Every word said must be in the food's name or brand. A longer name counts
  only if logged before, or if two or more words matched with one left over.
  Earlier AI estimates never count as database foods. The member can switch
  a match back to the estimate.
- The food search camera, the widget's Photo button and a recovered photo open
  the Rambler. The old photo screen stays for recipe ingredients only, so
  diary photos no longer get its meal rating.
