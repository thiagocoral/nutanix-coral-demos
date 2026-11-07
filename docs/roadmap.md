# Roadmap

No deadlines. Each milestone produces something you can demo on its own.

## M0 · Foundation ✅ (this commit)

- Repository structure, conventions and contribution guide
- Reusable DevSecOps pipeline, maturity levels 0–2, gates G1–G3 (report/enforce)
- GitOps delivery to dev + signed, PR-based promotion to staging/prod
- Reference demo **hello-nkp** with demo scripts in EN and PT-BR
- Guides: secrets, Harbor (draft), GitHub setup
- `scripts/new-demo.py` scaffolder

**Next action:** push, run the pipeline on GitHub, then deploy hello-nkp on an
NKP cluster from the Mac (over the VPN) and mark the demo `validated`.

## M1 · NAI demo: "Chat with your documents"

- Python app (FastAPI + simple UI) doing RAG over documents
- LLM + embeddings served by **Nutanix Enterprise AI (NAI)** (OpenAI-compatible endpoints)
- Documents stored in **Nutanix Objects** (S3), so the demo also covers NUS
- Same pipeline and environments as hello-nkp. Endpoint and key supplied via
  `<app>-secrets` or entered in the UI
- Demo scripts EN + PT-BR; partner-friendly lab guide

## M2 · Level 3: platform guardrails (shield-right) · G5 ✅ ready for validation

- ✅ `platform/policies/`: Kyverno `ImageValidatingPolicy` (Cosign identity =
  `devsecops.yml` on main + signed SBOM), Gatekeeper (native in NKP) for allowed
  registry, digest, resources and read-only rootfs, Pod Security `restricted`.
  dev `dryrun`, staging `warn`, prod `deny`
- ✅ Same policies previewed in CI (`maturity-level: 3`, gate G5) and unit-tested
  (`platform-policies.yml`)
- ✅ Demo moment: a tampered image in the right registry is rejected in prod (G5)
- 🔜 Validate on an NKP cluster from the Mac
- NetworkPolicy / Cilium + Hubble visualization, Falco runtime alert (G6)
- Delivered as an **NKP custom catalog** (Git) so any workspace can enable it

## M3 · Self-service on NCM

- NCM Self-Service blueprint / runbook: "Give me a demo environment" →
  creates the NKP Project + CD source for a chosen demo and environment
- Marketplace item for SEs and partners

## M4 · 100% on-prem pipeline (Stack A, air-gap ready)

- Self-hosted runners on NKP (Actions Runner Controller) as the first step
- Harbor on NKP as registry (validate [guide](guides/harbor-on-nkp.md)), G4 enabled
- Fully on-prem variant: Forgejo/Gitea + Tekton (or Argo Workflows) + Tekton
  Chains for SLSA, with the same gates and tools
- DefectDojo to consolidate findings (ASPM), and DAST with ZAP against staging

## M5 · Publish

- Make the repository public; enable rulesets, code scanning, environments
- Documentation site (MkDocs Material on GitHub Pages)
- Contribution flow for the Nutanix Brasil SE team and partners

## Backlog / ideas

- More products: NDB (database-as-a-service app), NUS Files (RWX), NDK (DR for a stateful demo)
- Stack B/C/D variants of the pipeline (GitLab CI, GitHub Enterprise features, Azure Pipelines)
- Renovate for tool versions pinned in `.github/actions/setup-security-tools`
- Pin GitHub Actions by commit SHA (Dependabot keeps them updated)
