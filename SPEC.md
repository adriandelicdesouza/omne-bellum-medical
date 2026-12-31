# Omne Bellum medical system: spec

Draft 2, 31 December 2026. Written against `omne-bellum` at `bc21b3e` (v1.5.0-rc.11). Nothing here is built yet.

## 1. Goal

**A highly detailed simulation of a wounded body, in Omne Bellum's own art style, built as its own system.**

A wound is a problem to solve, not a health bar. What the bullet did decides what helps, who can do it, how long
there is, and what the man is worth afterwards. The same wound matters in the fight, after the fight, and in the
country war.

**Not in this spec:** illness, infection, food, sleep, stress and skills. Those belong to the planned "self" system.
No surgery in the fight itself. Damage is repaired behind the line, by hand (see 6.3).

**Reference.** [Trauma Lab](https://traumalab.itch.io/trauma-lab) sets the level of detail: wounds tracked through skin,
muscle, bone and organs, brain injury and posturing, drugs, surgical tools, a look inside the body. We take the depth of
the simulation only. No code, art or sound of theirs, and no sandbox for hurting a captive: here every injury comes
from the war and every action is care.

### 1.1 Its own system

- Its own repository and directory, `omne-bellum-medical`, a Godot 4.8 project that runs by itself.
- The system is an addon, `addons/omne_medical/`. The game takes it in and feeds it wounds; it knows nothing about
  squads, AI or the country.
- **In:** the bullet path (`BodyModel.through`), blasts, falls, treatments, time.
- **Out:** condition (fit, hurt, down, dead), penalties (speed, aim, breath), words to show, events.
- A **test bench** scene: one casualty on a table or the ground. Shoot him with any weapon from any angle, apply any
  treatment, speed up or stop time, and switch on an inside view and every number. The numbers exist only here.

### 1.2 Look

It looks like the game, because it uses the game's soldier body, materials and light: the steep, detailed,
near-photographic view from above, and the same first-person arms up close. Wounds, blood, dressings, pallor and
posture are drawn on the body, so a casualty can be read without a panel. The inside view uses the same muted palette.
The settings switch that turns off blood and gore applies.

## 2. Rules that hold everywhere

1. **One record.** Wounds live on the man, not on the 3D figure (D10). The player and the AI follow the same rules (D3).
2. **Words and signs, no meters.** You learn a man's state by looking at him and checking him (D16).
3. **Pure rules in `scripts/core/`.** They run without a picture and are unit tested.
4. **Numbers are assumptions** until played, and marked so in code.
5. **Old saves load** (D20). New fields have defaults.

## 3. What the game has today

| Piece | Where | State |
|---|---|---|
| 17 body parts, organs, bones, arteries; bullets followed through the body | `body_model.gd` | Works. Keep. |
| Wounds, blood, pain, shock, fainting, death | `rifleman.gd` | Works. Extend. |
| Bandage, tourniquet, morphine, saline | `rifleman.gd`, `arms.json` | Anyone can use all four. A medic is only faster and carries more. |
| AI helps fallen comrades | `fight_mind.gd` | Treats where the man lies. Nobody is moved. |
| Older three-step model (basic, standard, elaborate) | `medical_model.gd` | Used by the older first-person game only. |
| Field hospital | `country_war.gd` | A flat 40% chance to save a man for one bandage. |
| Medical items: bandage, first aid kit, trauma kit, blood plasma | `item_catalog.gd` | The last three play no part in the soldier's battle. |

The gaps this spec closes:

- A dressing stops any bleeding for good, even from a cut artery in the chest.
- A tourniquet costs nothing however long it stays on.
- A man cannot be dragged or carried.
- Wounds vanish when the battle ends: `fight_handover.gd` records only who was lost.
- The country war and the battle use unrelated medical rules.

## 4. The wounded man

### 4.1 State

`blood` (1 to 0), `pain`, `shock` and `wounds[]` exist. Add:

- `breath` (1 to 0): falls with an untreated chest wound.
- `morphine_at`: when he last had a dose.

Each wound keeps `part, at, bleed, dressed, tied, bone, cut, organs, exit`, and gains `packed`, `sealed`,
`splinted` and `tied_at`.

### 4.2 Condition

| Condition | When | What he can do |
|---|---|---|
| Fit | No open wound | Everything |
| Hurt | Wounded, conscious | Fights and treats himself, with penalties |
| Down | Blood under 0.62, shock over 1.0, or breath under 0.3 | Nothing. Others can treat and move him |
| Dead | Blood under 0.45, breath at 0, or a killing hit | Nothing |

The first two thresholds for Down and the blood threshold for Dead are today's. Breath is new.

### 4.3 Kinds of wound

The kind is read from what `BodyModel.through` already reports. No new hit detection.

| Kind | Read from | Danger | What stops it in the field | Who |
|---|---|---|---|---|
| Flesh wound | none of the below | Slow bleed | Bandage | Anyone |
| Limb artery | `cut`, arm or leg | Down in seconds | Tourniquet. A bandage only halves the bleed | Anyone |
| Neck, groin or trunk artery | `cut`, elsewhere | Fast bleed, no tourniquet possible | Packing: stops neck and groin, leaves a quarter of the bleed in the trunk | Medic |
| Chest | `lung` in `organs` | Breath falls | Chest seal, one for each hole | Anyone seals; medic restores breath |
| Liver or gut | `organs` | Internal bleed | Nothing. A bandage stops half. Only hospital ends it | Hospital |
| Broken bone | `bone` | Cannot stand (leg), poor aim (arm), pain | Splint: he limps or aims again, at a penalty | Anyone |
| Spine | `spine` | Cannot walk | Nothing. Hospital, then discharged | Hospital |

Blast fragments and falls use `Rifleman.hurt`, which already makes a wound without a path.

At the elaborate level a bandage does nothing for a neck, groin or trunk artery. Below it, where there is no packing,
a bandage closes them.

### 4.4 Numbers

Today's bleed rates stay (blood per second: head 0.007, torso 0.011, arm 0.005, leg 0.008, then scaled by part,
energy and what was cut). A rifle wound to the trunk at full strength therefore leaves about 35 s before the man
is down and 50 s before he dies. That is short for a rescue, so test it first on the bench in step M1.

