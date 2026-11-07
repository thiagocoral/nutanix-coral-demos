# Contributing

Thanks for helping build demos for the Nutanix community.

## Ground rules

- **Language:** code, comments and docs in **English**. Every demo also has a
  Portuguese demo script (`DEMO-SCRIPT.pt-BR.md`).
- **No secrets, no customer data:** no keys, customer names, IPs, hostnames
  or HPOC details. Gitleaks runs in pre-commit and CI (gate G1).
- **Everything through PRs.** Use small PRs with one demo or one concern each.
- **Commits:** [Conventional Commits](https://www.conventionalcommits.org)
  (`feat(nai-chat): ...`, `fix(pipeline): ...`, `docs: ...`).

## Local setup

```bash
pip install pre-commit && pre-commit install   # gitleaks, ruff, yaml checks on every commit
```

## Adding a demo

1. Scaffold it from the reference demo:

   ```bash
   python scripts/new-demo.py nai-chat --title "Chat with your documents" --products NKP,NAI,NUS
   ```

   This creates `demos/nai-chat/` and `.github/workflows/demo-nai-chat.yml`.
2. Build the app in `app/` (Python 3.12, FastAPI preferred). Keep `/healthz`
   and `/readyz`, tests in `tests/`, and the non-root Dockerfile pattern.
3. Read configuration from env vars, and secrets from the `<app>-secrets`
   Secret ([secrets guide](docs/guides/secrets.md)). Ship a `.env.example` when needed.
4. Adjust `deploy/base`: open the NetworkPolicy egress only to what the demo
   calls (for example the NAI endpoint or Objects).
5. Fill in `README.md`, `DEMO-SCRIPT.md` and `DEMO-SCRIPT.pt-BR.md`.
6. Add the demo to the catalog in the root `README.md`.
7. Open the PR. The pipeline must be green (G1 and G3 enforced).
8. After someone runs it end to end on an NKP cluster, set `status: validated` in `demo.yaml`.

## Demo definition of done

- [ ] Runs locally (`uvicorn`) and on NKP via GitOps (dev overlay)
- [ ] Pipeline green at maturity level ≥ 2
- [ ] Hardened deployment kept (non-root, read-only rootfs, resources, probes, NetworkPolicy)
- [ ] README: what it shows, configuration, how to deploy
- [ ] Demo scripts EN + PT-BR, with preparation, acts, reset and troubleshooting
- [ ] A partner with no internal access can follow it (no internal-only links required)

## Images and diagrams

- **Diagrams are hand-written SVG** in `docs/images/` (or `demos/<demo>/images/`), so they stay
  diffable and editable in any text editor. Keep the palette: Nutanix iris `#7855FA`,
  charcoal `#131313`, gates in red, planned items dashed.
- Draw on an opaque white background so the image reads well in GitHub's light and dark themes.
- **Screenshots** go in `demos/<demo>/images/` as `.jpg`/`.png`. No customer data, real
  hostnames, IPs or tokens in any image.
- Every image needs an alt text, and each SVG a `<title>` and `<desc>`.

## Changing the pipeline

`devsecops.yml` is shared by every demo, so changes there affect all of them.
Keep levels backward compatible, and document new gates in
[maturity-model.md](docs/pipeline/maturity-model.md). Tool versions are pinned
in [`.github/actions/setup-security-tools`](.github/actions/setup-security-tools/action.yml).
