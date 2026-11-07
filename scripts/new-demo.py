#!/usr/bin/env python3
"""Scaffold a new demo from the hello-nkp reference demo.

    python scripts/new-demo.py nai-chat --title "Chat with your documents" --products NKP,NAI,NUS

Creates demos/<name>/ (app, deploy overlays, demo.yaml, README and demo-script
skeletons in EN + PT-BR), .github/workflows/demo-<name>.yml and
platform/gitops/flux/<name>.yaml (namespaces labelled for the guardrails).
"""

from __future__ import annotations

import argparse
import re
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
REFERENCE = "hello-nkp"
TEXT_SUFFIXES = {".py", ".toml", ".txt", ".yaml", ".yml", ".md", ""}

README = """# {name}: {title}

> Status: draft

| | |
|---|---|
| Products | {products} |
| Pipeline | [`devsecops.yml`](../../.github/workflows/devsecops.yml) |
| Environments | `{name}-dev`, `{name}-staging`, `{name}-prod` |
| Demo script | [English](DEMO-SCRIPT.md) · [Português](DEMO-SCRIPT.pt-BR.md) |

## What it shows

TODO: two or three sentences: the customer problem and the Nutanix answer.

## Run locally

```bash
cd demos/{name}/app
python -m venv .venv && . .venv/bin/activate
pip install -r requirements.txt -r requirements-dev.txt
pytest
PYTHONPATH=src uvicorn app.main:app --reload --port 8080
```

## Configuration and secrets

| Variable | Required | Purpose |
|---|---|---|
| TODO | | |

Secrets go in the `{name}-secrets` Secret, see [secrets guide](../../docs/guides/secrets.md).
"""

SCRIPT_EN = """# Demo script: {title}

| | |
|---|---|
| Duration | TODO min |
| Audience | TODO |
| Message | *TODO: the one sentence the audience should remember* |

## Before the demo

- [ ] TODO

## Act 1: TODO (x min)

**Show:** TODO

**Say:** "TODO"

**Do:** TODO

## Reset

TODO

## Troubleshooting

| Symptom | Fix |
|---|---|
| | |
"""

SCRIPT_PT = """# Roteiro de demo: {title}

| | |
|---|---|
| Duração | TODO min |
| Público | TODO |
| Mensagem | *TODO: a frase que o público deve lembrar* |

## Antes da demo

- [ ] TODO

## Ato 1: TODO (x min)

**Mostrar:** TODO

**Falar:** "TODO"

**Fazer:** TODO

## Reset

TODO

## Solução de problemas

| Sintoma | Correção |
|---|---|
| | |
"""


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("name", help="kebab-case demo name, e.g. nai-chat")
    parser.add_argument("--title", default="TODO title")
    parser.add_argument(
        "--products", default="NKP", help="comma-separated, e.g. NKP,NAI,NUS"
    )
    args = parser.parse_args()

    name: str = args.name
    if not re.fullmatch(r"[a-z][a-z0-9-]{1,40}", name):
        sys.exit("name must be kebab-case: lowercase letters, digits and dashes")

    src = ROOT / "demos" / REFERENCE
    dst = ROOT / "demos" / name
    workflow = ROOT / ".github" / "workflows" / f"demo-{name}.yml"
    flux = ROOT / "platform" / "gitops" / "flux" / f"{name}.yaml"
    for path in (dst, workflow, flux):
        if path.exists():
            sys.exit(f"{path} already exists")

    ignore = shutil.ignore_patterns(
        "__pycache__",
        ".pytest_cache",
        ".ruff_cache",
        ".venv",
        "*.md",
        "*.xml",
        "images",
    )
    shutil.copytree(src, dst, ignore=ignore)

    for path in dst.rglob("*"):
        if path.is_file() and path.suffix in TEXT_SUFFIXES:
            text = path.read_text(encoding="utf-8").replace(REFERENCE, name)
            path.write_text(text, encoding="utf-8")

    # Fresh environments: nothing built yet.
    for overlay in (dst / "deploy" / "overlays").glob("*/kustomization.yaml"):
        text = overlay.read_text(encoding="utf-8")
        text = re.sub(
            r"(?m)^(\s+)digest: sha256:[0-9a-f]+$", r"\1newTag: not-built-yet", text
        )
        overlay.write_text(text, encoding="utf-8")

    products = [p.strip() for p in args.products.split(",") if p.strip()]
    meta = dst / "demo.yaml"
    text = meta.read_text(encoding="utf-8")
    text = re.sub(r"(?m)^title: .*$", f"title: {args.title}", text)
    text = re.sub(r"(?m)^summary: >\n(?:  .*\n)+", "summary: >\n  TODO\n", text)
    text = re.sub(r"(?m)^duration-minutes: .*$", "duration-minutes: TODO", text)
    text = re.sub(r"(?m)^products: .*$", f"products: [{', '.join(products)}]", text)
    text = re.sub(
        r"(?m)^status: .*$",
        "status: draft # draft | ready-for-validation | validated",
        text,
    )
    meta.write_text(text, encoding="utf-8")

    fmt = {"name": name, "title": args.title, "products": ", ".join(products)}
    (dst / "README.md").write_text(README.format(**fmt), encoding="utf-8")
    (dst / "DEMO-SCRIPT.md").write_text(SCRIPT_EN.format(**fmt), encoding="utf-8")
    (dst / "DEMO-SCRIPT.pt-BR.md").write_text(SCRIPT_PT.format(**fmt), encoding="utf-8")

    ref_workflow = ROOT / ".github" / "workflows" / f"demo-{REFERENCE}.yml"
    workflow.write_text(
        ref_workflow.read_text(encoding="utf-8").replace(REFERENCE, name),
        encoding="utf-8",
    )

    ref_flux = ROOT / "platform" / "gitops" / "flux" / f"{REFERENCE}.yaml"
    flux.write_text(
        ref_flux.read_text(encoding="utf-8").replace(REFERENCE, name),
        encoding="utf-8",
    )

    for path in (dst, workflow, flux):
        print(f"created {path.relative_to(ROOT)}")
    print(
        "next: edit app/, fill README + demo scripts, add the demo to the catalog in README.md"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