New, all assumptions:

| Value | Start at |
|---|---|
| Breath lost per unsealed chest hole | 0.008 a second |
| Breath regained once sealed, medic present | 0.02 a second |
| Tourniquet: pain starts to climb | after 5 min of battle |
| Tourniquet: limb lost (discharged) | still on after 2 country hours |
| Morphine: second dose inside 3 min | shock returns, breath drops by 0.3; a third kills |
| Internal bleed, after bandage | half the original rate, never below 0.001 |

The two-hour tourniquet figure is the one `medical_model.gd` already uses.

### 4.5 The physiology underneath

The body is simulated, not scored. Each casualty carries these, stepped ten times a second. A man with no wound costs
nothing, so a battle of a hundred stays cheap.

| Quantity | Healthy | Driven by |
|---|---|---|
| Blood volume | 5.0 L | Bleeding, outside and inside; plasma. Today's `blood` is this as a share |
| Heart rate | 75 /min | Rises with loss and pain, falls away near death |
| Blood pressure (systolic) | 120 mmHg | Holds, then drops once about 30% is lost |
| Breathing rate and oxygen | 14 /min, 98% | Lung holes, airway, blood loss, morphine |
| Core temperature | 37.0 °C | Blood loss, lying on wet or frozen ground; a blanket. Cold blood clots worse |
| Clotting | normal | Falls with cold and heavy loss; some small bleeds close by themselves while it lasts |
| Consciousness | alert | Alert, confused, responds to voice, responds to pain, unresponsive |
| Brain | unhurt | Direct hit, pressure from a bleed in the skull, too long without oxygen |

- **Organs** have their own damage from 0 to 1: brain (with the brainstem), spine, heart, each lung, liver, gut,
  spleen, kidneys, the main arteries, each bone. Spleen and kidneys are new to `BodyModel.INSIDE`.
- **Failures follow from each other.** Loss of blood lowers pressure, low pressure starves the brain, a starved brain
  stops breathing. A chest hole can build pressure until the heart cannot fill (needle and chest seal).
