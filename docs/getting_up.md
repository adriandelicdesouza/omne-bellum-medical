# Getting up

How a man who is down gets back on his feet in version 0.6. Three parts, each in its own file:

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

## Guessed

The score, how urge, pain, trust and resolve add up, every time in `will.gd`, the reflex's gains, the muscle
strengths, and the body's weights and sizes. He moves as this body and this score make it pay to move, which is not
the same as how a wounded man moves.
