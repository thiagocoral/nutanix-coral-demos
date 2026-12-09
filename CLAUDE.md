# CLAUDE.md

Demo repository for Nutanix products (NKP, NAI, NUS, NCM, …), maintained by the
Nutanix Brasil SE team, plus an open-source DevSecOps pipeline that is itself a
demo: a public reference that SEs, partners and customers can see, run and explore.
It is never a product or something customers adopt as-is. MIT licensed.

## Conventions

- English for code and docs. Each demo has `DEMO-SCRIPT.md` (EN) and `DEMO-SCRIPT.pt-BR.md`.
- Demos are flat under `demos/<name>/`, with products listed in `demo.yaml`. Create
  new ones with `python scripts/new-demo.py <name>`, never by hand-copying.
- Apps: Python 3.12 + FastAPI, `/healthz` + `/readyz`, config via env vars,
  secrets via the optional `<app>-secrets` Secret (`envFrom`). Never commit secrets.
- Manifests: Kustomize `base/` + `overlays/{dev,staging,prod}`. Overlay image
  digests are written by automation (devsecops.yml for dev, promote.yml PRs for
  staging/prod), so do not edit them by hand. Keep the hardened pod spec.
- Pipeline: `.github/workflows/devsecops.yml` is shared by all demos and is
  backward compatible by level (0 foundation, 1 shift-left, 2 supply chain).
  Inputs reach `run:` scripts through `env:`, never `${{ }}` interpolation.
  Tool versions are pinned in `.github/actions/setup-security-tools/action.yml`.
- Only free / open-source tooling. Note when a GitHub feature needs a paid
  plan on private repos (rulesets, environments, code scanning), e.g. for private forks.
- The reference architecture is summarized in `docs/architecture.md`, with gates
  G1–G6 and stacks A–D. Map new work to it.

## Environment

- Development happens on Windows, without docker or kubectl. NKP clusters (HPOC) are only
  reachable from the maintainer's Mac over the Nutanix VPN, so validate there.
- Local checks: `pytest` and `ruff` in `demos/<name>/app`. Workflows are validated with actionlint.
