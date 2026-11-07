# Pipeline maturity model

Customers rarely adopt every DevSecOps control on day one. The pipeline in
[`.github/workflows/devsecops.yml`](../../.github/workflows/devsecops.yml) is
built to be adopted **in phases**, matching the adoption roadmap of the
[reference architecture](../architecture.md). Two knobs control it:

```yaml
jobs:
  devsecops:
    uses: ./.github/workflows/devsecops.yml
    with:
      maturity-level: 3        # which steps run
      enforce-gates: G1,G3     # which gates block; the others only report
```

![Pipeline maturity levels](../images/maturity-levels.svg)

## Levels

| Level | Phase (reference roadmap) | Adds | Gates |
|---|---|---|---|
| **0 · Foundation** | Fase 0 (0–30 days) | Lint + unit tests, image build, push with immutable tag, GitOps deploy to dev, PR promotion | – |
| **1 · Shift-left** | Fase 1 (30–60 days) | Secret scanning (Gitleaks), SAST (Semgrep CE), SCA + IaC (Trivy) | G1, G2 |
| **2 · Supply chain** | Fase 2 (60–120 days) | Image scan *before* push, SBOM (Syft, CycloneDX + SPDX), Cosign keyless signature, SBOM attestation, SLSA provenance, signature check on promotion | G3 |
| **3 · Runtime & governance** | Fase 3 (120–180 days) | Cluster side: admission verifies signature + SBOM attestation, allowed registry, digest, resources and hardening ✅, previewed in CI ✅. Next: Harbor blocking, Falco, DAST in staging | G5 ✅, G4, G6 |

Level 3 is mostly cluster-side and lives in [`platform/policies`](../../platform/policies).
In the pipeline, level 3 adds **L3 · G5 Admission preview**: the cluster's own
policies run against the dev manifests and the freshly signed image, so a
change the cluster would reject fails in CI first. G4 and G6 are on the
[roadmap](../roadmap.md).

## Gate modes: report → enforce

Each gate starts in **report** mode: the job runs, findings are published
(job summary + SARIF artifacts) and the pipeline continues. Add the gate to
`enforce-gates` to make it **block**.

| Gate | Blocks when (enforce mode) | Default |
|---|---|---|
| G1 | Gitleaks finds any secret in git history | enforce |
| G2 | Semgrep finding with severity ERROR, or a CRITICAL in SCA/IaC | report |
| G3 | CRITICAL vulnerability with a fix available in the image (the image is not pushed) | enforce |
| G5 | The cluster's admission policies would reject the dev manifests or the new image (no GitOps commit) | report |

Recommended rollout (from the reference architecture): start G2/G3 in
*report*; after 2–4 sprints with the baseline treated, switch to *enforce*.
On the cluster, the equivalent is Gatekeeper/Kyverno `dryrun → warn → deny`,
enabled in **prod first**, then in the other environments. The demo cluster
shows all three at once: dev `dryrun`, staging `warn`, prod `deny`
([guardrails](../../platform/policies/README.md#rollout-dryrun--warn--deny-prod-first)).

## Handling accepted risk

- **Trivy**: add the CVE ID to a `.trivyignore` file in the app directory, with
  a comment saying why and until when.
- **Semgrep**: `# nosemgrep: <rule-id>` on the line, with a justification.
- **Gitleaks**: `# gitleaks:allow` on the line, or a `.gitleaksignore` fingerprint.
  Never for real secrets: rotate them.

Every exception is a reviewed change in Git, which is the audit trail.

## Talking points for customers

- *"You don't need all of it on day one."* Show level 0 running, then raise
  the level in a single line.
- *"Report before you block."* Gates start by giving visibility without
  breaking delivery.
- *"Same controls, any tool."* Each step uses open standards (SARIF, OCI,
  Sigstore, CycloneDX), so Stacks B/C/D swap the tool, not the architecture.
