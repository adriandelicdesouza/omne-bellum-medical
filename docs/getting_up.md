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

## Guessed

The score, how urge, pain, trust and resolve add up, every time in `will.gd`, the reflex's gains, the muscle
strengths, and the body's weights and sizes. He moves as this body and this score make it pay to move, which is not
the same as how a wounded man moves.
