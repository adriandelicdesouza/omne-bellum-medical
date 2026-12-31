# Blood loss

How fast he bleeds in version 0.4, and which numbers have a source. **Version 0.5 replaces the model described
here with a simulated circulation: see [physiology.md](physiology.md).** The sources below still apply.

## What it does

- A wound loses a share of his blood each second. The share falls as his pressure falls.
- Small bleeds clot, faster under a dressing. A cut artery does not stop by itself.
- Every man differs a little in how much loss he bears.
- Past about four tenths lost he passes out; past a half he dies.
- The monitor's heart rate and blood pressure follow the amount lost.

## What it gives

Median over seeded hits of 800 J, nothing done for him:

| Wound | Passes out after | Dies after |
|---|---|---|
| Thigh artery | 2.7 min | 5.8 min |
| Upper arm artery | 6 min | 13 min |
| Forearm artery | 10 min | 23 min |
| Neck artery | 1.2 min | 2.7 min |
| Great vessel in the chest | 0.8 min | 1.6 min |
| Heart | 0.9 min | 2 min |
| Liver | 5.6 min | more than an hour |
| Gut, or flesh of the thigh | does not | more than an hour |

Hits that kill at once by shock are left out.

## Sourced

These figures come from search summaries and the listed pages. The papers were **not read in full**.

- Blood loss classes (under 15%, 15 to 30, 30 to 40, over 40% lost), and what heart rate and pressure do in each:
  the advanced trauma life support table, as given at <https://carepatron.com/files/hemorrhagic-shock-classification-table.pdf>.
- A femoral artery wound can bleed a man out very fast: <https://pubmed.ncbi.nlm.nih.gov/17334183/>.
- Most potentially survivable battlefield deaths are from bleeding: Eastridge et al. 2012,
  <https://pubmed.ncbi.nlm.nih.gov/23192066/>.
- People differ a lot in how much loss they bear: Convertino et al. 2016.
- Wannberg et al. 2026 give median survival of 75 to 192 minutes by injury, for people who reached hospital alive.
  Our field times are far shorter and are **not** taken from it.

## Guessed

Every rate, the clotting speed, how flow falls with pressure, the spread between men, the times in the table above,
and the rules for standing up (who can, and fainting on rising).

The game has its own copy of the old, much faster rates. Carry these over when it takes the addon.