- **Airway.** An unconscious man on his back can choke. Rolling him to the recovery position or placing a tube clears it.
- **Heart stopped.** Compressions keep the brain alive for a while; they cannot replace lost blood.
- **Signs, so you can read him:** pallor, blue lips, sweat, shaking, fast or gasping breathing, confused speech,
  stiff posturing of arms and legs with severe brain injury.
- **Lasting harm:** brain damage from going without oxygen stays on the soldier's record.

Every rate and threshold here is a first value to be checked against medical sources in step M2, and cited in code.

## 5. Treatment

| Action | Item | Seconds (medic ×0.6) | Effect |
|---|---|---|---|
| Check | none | 3 | Says in words what is wrong and what he needs |
| Bandage | bandage | 4 | See 4.3 |
| Tourniquet | tourniquet | 3 | Limb bleed cut to 6%, as today |
| Splint | none (rifle or stick) | 8 | See 4.3 |
| Chest seal | first aid kit | 5 | Closes one hole |
| Pack | trauma kit, medic only | 10 | See 4.3 |
| Morphine | first aid kit | 2 | Pain to 0, shock ×0.35, as today |
| Plasma | blood plasma, medic only | 7 | Blood +0.30, as saline does today |

- Treatment stops if the helper is hit or lets go, and the item is not spent.
- A man can treat his own limbs and trunk front. He cannot pack or give himself plasma.
- `saline` becomes `blood_plasma`, so the battle and the stores name the same thing.
- Kits are filled from the base's stores through the items above, and what is used is taken from the country's
  stock, as ammunition already is.

### 5.1 More actions

| Action | Where | Effect |
|---|---|---|
| Recovery position | anywhere | Keeps the airway open |
| Airway tube | medic | Keeps it open while carried |
| Needle decompression | medic | Relieves pressure in the chest |
| Compressions | anyone, continuous | Buys time when the heart stops |
| Tranexamic acid | medic | Slows bleeding that cannot be reached, if given early |
| Blanket | anyone | Stops him cooling |

## 6. Moving casualties and higher care

### 6.1 Moving

| Way | Helpers | Speed | Helper can |
|---|---|---|---|
| Drag | 1 | 0.8 m/s | Use his pistol |
| Carry | 1 | 1.4 m/s, stamina drains | Nothing |
| Stretcher (needs one at an aid post) | 2 | 2.0 m/s | Nothing |

An **aid post** is a dugout or a marked point behind the line. A man brought there counts as evacuated: he is out
of the battle and survives it, unless an internal bleed or breath kills him before he arrives.

### 6.2 Aid post and hospital

At the aid post a medic can repair what the field cannot: tie off an artery, stitch, give whole blood. At the field
hospital surgery ends internal bleeding and sets bones. Both do it as in 6.3, and the outcome depends on the man's
state on arrival.

### 6.3 Repairing damage

Field care stops damage. Repair undoes it, step by step, on the casualty's own body in the inside view. Each step
needs a tool and takes time while he goes on bleeding, so the order matters.

| Damage | Steps | Where | Done badly or late |
|---|---|---|---|
| Bullet or fragment left in | Open, find it, draw it out, clean, close | Aid post | Infection later, once the self system has illness |
| Torn artery | Clamp above, tie off or suture, release and watch | Aid post (limbs), hospital (trunk) | Bleeds again; a limb starved too long is lost |
| Holed lung | Drain, suture, re-inflate | Hospital | Breath stays short for good |
| Liver or gut | Open the belly, pack, suture or cut out, close | Hospital | He dies of the internal bleed |
| Broken bone | Set it, fix it, cast | Aid post (simple), hospital | Limps or aims badly for longer |
| Bleed in the skull | Open the skull, drain | Hospital | Brain damage that stays |
| Wound in the flesh | Clean, stitch | Aid post | Opens again on exertion |

- Instruments: scalpel, clamp, forceps, suture, drain, saw, plaster. Anaesthetic is needed, or shock climbs.
- You do the steps yourself when you treat as a medic or surgeon; otherwise the computer does them, with a chance of
  mistakes that falls with its skill.
- **Never repaired:** the spinal cord, dead brain tissue, a lost limb.
- Repair is followed by recovery days (section 7). It does not return a man to the fight at once.

