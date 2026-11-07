# platform/

Cluster-side building blocks: the **shield-right** half of the reference
architecture. CI never applies these. Platform admins (or Flux) do.

| Path | What | Status |
|---|---|---|
| `gitops/flux/` | Plain-Flux GitRepository + Kustomizations per demo/environment | ✅ |
| `policies/` | Admission policies: signed images only (Cosign identity), allowed registries, no `:latest`, non-root, resources (G5) | 🔜 M2 |
| `catalog/` | NKP custom catalog to enable the guardrails per workspace | 🔜 M2 |

See the [roadmap](../docs/roadmap.md).
