# hello-nkp: DevSecOps pipeline on NKP

Reference demo. A tiny web app whose page shows **which version runs in which
environment**, so the whole delivery chain can be watched live: security
gates in CI, signed images, GitOps with Flux on NKP, PR-based promotion from
dev to staging to prod, and [admission guardrails](../../platform/policies)
that reject what the pipeline did not sign.

It is also the **template for new demos**. Run `python scripts/new-demo.py <name>`.

| | |
|---|---|
| Products | Nutanix Kubernetes Platform (NKP) |
| Pipeline | [`devsecops.yml`](../../.github/workflows/devsecops.yml), level 3, gates G1+G3 enforced, G5 admission preview in report mode |
| Environments | `hello-nkp-dev`, `hello-nkp-staging`, `hello-nkp-prod` |
| Demo script | [English](DEMO-SCRIPT.md) · [Português](DEMO-SCRIPT.pt-BR.md) |

| dev | staging | prod |
|---|---|---|
| ![dev](images/env-dev.jpg) | ![staging](images/env-staging.jpg) | ![prod](images/env-prod.jpg) |

The pipeline that delivers it:

![DevSecOps pipeline overview](../../docs/images/pipeline-overview.svg)

## Layout

```text
app/                 FastAPI app, tests, Dockerfile (non-root, read-only rootfs)
deploy/base/         Deployment, Service, default-deny NetworkPolicy
deploy/overlays/     dev | staging | prod  (image digest pinned by automation)
demo.yaml            metadata (products, duration, status)
```

## Run locally

```bash
cd demos/hello-nkp/app
python -m venv .venv && . .venv/bin/activate     # Windows: .venv\Scripts\activate
pip install -r requirements.txt -r requirements-dev.txt
pytest
PYTHONPATH=src uvicorn app.main:app --reload --port 8080
```

## Deploy on NKP

See [environments and promotion](../../docs/pipeline/environments-and-promotion.md#deploying-on-nkp).
Shortest path:

```bash
kubectl apply -f platform/gitops/flux/hello-nkp.yaml
kubectl -n hello-nkp-dev port-forward svc/hello-nkp 8080:80
```

## Environment variables

| Variable | Default | Purpose |
|---|---|---|
| `MESSAGE` | Hello from Nutanix Kubernetes Platform! | Headline; change it to show a release |
| `ENVIRONMENT` | `local` | Set by each overlay; drives the banner color |
| `APP_VERSION` | `dev` | Baked into the image at build time (git short SHA) |
