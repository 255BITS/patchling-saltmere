"""Fixed rules for the four-turn example. Only game.json can change."""
import json
from pathlib import Path
import sys

GAME = Path("game.json")
TRAITS = ("guard", "range", "speed")
TARGET = 12


def require(condition, message):
    if not condition:
        raise SystemExit(message)


def read(path):
    require(path.is_file() and not path.is_symlink() and path.stat().st_size <= 8192,
            "Expected a small game.json. Start with ./bootstrap.sh")
    game = json.loads(path.read_text(encoding="utf-8"))
    require(type(game) is dict and game.keys() == {"title", "routes", "formations"},
            "Expected title, routes and formations.")
    routes, formations = game["routes"], game["formations"]
    for table in (routes, formations):
        require(type(table) is dict and len(table) == 3, "Need three entries in each table.")
    for name in [game["title"], *routes, *formations]:
        require(type(name) is str and name.strip() and name.isprintable() and len(name) <= 56,
                "Use short, readable names.")
    main = set()
    for turns in routes.values():
        require(type(turns) is list and len(turns) == 4 and all(t in TRAITS for t in turns),
                "Four turns must test guard, range or speed.")
        trait = max(TRAITS, key=turns.count)
        require(turns.count(trait) == 3, "Use one main trait three times per route.")
        main.add(trait)
    require(len(main) == 3, "Give each route a different main trait.")
    for stats in formations.values():
        require(type(stats) is list and len(stats) == 3 and
                all(type(s) is int and s > 0 for s in stats) and sum(stats) == 8,
                "Each formation needs exactly eight points in three positive stats.")
    return game


def battle(turns, stats):
    return [stats[TRAITS.index(trait)] for trait in turns]


def score(game, report=False):
    specialists = set()
    for route, turns in game["routes"].items():
        totals = {name: sum(battle(turns, stats)) for name, stats in game["formations"].items()}
        winners = [name for name in totals if totals[name] >= TARGET]
        if len(winners) == 1:
            specialists.add(winners[0])
        if report:
            print(f"{route} {totals}  Winners: {', '.join(winners) or 'none'}")
    if report:
        print(f"{len(specialists)}/3 formations win at least one route alone.")
    return len(specialists)


def choose(table):
    for number, (name, values) in enumerate(table.items(), 1):
        print(f"{number}. {name}  {values}")
    number = input("> ")
    require(number in ("1", "2", "3"), "Choose 1, 2 or 3.")
    return list(table.values())[int(number) - 1]


def play(game):
    print(game["title"], "• Reach 12 points. Pick a route.")
    turns = choose(game["routes"])
    print("Pick a formation [guard, range, speed].")
    points = battle(turns, choose(game["formations"]))
    for turn, (trait, value) in enumerate(zip(turns, points), 1):
        print(f"Turn {turn}  {trait} +{value}  Total {sum(points[:turn])}")
    print("Victory!" if sum(points) >= TARGET else "Defeat.")


def accept(path):
    new = read(path)
    if GAME.exists():
        old = read(GAME)
        before, after = old["formations"], new["formations"]
        require(new["title"] == old["title"] and new["routes"] == old["routes"] and
                before.keys() == after.keys() and sum(before[k] != after[k] for k in before) == 1,
                "Rejected. Only one formation may change.")
        require(score(new) > score(old), "Rejected. No improvement. Your last game is intact.")
    path.replace(GAME)  # The temporary candidate is on the same filesystem.
    print("Kept", new["title"])
    score(new, report=True)


if __name__ == "__main__":
    action = sys.argv[1] if len(sys.argv) > 1 else "report"
    if action == "accept":
        accept(Path(sys.argv[2]))
    elif action == "score":
        print(score(read(GAME)))
    elif action == "report":
        score(read(GAME), report=True)
    elif action == "play":
        play(read(GAME))
    else:
        raise SystemExit("Usage: python3 lab.py [play|report|score]")
