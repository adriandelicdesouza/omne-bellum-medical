# Getting up

How a man who is down gets back on his feet since version 0.6, with the use of his hands added after it. Three parts, each in its own file:

- **Whether and how: `bench/will.gd`.** Lying there, the urge to get up grows with his strength and shrinks with
  pain. When it is strong enough he tries. He picks a way (straight up, hands and knees first, over onto his front
  first, over onto his back first), with a leaning of his own and less liking for his arms when one is hurt. He puts
  his strength in over three and a half seconds, which is what others see first. If he strains for some seconds without getting any
  higher he trusts that way less and himself a little less, and either tries another way from where he is or lies
  back and rests, longer after each failure. If he goes over once he is up, he may try again.
- **With what movements: `bench/motor_net.gd`.** A small neural net, three layers, 132 numbers in, 23 out. Thirty
  times a second it gets what he feels (joints, which way is down, hands, feet, how strong each limb is) and what he
  is after, and answers with the angle each joint should pull toward. No pose and no order of steps is stored
  anywhere. Under it sits one reflex: on his feet, his ankles and hips press against a lean.
- **With what force: `bench/phys_body.gd`.** The answers become muscle torque on the physical body, never more than
  the strength he has left. Version 0.5 also lifted and turned him with a hidden force. That is gone: nothing acts on
  him but his muscles, his weight, what he touches and what strikes him. A test drops him through the air with his
  muscles working and checks that he falls exactly like a stone.

## How the net was trained

`tools/train`: `practice.gd` is a crowd of the same bodies in the same physics as the bench, `main.rs` the trainer
(proximal policy optimisation, <https://arxiv.org/abs/1707.06347>, written out with the standard library only),
`run.sh` starts both, `judge.gd` tries a finished net. It starts from random numbers. No recorded movement, no
outside data and no downloaded weights went in.

- Each try starts from however he happened to fall, from standing, or from somewhere he got to before.
- He is scored on how high his head and hips are, whether his weight is over his feet, and how still and easy he
  stands; he loses points for jerky or violent movement and for forcing a shoulder.
- **Help while learning.** At first he was pulled up by the chest with up to 0.8 of his weight, and the pull was taken
  away as he managed. This exists only in `practice.gd`. The idea is from work on teaching robots to
  stand up. I did not open a paper for it, so take that as background and not as a source.
- His strength, a bad limb, and shoves are varied, so that he learns to manage with less.

## By his hands

The net of 0.6 was never told to use his hands, and hardly did: of 71 men who got up in `judge.gd`, one leaned on
them. He swung his legs and arms instead. What changed:

- **Measuring it.** The engine does not tell the force at his hands, so `PhysBody.on_hands()` works out the least
  share of his weight they must bear from where he touches the ground and where his middle is. It is a lower bound
  for a man moving slowly, not a reading.
- **Score.** Weight on his hands and a chest pushed up earn points, standing earns more if he came up that way, and
  throwing his legs up costs points.
- **Stages.** That alone did not change his habit. He learned it when the practice led him onto his front, onto hands
  and knees, and onto his feet, going on from his front only once he was on it. He is told what to reach, not how.
- **Will.** With sound arms he prefers the ways over hands and knees, and goes on from there only with weight on his
  hands. With a bad arm he may still go straight up.

In the bench's body, 80 men with flesh wounds or a blow to the head: all got up at the first try, and 78 leaned on
their hands for half a second or more, with about half his weight on them at the most. In `judge.gd`, 20 men each:
17 up at full strength, 16 at three quarters, none at a little over half. His joints are past their range by 10
degrees for 0.4 to 0.9% of the time. His thighs go up to about 110 degrees apart as he rises, which people's do not.

## One foot forward

In 0.6.1 he rose by spreading his legs: feet 1.13 m apart sideways for the middle man of 100. People do not. In a
study of 20 healthy adults of 66 to 81 rising from the floor (Burton et al. 2023, Int J Environ Res Public Health
20(4):3507) 12 sat up first, 4 went by sitting to the side and 4 rolled over, and some went on over hands and knees or
one knee. That gave the places he practises getting to; no recorded movement was used. What it took:

- **Places.** Two more goals for the net, sitting up, and one knee with the other foot flat. Six ways (`PATHS` in
  `practice.gd`) string them together.
- **Which foot.** From hands and knees both sides feel alike to him, and the net treats left and right alike, so it
  could not choose. The goal now says which foot, and `will.gd` picks the stronger leg.
- **Worth.** Each place is worth more than any before it, and resting anywhere else is worth little.
- **Drills.** Some tries start on one knee, or partly there, and end soon after he loses it. In whole tries he was out
  of the kneel in half a second and learned nothing of it. The start moves back toward hands and knees as he manages.
- **Legs.** Feet more than 0.30 m apart sideways, or a thigh far out to the side, cost points all the way up.

Then a second round, on what still looked wrong in 0.6.2:

- **Feet.** Face down, a foot held up off the ground costs points. On hands and knees one was up 86% of the time. Now
  it is 2 to 4% at full strength.
- **Ways.** `will.gd` also sits up first, which the net could already do.
- **The widest moment** was no longer the rise but the swing over onto hands and knees, with his hips 0.3 m up, just
  where the cost of wide legs began. It now begins lower.
- **His speed.** `PhysBody.drift()` counted each part's spin twice, which fed his balance reflex a slightly wrong
  speed. The test that he falls like a stone caught it.

Then a third, on the weak and on lying still:

- **Weak men** get more of the practice: 40% of the harder tries are at 0.5 to 0.72 of full strength. In `judge.gd`,
  40 men by each of three ways, 66 of 120 get up at 0.65 (46 before) and 8 at 0.55 (5 before). A net from before the
  last polish had 29 at 0.55, but only 108 of 120 at full strength, where this one has 116.
- **Lying on his face** he keeps his shins down (`pain_motion.gd`), except with a jolt or as he claws along. A knee was
  bent over 45 degrees 77% of the time. Now it is 6%.
- **Not solved:** about one in eight whose strength goes halfway up ends in a heap on his heels, not flat. He sits
  stacked on the end stops of his hips and back. Stops that give let him down, but folded some backs far past their range.

Then a fourth, in 0.6.3, after reading more papers ([research/getting_up.md](research/getting_up.md)):

- **Strength taken away step by step.** Half of the harder tries are near one low strength, which goes down a little
  each time he manages and up when he does not. 1500 rounds trying new things, then 600 of polish. In `judge.gd` 60 of
  120 rise at 0.55, 103 at 0.65 and 117 at full strength.
- **A back that stiffens.** A limp back now resists more and more toward its end, 47 Nm there, from measurements of
  relaxed living spines. 24 of 294 men ended propped up when their strength went partway, and 57 of 294 without it.

`tools/trials.gd`, 100 men with flesh wounds or a blow to the head: all got up at the first try and stayed up, and none
went down in between. Feet 0.33 m apart sideways for the middle man, 0.50 m at worst. 54 went by hands and knees,
34 sat up first and 12 rolled over.

## Guessed

The score, how urge, pain, trust and resolve add up, every time in `will.gd`, the reflex's gains, the muscle
strengths, and the body's weights and sizes. He moves as this body and this score make it pay to move, which is not
the same as how a wounded man moves.
