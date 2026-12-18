"""Exercise both free paths through mini and check that a bad change is rejected."""
import json
from pathlib import Path
import shutil
import subprocess
import tempfile

MINI = Path(__file__).resolve().parents[1] / "mini"


def run(folder, *command, success=True, keys=""):
    result = subprocess.run(command, cwd=folder, text=True, input=keys, capture_output=True)
    assert (result.returncode == 0) == success, (result.stdout, result.stderr)
    return result.stdout


def test_editions():
    with tempfile.TemporaryDirectory() as directory:
        game = Path(directory) / "bridge"
        shutil.copytree(MINI, game, ignore=shutil.ignore_patterns("game.json", ".trial.*"))
        assert "1/3" in run(game, "./bootstrap.sh")
        assert "Defeat" in run(game, "python3", "lab.py", "play", keys="2\n2\n")
        assert "2/3" in run(game, "./run.sh")
        assert "Victory" in run(game, "python3", "lab.py", "play", keys="2\n2\n")
        sprint = shutil.copytree(game, Path(directory) / "sprint")
        assert "3/3" in run(game, "./run.sh")
        assert "3/3" in run(sprint, "env", "FINISH=sprint", "./run.sh")
        for folder, total in ((game, 14), (sprint, 19)):
            play = run(folder, "python3", "lab.py", "play", keys="3\n3\n")
            assert f"Total {total}\nVictory!" in play
            assert "Already at 3/3" in run(folder, "./run.sh")
            assert not list(folder.glob(".trial.*"))

        # An equal score, a weaker score and an illegal budget all leave the game alone.
        current = (game / "game.json").read_bytes()
        for stats in ([1, 1, 6], [4, 1, 3], [4, 4, 4]):
            candidate = json.loads(current)
            candidate["formations"]["Outriders"] = stats
            (game / "candidate.json").write_text(json.dumps(candidate))
            run(game, "python3", "lab.py", "accept", "candidate.json", success=False)
            assert (game / "game.json").read_bytes() == current
        run(game, "./bootstrap.sh", success=False)
        assert (game / "game.json").read_bytes() == current
        print("Two paths reached 3/3. Invalid changes left the last game intact.")


if __name__ == "__main__":
    test_editions()
