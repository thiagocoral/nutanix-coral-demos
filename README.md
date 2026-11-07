# nutanix-coral-demos

Ready-to-run demos for the **Nutanix** portfolio, built for Nutanix SEs and
partners to **show, replicate and learn**. Most demos run on **Nutanix
Kubernetes Platform (NKP)** and combine products such as Nutanix Enterprise AI
(NAI), Nutanix Unified Storage (NUS) and Nutanix Cloud Manager (NCM).

Every demo is delivered by the same **open-source DevSecOps pipeline**, which is
itself a demo: a template customers can adopt in phases, aligned to the
[DevSecOps on NKP Ultimate reference architecture](docs/architecture.md).

## Demo catalog

| Demo | Products | What it shows | Status |
|---|---|---|---|
| [hello-nkp](demos/hello-nkp) | NKP | Commit to prod: CI security gates, signed images, GitOps with Flux, PR promotion dev → staging → prod | ready for validation |
| *nai-chat* (planned) | NAI · NUS · NKP | RAG chat over documents in Nutanix Objects, LLM served by NAI | [roadmap](docs/roadmap.md) |
| *self-service* (planned) | NCM · NKP | Self-service demo environments from NCM | [roadmap](docs/roadmap.md) |

Each demo has a README, a demo script in English and Portuguese (`DEMO-SCRIPT.pt-BR.md`),
and Kustomize overlays for `dev`, `staging` and `prod`.

## The pipeline at a glance

```text
 PR ─▶ L0 lint+tests ─▶ L1 G1 secrets · G2 SAST/SCA/IaC ─▶ L2 G3 image scan ─▶ push
        ─▶ SBOM + Cosign signature ─▶ digest committed to overlays/dev ─▶ Flux on NKP
        ─▶ promote (signature re-verified, PR) ─▶ staging ─▶ prod
```

- 100% free / open source: GitHub Actions, Gitleaks, Semgrep CE, Trivy, Syft, Cosign, Flux
- **Adopt in phases:** `maturity-level` 0–3, and every gate can `report` before it `enforce`s
- **CI never touches the cluster:** GitOps pull model, which works behind VPNs and firewalls
- Roadmap to **100% on-prem**: Harbor on NKP, runners on NKP, Forgejo + Tekton

## Repository layout

```text
demos/<demo>/          app/ · deploy/{base,overlays/{dev,staging,prod}} · demo.yaml · DEMO-SCRIPT*.md
platform/              cluster-side pieces: GitOps sources, policies (level 3), catalog
docs/                  architecture, pipeline, guides, roadmap
scripts/new-demo.py    scaffold a new demo from hello-nkp
.github/workflows/     devsecops.yml (reusable), demo-<name>.yml (callers), promote.yml
```

## Start here

| I want to… | Go to |
|---|---|
| Run a demo for a customer | The demo's `DEMO-SCRIPT.md` / `DEMO-SCRIPT.pt-BR.md` |
| Understand the pipeline | [Maturity model](docs/pipeline/maturity-model.md) · [Environments and promotion](docs/pipeline/environments-and-promotion.md) |
| Deploy on NKP | [Deploying on NKP](docs/pipeline/environments-and-promotion.md#deploying-on-nkp) |
| Handle credentials | [Secrets guide](docs/guides/secrets.md) |
| Use Harbor instead of GHCR | [Harbor on NKP](docs/guides/harbor-on-nkp.md) |
| Configure a fork / new repo | [GitHub setup](docs/guides/github-setup.md) |
| Add a demo | [CONTRIBUTING.md](CONTRIBUTING.md) |

---

Maintained by the Nutanix Brasil SE team. Nutanix, NKP, NAI, NUS and NCM are
trademarks of Nutanix, Inc. Third-party names belong to their owners. Demos are
provided as-is for demonstration purposes. Validate versions and support
matrices before proposing them to a customer.