## 7. After the battle

This replaces "everyone still alive is fine". Each wounded man gets one outcome:

| Outcome | Who | Effect |
|---|---|---|
| Back at once | Flesh wounds, dressed | Fights again |
| Recovering | Other wounds | Off the rolls for 0.5 to 5 country days |
| Discharged | Spine, limb lost | Leaves the army. A casualty, not a death |
| Dies | Still bleeding or short of breath with no way to hospital | A death |

- How long: 0.5 days for a deep flesh wound, 2 for a bone or an artery, 5 for chest or belly.
- A field hospital with medics halves the time and treats six at once, as docs/11 says. Without one, double it.
- Internal bleeds need a hospital the man can reach, or he dies.
- The soldier's record keeps `wounds` and `fit_at_sec`, both empty by default.
- In battles the computer resolves, roll the same outcomes from a table. Tune it so that the share who die matches
  today's balance, then change balance on purpose if wanted.

## 8. The computer's soldiers

Order of work for a medic: stop fast bleeding, then breath, then pain and blood. Among casualties, take the one
who dies soonest and can still be saved.

- Under fire a helper drags the man to cover first and only ties a tourniquet on the spot.
- Riflemen treat themselves, tie and bandage others nearby, and fetch or call for the medic.
- Smoke before crossing open ground to a casualty.
- A man who is down and conscious calls out, so others learn of him the way they learn of enemies (D12).

## 9. The player

- `F` on a comrade does the most urgent thing you can do for him, as today. Hold `F` to check him first.
- `5` to `8` stay: bandage, tourniquet, morphine, plasma. Splint, seal, pack, drag and carry go on a short list
  on `F`, so no new keys are needed.
- While down, you may wait for help or go on as another man, as you can today.
- A casualty card in words appears only while checking: "Left thigh, artery, bleeding hard. Right hand, bandaged."

## 10. Realism setting

`medical_realism_level` already exists.

| Level | Rules |
|---|---|
| Basic | Any bandage stops any bleed. No breath, bones mend with the bandage. Wounds do not carry over |
| Standard | Bleeding, tourniquets, broken bones, carry over. No breath or packing |
| Elaborate | Everything above |

## 11. Build order

Each step runs and is tested on its own. Test expectations are worked out by hand, not copied from the code.

| Step | Builds | Done when |
|---|---|---|
| M0 | The project, the addon, the test bench with the game's soldier body | You can shoot the casualty on the bench and see where the bullet went |
| M1 | Wound kinds, bleeding, tourniquet, packing, realism levels | A thigh artery kills despite bandages and stops with a tourniquet |
| M2 | Physiology: volume, pulse, pressure, breathing, airway, temperature, consciousness, organs, drugs | Blood loss, chest wound and choking each play out as worked by hand |
| M3 | Signs on the body and the inside view, in the game's look | A tester names what is wrong from the body alone |
| M4 | The game takes the addon in: fight, player keys, AI triage | Existing game tests pass; a medic reaches the most urgent man first |
| M5 | Drag, carry, stretcher, aid post | A man dragged in and treated survives |
| M6 | Surgery (6.3): instruments and steps on the bench, then at aid post and hospital | A torn thigh artery can be clamped and sutured, and he keeps the leg |
| M7 | After battle: recovery, discharge, death, supplies, computer-resolved outcomes | An old save loads; simulated wars still reach an ending |

`medical_model.gd` stays as it is for the older game.

## 12. To decide

Each has a default, so building can start without an answer.

1. **Speed of bleeding out.** Keep today's (default), or slow it so rescues are more common?
2. **Default realism.** Standard, as the setting has it now (default), or Elaborate?
3. **How the game takes the system in.** A copy of the addon at a tagged version (default), or a git submodule.

## References

- [TCCC guidelines](https://health.mil/Reference-Center/Publications/2015/04/29/Tactical-Combat-Casualty-Care-Guidelines), the military order of care: bleeding, airway, breathing, circulation.
- [ACE3 medical system](https://ace3.acemod.org/wiki/feature/medical-system) (Arma 3) and [Squad health management](https://squad.fandom.com/wiki/Health_Management), for comparison. No code, text or assets are taken from either.
