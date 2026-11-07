# Reference architecture: DevSecOps on NKP Ultimate

This repository implements, step by step, the reference architecture
*"DevSecOps de ponta a ponta integrado ao NKP Ultimate"* (Thiago Coral, Nutanix
Brasil, Nov 2026). This page summarizes it and tracks what is implemented.

## Principles

| Principle | How this repo applies it |
|---|---|
| **Shift-left + shield-right** | Gates in CI (G1–G3) *and* on the cluster (G4–G6) |
| **Git is the source of truth** | App, manifests and policies are versioned; every change is a PR |
| **Only verified artifacts run** | Image is scanned *before* push, signed, SBOM-attested; promotion re-verifies the signature |
| **Policy-as-code with gradual rollout** | Every gate has a `report` and an `enforce` mode (`dryrun → warn → deny` on the cluster) |
| **Zero trust at runtime** | Default-deny NetworkPolicy, non-root, read-only rootfs, no SA token |
| **Separation of duties** | CI never holds cluster credentials; Flux on NKP *pulls* from Git |
| **Open standards** | OCI, Sigstore, SLSA provenance, CycloneDX/SPDX: swap any tool without redesign |

## The 8 stages

```text
 CI · shift-left (pipeline)                                CD · shield-right (NKP)
 Plan → Code → Build → Test → Release        →        Deploy → Operate → Monitor
```

Cross-cutting: identity & access, secrets, policy-as-code, governance & risk.

## Supply chain: 12 steps and 6 gates

| # | Step | Gate | Tool in this repo (Stack A) | Where | Status |
|---|---|---|---|---|---|
| 1 | Commit / PR | **G1** secret → block | Gitleaks (pre-commit + CI) | CI L1 | ✅ |
| 2 | CI on ephemeral runner | | GitHub-hosted runners → ARC on NKP | CI | ✅ / 🔜 |
| 3 | SAST · SCA · IaC | **G2** new critical → fail | Semgrep CE, Trivy fs/config | CI L1 | ✅ |
| 4 | Image build | | BuildKit, slim non-root base | CI L0 | ✅ |
| 5 | SBOM + image scan | **G3** critical CVE → block | Syft, Trivy image | CI L2 | ✅ |
| 6 | Signature + provenance | | Cosign keyless, BuildKit SLSA provenance | CI L2 | ✅ |
| 7 | Push to registry | **G4** vulnerable → pull denied | GHCR → Harbor on NKP | Registry | ✅ / 🔜 |
| 8 | PR on GitOps repo | | Automated digest bump (dev), promotion PRs | CI | ✅ |
| 9 | Flux reconciles | | Flux CD (native in NKP) | NKP | ✅ |
| 10 | Admission control | **G5** out of policy → reject | Kyverno verifyImages / Gatekeeper | NKP L3 | 🔜 |
| 11 | Protected runtime | **G6** anomaly → alert/kill | Cilium/Hubble, Istio mTLS, Falco | NKP L3 | 🔜 |
| 12 | Observe and react | | NKP observability, DefectDojo | NKP L3 | 🔜 |

Runtime and scan findings feed back into the team backlog.

## Where things run

```mermaid
flowchart LR
  dev[Developer] -->|PR| gh[(GitHub repo<br/>app + manifests)]
  gh -->|workflow| ci[GitHub Actions<br/>devsecops.yml]
  ci -->|signed image + SBOM| reg[(GHCR / Harbor)]
  ci -->|digest bump commit| gh
  subgraph NKP[NKP cluster - behind VPN]
    flux[Flux CD] --> devns[hello-nkp-dev]
    flux --> stg[hello-nkp-staging]
    flux --> prd[hello-nkp-prod]
  end
  flux -->|pull| gh
  devns & stg & prd -->|pull image| reg
```

The pipeline never connects to the cluster. That is what lets the same demo run
on any NKP cluster that can reach GitHub and the registry, including HPOC
clusters that are only reachable over the Nutanix VPN.

## Solution stacks

The reference architecture describes four stacks with the same structure:

| Stack | Profile | In this repo |
|---|---|---|
| **A · Open source / CNCF** | Zero license cost, sovereignty, air-gapped | **Implemented first** (GitHub Actions now, 100% on-prem later) |
| B · GitLab Ultimate | Consolidate on GitLab | Mapping only |
| C · GitHub Enterprise + best-of-breed | Mature AppSec, enterprise contracts | Mapping only |
| D · Microsoft ecosystem | Azure DevOps, Entra, Sentinel | Mapping only |

What never changes across stacks: Kommander, workspaces and RBAC; Flux for CD;
Gatekeeper as the minimum guardrail; Harbor as registry or local cache;
Istio/Cilium at runtime; NKP observability; Velero/NDK for DR.
