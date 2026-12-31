# Circulation and breathing

How version 0.5 works out his blood, pressure and oxygen, and which numbers have a source. The code is
`addons/omne_medical/physiology.gd`.

## What it does

- His blood is a volume in litres (about 5, a little different for each man), made of red cells and plasma.
- The heart pumps what comes back to it, so output falls as he empties. A reflex speeds the heart and tightens
  the vessels to hold the pressure, until that is no longer enough.
- Each wound has an opening. Flow through it follows the pressure behind it (with the square root of it for a
  cut artery, in proportion for organs and small vessels). Dressings press against it; a tourniquet shuts it.
- Small flows clot. Organs clot more slowly, a cut artery not at all.
- Lungs load the blood with oxygen. A holed or bruised lung lets blood pass without picking any up.
- Haemoglobin thins when water moves into the vessels or plasma is run in: volume comes back, oxygen carriers do not.
- His brain's oxygen decides how awake he is. Too little for long enough, or a pressure that stays very low, kills.

## For other systems (stamina)

`casualty.body.state()` gives `saturation`, `haemoglobin`, `blood_litres`, `cardiac_output`, `oxygen_delivery`,
`oxygen_debt` (litres owed), `exertion`, `capacity` (0 to 1, how much strength he has) and `brain_oxygen`.
The host sets `casualty.body.exertion`. His muscles already read `capacity`.

## What it gives

A man left still with this share of his blood gone, after one minute:

| Gone | Left | Pulse | Pressure | Output |
|---|---|---|---|---|
| 0% | 5.0 L | 70 | 126/83 | 5.3 L/min |
| 15% | 4.3 L | 89 | 115/85 | 4.7 |
| 30% | 3.5 L | 124 | 104/85 | 4.1 |
| 40% | 3.0 L | 154 | 93/80 | 3.6 |
| 50% | 2.5 L | 116 | 36/30 | 1.4 |

Median over seeded hits of 800 J with nothing done for him:

| Wound | Down after | Dead after |
|---|---|---|
| Thigh artery | 2.8 min | 5.5 min |
| Upper arm artery | 6 min | 9 min |
| Forearm artery | 11 min | 14 min |
| Neck artery | 1.4 min | 4 min |
| Great vessel in the chest | 0.9 min | 3.4 min |
| Heart | 1 min | 3.5 min |
| Liver | 8.5 min | 12 min |
| Gut, or flesh of the thigh | does not | not within an hour |

Hits that kill at once by shock are left out.

## Sourced

- Under 15% lost: a small rise in pulse, no real change in pressure. 15 to 40%: pressure and pulse pressure fall
  and the pulse rises with the amount. Over 40% is life-threatening. Fluid can move from the tissues into the
  vessels at up to 1 L an hour: <https://cvphysiology.com/blood-pressure/bp031> (read in full). We use 0.6 L an hour.
- Pressure holds to about 20% lost, levels off between 35 and 45% and collapses near a mean of 40 to 45 mmHg, in
  another simulation (Pulse, checked by its authors against dog data): <https://pulse.kitware.com/md__hemorrhage.html>
  (main text read). Ours holds somewhat longer, to about 30%.
- The oxygen dissociation curve: Severinghaus 1979's formula. 1.34 mL of oxygen per gram of haemoglobin: Huefner's
  figure. Both are textbook values; the original papers were not opened.
- Blood loss classes: the advanced trauma life support table (see `docs/blood_loss.md`).

## Guessed

The model's form and every constant not named above: the reflex, the heart's filling curve, lung ventilation and
shunt, oxygen use and debt, how fast lack of oxygen kills, every wound's opening, clotting, the pressure of a
dressing, and so every time in the table. It is a small lumped model for a game, not a medical one.

## Not read

The Wannberg, Convertino and Eastridge papers in `docs/blood_loss.md` were still not read in full: the pages did not
open to me, and I did not work around that.
