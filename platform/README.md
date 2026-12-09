# platform/

Cluster-side building blocks: the **shield-right** half of the reference
architecture. CI never applies these. Platform admins (or Flux) do.

| Path | What | Status |
|---|---|---|
| `gitops/flux/` | Plain-Flux GitRepository + Kustomizations per demo/environment and for the guardrails, applied by [`scripts/demo.sh`](../scripts/demo.sh) | ✅ |
| `policies/` | [Admission guardrails](policies/README.md): signed images only (Cosign identity), allowed registry, digest, resources, hardening (G5) | ✅ ready for validation |
| `catalog/` | NKP custom catalog to enable the guardrails per workspace | 🔜 after the guardrails are validated |

See the [roadmap](../docs/roadmap.md).
