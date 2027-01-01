# Papers on getting up, weakness and going limp

Searched and read on 1 January 2027. Everything here is told in our own words. "Read" says how much of each was
actually read: **most** or **full** means the paper itself, **abstract** means only its summary, and **search** means
only what a search engine said about it, which is weak ground to build on.

## How people get up

| Paper | Read | What it says | What it means for him |
|---|---|---|---|
| Burton, Hill, Davey, Ng, Williams 2023, *Int J Environ Res Public Health* 20(4):3507, [PMC9958992](https://pmc.ncbi.nlm.nih.gov/articles/PMC9958992/) | full | 20 adults over 65. 12 sat up first, 4 went by sitting on one side, 4 rolled over. Mean 6.4 s (4.3 to 12.5); rolling over was slowest. Hips bent 89 to 97 degrees at most, knees 118 to 129. | His three ways, and his 6 to 9 s, are within what people do. |
| Stutzenberger, Whited 2025, *Geriatrics* 10(5):119, [PMC12452367](https://pmc.ncbi.nlm.nih.gov/articles/PMC12452367/) | full | 34 adults, mean age 69. Half rose by one knee, 32% from hands and knees, 18% rolled forward. 4.7 s on average. Rising by one knee asks more of hip and ankle; rising from a chair asks more of the knee (about 1.1 to 1.3 Nm per kg). Some could not rise without their hands. | One knee should stay his commonest way. For 75 kg the knee figure is about 80 to 100 Nm a leg, so a man at half of our 150 Nm is near the edge. |
| Alexander, Ulbrich, Raheja, Channer 1997, *J Am Geriatr Soc* 45:564, [doi](https://doi.org/10.1111/j.1532-5415.1997.tb03088.x) | search | Healthy old people take about twice as long as the young, and residents of sheltered housing two to three times as long again. Many of those cannot rise; they did best from lying on one side, with furniture to hold. | It is right that some weak men cannot rise. Those who can should be slower. |
| Ulbrich, Raheja, Alexander 2000, *J Am Geriatr Soc* 48:1626 | search | Ten positions on the way up. Weaker people keep hands and legs on the floor for longer, which probably spares the legs. | Weak men should lean on their hands. |

## Teaching a body to get up

| Paper | Read | What it says | What it means for him |
|---|---|---|---|
| Tao, Wilson, Gou, van de Panne 2022, *Learning to Get Up*, SIGGRAPH, [arXiv 2205.00307](https://arxiv.org/abs/2205.00307). Code is public; its licence was not checked and none of it is used. | full | Train strong first, then take strength away a little at a time, and only once he manages; then slow it down. Starting at 40 to 60% strength mostly fails, often stuck kneeling. | We mixed weak men in at random. We should weaken him step by step. |
| He, Dong, Chen, Gupta 2025, *Learning Getting-Up Policies for Real-World Humanoid Robots* (HumanUP), [arXiv 2502.12152](https://arxiv.org/abs/2502.12152) | most | First find any way up under loose rules, then copy it eight times slower under strict rules on smoothness and effort. Doing both at once failed. In their simulation the three-stage training of Tao et al. got up as often but was far jerkier. Rolling from front to back worked 94% of the time in this version of the paper. | Get strength right first, and be strict about smoothness in a second stage. |
| Huang and others 2025, *Learning Humanoid Standing-up Control across Diverse Postures* (HoST), RSS, [arXiv 2502.08378](https://arxiv.org/abs/2502.08378) | most | An upward pull early in training that fades as he manages, a limit on effort that tightens the same way, and separate judges for separate aims. Without the pull it failed on flat ground. | We already use a fading pull. A tightening limit is the same idea as Tao et al. |
| Frezzato, Tangri, Andrews 2022, *Computer Graphics Forum* 41(8):207 | search | Getting up learned from recorded movement. | Not used: he learns without recordings. |

## Going limp

| Paper | Read | What it says | What it means for him |
|---|---|---|---|
| Watt, Callaway, Williams 2022, *Med Biol Eng Comput* 60:2133, [PMC9293810](https://pmc.ncbi.nlm.nih.gov/articles/PMC9293810/) | most | Thirteen studies of relaxed living spines. Bending forward is easy at first and stiffens steadily: in one study from about 0.4 Nm per degree in the first quarter of the range to 2.8 in the last. Bending sideways ends stiffer, about 5. | His back is nearly free and then meets a hard stop. It should stiffen on the way. |
| Riener, Edrich 1999, *J Biomech* 32:539, [PubMed](https://pubmed.ncbi.nlm.nih.gov/10327008/) | abstract | Ten healthy people. How much a relaxed hip, knee or ankle resists follows steep curves and depends a good deal on how the joints next to it are bent, as some muscles cross two joints. | The same for his legs, but the summary gives no figures. |
| Whittington, Silder, Heiderscheit, Thelen 2007, *Gait Posture* 27:628, [PMC2505349](https://pmc.ncbi.nlm.nih.gov/articles/PMC2505349/) | full | Twenty young adults, relaxed legs moved by hand. Resistance rises as an exponential curve. Stretching the front of the hip in walking gives up to about 0.88 Nm per kg, a third of all the turning force there. | A limp hip bent backward should resist strongly, some 65 Nm at 75 kg, and do so gradually. |
| Lempert, Bauer, Schmidt 1994, *Ann Neurol* 36:233, [PubMed](https://pubmed.ncbi.nlm.nih.gov/8053660/) | abstract | 56 filmed faints in healthy people. 42 were complete, 12 s on average; 90% of those had jerks; eyes mostly stayed open. | A faint is short, with a few jerks. It says nothing of which way people fall. |
| Shmuely and others 2018, *Neurology* 90:e1339, [PubMed](https://pubmed.ncbi.nlm.nih.gov/29549227/) | abstract | 65 filmed faints on a tilt table. Muscle tone was lost in every one; 51% had a few jerks (usually about 2) and 65% a spell of stiffness in the arms. | Going fully limp is right. A few jerks, or arms briefly stiff, would be true to life. |

## Blood loss and low oxygen

| Paper | Read | What it says | What it means for him |
|---|---|---|---|
| Hill, Vingren, Burdette 2013, *Appl Physiol Nutr Metab* 38:551, [PubMed](https://pubmed.ncbi.nlm.nih.gov/23668764/) | abstract | After giving 450 mL of blood, time to exhaustion fell 19% at two hours and 7% at two days; the most oxygen they could use fell 15%, then 10%. Short, hard effort was not affected. | Modest blood loss should cost stamina, not strength. |
| Review of exercise after blood donation, [PMC5118378](https://pmc.ncbi.nlm.nih.gov/articles/PMC5118378/) | search | Peak oxygen uptake and time to exhaustion fall for a day or two. | The same. |
| Smith, Hudson, Raven 1987, *Med Sci Sports Exerc* 19:436, [PubMed](https://pubmed.ncbi.nlm.nih.gov/3683149/) | abstract | Eight men with blood drawn down into their legs. Relaxed, 75% came near to fainting; with their muscles tensed at 5 or 10% of full strength, none did. | A bleeding man who tenses his legs should hold out longer than one who stands slack. |
| Review of muscle in low oxygen, [PMC7226965](https://pmc.ncbi.nlm.nih.gov/articles/PMC7226965/) | search | Endurance falls; the strength of a single effort hardly does, though others dispute that. | Low oxygen should tire him sooner rather than make him weak at once. |

## What was not found or could not be read

- Nothing measured maximal strength after blood loss. How weak bleeding makes him stays our own assumption.
- Nothing gave the least strength needed to rise from a floor.
- Nothing described which way a fainting person falls or how the knees give.
- The University of Michigan library (Alexander 1997, Ulbrich 2000) asks for proof of being human, and so did PubMed
  for the same two. Both were tried twice or by another way and left there.
