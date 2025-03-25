"""Assemble the static site using the measured traces and k6 summaries."""

import json
import shutil
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "build" / "site-public"


def main():
    shutil.copytree(ROOT / "site", OUT, dirs_exist_ok=True)
    shutil.copyfile(ROOT / "services/web/moscow.svg", OUT / "moscow.svg")
    samples = [
        json.loads(p.read_bytes())
        for p in sorted((ROOT / "benchmarks/results").glob("trial-*.json"))
    ]
    traces = json.loads((ROOT / "docs/evidence/traces.json").read_bytes())
    assert len(samples) == 3 and [len(t["spans"]) for t in traces] == [3, 2, 3]
    assert all(not (s["errors"] or s["dropped"] or s["checksFailed"]) for s in samples)
    data = {"traces": traces, "trials": samples}
    (OUT / "evidence.js").write_text("const evidence = " + json.dumps(data) + ";\n")


if __name__ == "__main__":
    main()
