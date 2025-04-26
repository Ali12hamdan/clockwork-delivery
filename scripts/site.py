"""Assemble the static site using the measured traces and k6 summaries."""

import json
import re
import shutil
from html import escape
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "build" / "site-public"


def walkthroughs():
    """Render the question, two paragraphs and evidence line of each entry."""
    guide = ROOT / "docs/engineering.md"
    history = (ROOT / "docs/provenance.md").read_text()
    snapshots = set(
        re.findall(r"devops-delivery-platform/tree/([a-f0-9]{40})", history)
    )
    makefile = (ROOT / "Makefile").read_text()
    buttons, sections, seen = [], [], set()
    for block in guide.read_text().split("\n## ")[1:]:
        stage, *entries = block.strip().split("\n### ")
        stage = escape(stage.strip())
        group = f"stage-{len(buttons)}"
        pressed = "false" if buttons else "true"
        buttons.append(
            f'<button type="button" aria-controls="{group}" aria-pressed="{pressed}">'
            f"{stage} <span>{len(entries)}</span></button>"
        )
        sections.append(
            f'<div id="{group}" class="questions" role="group" aria-label="{stage}">'
        )
        for index, entry in enumerate(entries):
            title, original, current, evidence = entry.strip().split("\n\n")
            match = re.fullmatch(
                r"\[Original work\]\((https://github.com/Ali12hamdan/devops-delivery-platform/"
                r"(?:blob|tree)/([a-f0-9]{40})/[^)]+)\) · "
                r"\[Current implementation\]\(([^)]+)\) · `make ([a-z -]+)`",
                evidence,
            )
            if not match:
                raise ValueError(f"Malformed evidence line for {title}")
            url, oid, local, commands = match.groups()
            if oid not in snapshots or oid in seen:
                raise ValueError(
                    f"Missing or duplicate historical reference for {title}"
                )
            seen.add(oid)
            for target in commands.split():
                if f"\n{target}:" not in makefile:
                    raise ValueError(f"Unknown Make target: {target}")
            path, _, anchor = local.partition("#")
            source = (guide.parent / path).resolve(strict=True)
            kind = "tree" if source.is_dir() else "blob"
            live = f"https://github.com/Ali12hamdan/clockwork-delivery/{kind}/main/{source.relative_to(ROOT)}"
            if anchor:
                headings = re.findall(r"^#+ (.+)$", source.read_text(), re.M)
                if anchor not in {h.lower().replace(" ", "-") for h in headings}:
                    raise ValueError(f"Missing section in {local}")
                live += "#" + anchor
            opened = " open" if index == 0 else ""
            sections.append(f"""
              <details name="{group}"{opened}>
                <summary>{escape(title)}</summary>
                <div class="answer">
                  <p><strong>Original work</strong> {escape(original)}</p>
                  <p><strong>Today</strong> {escape(current)}</p>
                  <div class="references">
                    <code>make {escape(commands)}</code>
                    <a href="{escape(live)}">Implementation ↗</a>
                    <a href="{escape(url)}">Original source ↗</a>
                  </div>
                </div>
              </details>""")
        sections.append("</div>")
    if len(seen) != 16:
        raise ValueError("Expected 16 distinct source snapshots")
    controls = '<div class="choice stages" role="group" aria-label="Engineering area">'
    return controls + "".join(buttons) + "</div><div>" + "".join(sections) + "</div>"


def main():
    shutil.copytree(ROOT / "site", OUT, dirs_exist_ok=True)
    shutil.copyfile(ROOT / "services/web/moscow.svg", OUT / "moscow.svg")
    index = OUT / "index.html"
    template = index.read_text()
    assert template.count("<!-- walkthroughs -->") == 1
    index.write_text(template.replace("<!-- walkthroughs -->", walkthroughs()))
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
