# What the trained networks change

[Replay a reversal](https://255bits.github.io/patchling-saltmere/play/networks/#turning-point) · [Run the army comparison](https://255bits.github.io/patchling-saltmere/play/networks/#teams) · [Inspect individual models](https://255bits.github.io/patchling-saltmere/play/networks/#impact) · [Training results](https://255bits.github.io/patchling-saltmere/play/networks/#training)

![A company converges on Bell Bridge](../web/images/formation.webp)

The browser loads [146,468 bytes of trained parameters](../edition/actors.bin) alongside the game. The [manifest](../edition/networks.json) gives every generator a name, byte offset, shape and digest. Inference happens inside the local simulation. No server decides where a unit moves.

## The 40 generators

| Count | Job | What to watch |
| ---: | --- | --- |
| 4 | A shared march policy and combat policy for each side | How the company approaches the objective and chooses attacks |
| 24 | A march, officer and escort specialist for each of eight field positions | Why different commanders and their troops react differently |
| 4 | A learned mixer for each shared policy | How much the team or the specialist contributes to each score |
| 1 | Terrain | The traversable routes and terrain that confront the armies |
| 1 | Flight | The drawn path and energy of a projectile |
| 1 | Director | How the camera frames an attack and its target |
| 5 | Outlooks | A forecast for the objective and for each of your four commanders |

Odin owns the clock, collision rules, legal choices, inventory and saves. On each tactical call it evaluates six observations with a learned latent particle. For each score, the gate assigns the specialist a share of `0.5 + 0.4 × gate`. The shared score fills the rest. A choice still has to be legal. The 64 latent particles per generator are stored alongside the weights.

The camera and projectile generators influence presentation. Compare [the two cameras](https://255bits.github.io/patchling-saltmere/media/director.mp4). A still, wide shot appears below the director’s view. The fighters, actions and timing are the same. To inspect the models directly, open [Director](https://255bits.github.io/patchling-saltmere/play/networks/#director) or [Flight](https://255bits.github.io/patchling-saltmere/play/networks/#flight) and compare the first volley. When your device requests reduced motion, both live cameras stay fixed. The paired recording still shows the director’s movements.

The five outlooks estimate later outcomes. The shop’s **Try before choosing** preview actually forks the current simulation. A forecast and an observed ending are different kinds of evidence.

## Train offline, then intervene

Python runs the same compiled game in Wasmtime. The driver collects simulated observations, fits generators with ParticleGAN, compares candidate bundles and checks the adopted parameters on separate starts. Older generators can survive a new fit. Prices are fitted offline and stored in the bundle. The game does not train or buy model calls in the browser.

In the public experiment, each of 2,700 starting positions was run four ways. Both armies saw the same starting party, terrain and equipment. Switching off one side zeroes its tactical scores while leaving the rules and the other systems in place. Each side has 16 tactical networks.

| Tactical setting | Player wins | Distinct final parties | Fallen allied commanders |
| --- | ---: | ---: | ---: |
| Both trained | 1,603 | 1,945 | 69 |
| Allied tactics off | 1,141 | 1,472 | 17 |
| Enemy tactics off | 2,095 | 1,482 | 43 |
| Both off | 1,574 | 126 | 0 |

The similar win totals in the first and last rows hide a large change in play. With both sides trained there were many more combinations of surviving HP, troops and deaths. Relative to disabling only allied tactics, training gained 942 wins and lost 480. The net gain of 462 came with more deaths.

There are also 33 single-model interventions per start, one for each tactical network and terrain. Together that is **2,700 × (4 + 33) = 99,900 scenario runs**. Each scenario can contain several battles. These are matched simulations, not independent player sessions. The smaller 54-start comparison runs fresh in the browser. The featured reversals are deliberately selected to make consequences visible.

## What still needs work

- In a separate 84-start test of each Twin Mills layout, one road won 64 times and the other 26. An overall win rate hides that gap.
- Of 216 paired gear trials, 48 changed the winner. In 23 the difference responsible for the flip appeared after the immediate comparison. A shop preview needs to say how far it looks ahead.
- More varied endings and better tactical scores cannot prove that people enjoy the game. Watch a player try to explain a defeat before adding more detail.

See the [matched survey](../edition/survey.json), [gear counts](../edition/gear.json), [layout and gameplay baseline](../edition/baseline.json) and [interactive study data](../edition/study.json). The loop can feed measured tradeoffs back into its next planning pass.

## Share a trained bundle

In a studio with a loaded game, run `./run.sh --save-networks` followed by `./run.sh --check-networks`. To reuse the published bundle without loading the whole game, copy the two files together under the digest printed in their manifest.

```bash
digest=$(sha256sum edition/actors.bin | cut -d' ' -f1)
mkdir -p "networks/$digest"
cp edition/actors.bin edition/networks.json "networks/$digest/"
NETWORK_LIBRARY="$digest" ./run.sh --check-networks
```

After setup, set `NETWORK_LIBRARY` to this digest for a new campaign, or to `none` for a clean fit. A fresh campaign still costs generation credits. The importer checks the byte count, layout, finite values and hashes. It carries forward learned parameters and particles and refits campaign-specific balance.
