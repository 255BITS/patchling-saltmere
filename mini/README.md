# A game loop in two short scripts

Can you make **every formation worth choosing**? Start with a tiny four-turn game, replay two patches, then play the result. The [bootstrap brief](bootstrap.sh) asks for a game. The [iteration brief](run.sh) asks for a better decision. The same [referee](lab.py) scores every version.

This is a teaching example with hand-written [practice patches](examples/). It uses the real Patchling CLI. For an edit recorded during the creation of Saltmere, [replay Odo’s fireball](../replay/motion.patch) or [try it in the browser](https://255bits.github.io/patchling-saltmere/#patch).

## Try it without a key

Use Bash, Git and Python 3.10 or later. From a fresh terminal, install Patchling in a virtual environment and enter `mini/`. The first two steps download code. Once installed, the example runs offline.

```bash
git clone --depth 1 https://github.com/255BITS/patchling-saltmere.git
cd patchling-saltmere
python3 -m venv .demo
. .demo/bin/activate
python -m pip install patchling==0.9.9
cd mini
./bootstrap.sh
python3 lab.py play
./run.sh
./run.sh
python3 lab.py play
```

Pick **Twin Mills** and **Fire Arrows** both times. The route tests range three times, then speed once. The formation scores `3 + 3 + 3 + 2 = 11` at first. After shifting one point from guard to range it scores `4 + 4 + 4 + 2 = 14`. Twelve wins. Spending that point also costs it a victory at Bell Bridge.

| Command | Bell Bridge winners | Twin Mills winners | Gull Abbey winners | Score |
| --- | --- | --- | --- | --- |
| [`./bootstrap.sh`](examples/start.patch) | All three | None | Outriders | 1/3 |
| [`./run.sh`](examples/tune-1.patch) | Shield Line, Outriders | Fire Arrows | Outriders | 2/3 |
| [`./run.sh`](examples/tune-2.patch) | Shield Line | Fire Arrows | Outriders | 3/3 |

## What counts as better?

1. **Set the rules.** Give each formation eight points across guard, range and speed. Each route tests one trait three times and another once.
2. **Measure the choice.** `python3 lab.py report` plays all nine matches. A formation earns one point if it is the only winner on at least one route. One dominant formation can earn at most one point.
3. **Ask for one change.** `run.sh` puts the report in the next prompt. By default the script loads a prepared proposal for that score. In live mode it sends the prompt and `game.json` to Patchling.
4. **Try it on a copy.** `patchling-apply --local-only` applies the proposal in a temporary directory. The referee rejects illegal stats, new rules, changed routes and edits to more than one formation. Only a higher score replaces the last game. At 3/3, the next run stops before requesting a proposal.

This score rewards specialization. It cannot tell you whether guessing the winner feels too easy. Play the result and choose your next test accordingly.

## Two endings from the same game

Try this without a key from `mini/` **after the first improvement**, at 2/3. The copy includes the accepted game. The only difference is the instruction for the last round.

```bash
cp -R . ../sprint
./run.sh
(cd ../sprint && FINISH=sprint ./run.sh)
```

The [usual finish](examples/tune-2.patch) gives Outriders **14** at Gull Abbey and **8** at Bell Bridge. Asking for the biggest winning margin selects the [sprint proposal](examples/sprint.patch). The same riders score **19** at the abbey but only **4** at the bridge. Both games score 3/3. Which one would you rather play? That answer is useful feedback for the next brief.

## Grow a different game

**Optional and paid.** The following uses your exported `OPENAI_API_KEY` and requires access to the configured author model. Set your spending limits first. Each `--live` call can spend credits, even when the proposal fails a check. The scripts never choose live mode on their own.

From `mini/` with the virtual environment still active, copy the source files into a new directory. Leave `game.json` behind to generate a new starting game.

```bash
mkdir ../convoy
cp bootstrap.sh run.sh lab.py ../convoy/
cd ../convoy
THEME="smuggling a convoy through a winter blockade" ./bootstrap.sh --live
python3 lab.py report
./run.sh --live
```

To **branch from a favorite game**, copy `game.json` too and skip bootstrap. Run `./run.sh --live` independently in each copy. You can steer the prompt toward two different solutions, for example protecting the weakest formation or curbing the strongest. Each candidate must pass the same checks. A newly generated game can already score 3/3. In that case, try a new brief or design a harder test. The included practice patches only describe the original example.

Only JSON moves into this game. Never execute a model’s proposed code in place of the referee. The [full studio](../docs/loop.md) uses separate build and browser checks for generated Odin source. Read the [full bootstrap](../bootstrap.sh) and [edition driver](../run.sh) before running them. **The full studio uses paid generation by default.**
