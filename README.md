# nutanix-coral-demos

Ready-to-run demos for the **Nutanix** portfolio, built for anyone who wants
to **see, replicate and learn**. Most demos run on **Nutanix
Kubernetes Platform (NKP)** and combine products such as Nutanix Enterprise AI
(NAI), Nutanix Unified Storage (NUS) and Nutanix Cloud Manager (NCM).

Every demo is delivered by the same **open-source DevSecOps pipeline**, which is
itself a demo: a working reference you can see, run and explore, aligned to the
[DevSecOps on NKP Ultimate reference architecture](docs/architecture.md).

## Demo catalog

| Demo | Products | What it shows | Status |
|---|---|---|---|
| [hello-nkp](demos/hello-nkp) | NKP | Commit to prod: CI security gates, signed images, GitOps with Flux, PR promotion dev → staging → prod | validated on NKP |
| *nai-chat* (planned) | NAI · NUS · NKP | RAG chat over documents in Nutanix Objects, LLM served by NAI | [roadmap](docs/roadmap.md) |
| *self-service* (planned) | NCM · NKP | Self-service demo environments from NCM | [roadmap](docs/roadmap.md) |

Each demo has a README, a demo script in English and Portuguese (`DEMO-SCRIPT.pt-BR.md`),
and Kustomize overlays for `dev`, `staging` and `prod`.

## The pipeline at a glance

![DevSecOps pipeline: 12 steps from commit to production on NKP, with gates G1 to G6](docs/images/pipeline-overview.svg)

- 100% free / open source: GitHub Actions, Gitleaks, Semgrep CE, Trivy, Syft, Cosign, Flux, Gatekeeper, Kyverno
- **Adopt in phases:** `maturity-level` 0–3, and every gate can `report` before it `enforce`s
- **CI never touches the cluster:** GitOps pull model, which works behind VPNs and firewalls
- **The cluster checks the proof:** [admission guardrails](platform/policies) admit only images the pipeline signed (dryrun in dev, warn in staging, deny in prod)
- Roadmap to **100% on-prem**: Harbor on NKP, runners on NKP, Forgejo + Tekton

<table>
  <tr>
    <td width="50%"><a href="docs/pipeline/maturity-model.md"><img src="docs/images/maturity-levels.svg" alt="Pipeline maturity levels 0 to 3"></a></td>
    <td width="50%"><a href="docs/pipeline/environments-and-promotion.md"><img src="docs/images/gitops-flow.svg" alt="GitOps delivery: Flux on NKP pulls from Git"></a></td>
  </tr>
  <tr>
    <td align="center"><b>Adopt in phases</b> · maturity levels</td>
    <td align="center"><b>GitOps delivery</b> · CI never touches the cluster</td>
  </tr>
</table>

What the audience sees: the same signed artifact moving from dev to staging to prod, one PR at a time.

| dev | staging | prod |
|---|---|---|
| ![hello-nkp in dev](demos/hello-nkp/images/env-dev.jpg) | ![hello-nkp in staging](demos/hello-nkp/images/env-staging.jpg) | ![hello-nkp in prod](demos/hello-nkp/images/env-prod.jpg) |

## Repository layout

```text
demos/<demo>/          app/ · deploy/{base,overlays/{dev,staging,prod}} · demo.yaml · DEMO-SCRIPT*.md
platform/              cluster-side pieces: GitOps sources, admission policies (level 3)
docs/                  architecture, pipeline, guides, roadmap
scripts/demo.sh        deploy a demo on any NKP: check · up · status · sync · open · down
scripts/new-demo.py    scaffold a new demo from hello-nkp
.github/workflows/     devsecops.yml (reusable), demo-<name>.yml (callers), promote.yml, platform-policies.yml
```

## Start here

| I want to… | Go to |
|---|---|
| Run a demo for a customer | The demo's `DEMO-SCRIPT.md` / `DEMO-SCRIPT.pt-BR.md` |
| Understand the pipeline | [Maturity model](docs/pipeline/maturity-model.md) · [Environments and promotion](docs/pipeline/environments-and-promotion.md) |
| Set up the pipeline and deploy apps on NKP, step by step | [Scripts guide](scripts/README.md) |
| Deploy on NKP (any edition) | `scripts/demo.sh up` · [Deploy guide](docs/guides/deploy-on-nkp.md) |
| Handle credentials | [Secrets guide](docs/guides/secrets.md) |
| Turn on the cluster guardrails | [Admission guardrails](platform/policies/README.md) |
| Use Harbor instead of GHCR | [Harbor on NKP](docs/guides/harbor-on-nkp.md) |
| Configure a fork / new repo | [GitHub setup](docs/guides/github-setup.md) |
| Add a demo | [CONTRIBUTING.md](CONTRIBUTING.md) |

## Disclaimer

This repository is an independent **demonstration and learning resource**. It
is **not a Nutanix product**, and it is not affiliated with, endorsed by or
supported by Nutanix, Inc. Everything here is provided "as is", without
warranty of any kind, and its authors and contributors accept no liability for
any use of it (see the [license](LICENSE)). It is not meant to be adopted as-is
in production: validate versions and support matrices before using any of it.

Nutanix, NKP, NAI, NUS and NCM are trademarks of Nutanix, Inc. Third-party names
belong to their owners. Code under the [MIT License](LICENSE). Security issues:
see [SECURITY.md](SECURITY.md).
