# Admission guardrails (level 3 · gate G5)

The pipeline proves an image is clean and signs it. These policies make the
cluster **check that proof** before anything runs. A workload is admitted only
if it passes three layers:

| Layer | Tool | Rules |
|---|---|---|
| Supply chain | **Kyverno** `ImageValidatingPolicy` | Image signed by `devsecops.yml` on `main` (Cosign keyless), with a signed CycloneDX SBOM attestation |
| Platform rules | **Gatekeeper** (native in NKP) | Allowed registry, image pinned by digest (no `:latest`), CPU/memory requests and memory limit, read-only root filesystem |
| Pod hardening | Kubernetes **Pod Security Admission** | `restricted` profile: non-root, no privilege escalation, drop ALL capabilities, seccomp |

Why two engines: Gatekeeper ships with NKP and is the guardrail every NKP
customer already has, so the platform rules live there. Verifying Sigstore
signatures in Gatekeeper needs an extra external-data provider, while Kyverno
does it natively. Kyverno is added for that one job.

## Rollout: dryrun → warn → deny, prod first

Each environment has its own copy of every policy. The namespace label
`demos.nutanix.com/environment` picks the copy:

| Environment | Gatekeeper | Kyverno | Pod Security | What a bad workload gets |
|---|---|---|---|---|
| dev | `dryrun` | `Audit` | `audit` | admitted, recorded in audit results and policy reports |
| staging | `warn` | `Warn` | `warn` | admitted, with warnings in `kubectl` and Flux |
| prod | `deny` | `Deny` | `enforce` | **rejected** |

This is the rollout path from the reference architecture, shown side by side.
To move an environment, change one value in `gatekeeper/rollout/<env>/` and
`kyverno/rollout/<env>/`, and the Pod Security labels in the demo's Flux file.

## Layout

```text
gatekeeper/
  templates/      ConstraintTemplates (Rego)
  constraints/    base constraints (deny, match all), also used by CI
  rollout/<env>/  per-environment copies: action + namespace selector
  tests/          gator unit tests
  install/        Gatekeeper Helm release, only for clusters without it
kyverno/
  policies/       ImageValidatingPolicy (base: Deny, match all), also used by CI
  rollout/<env>/  per-environment copies
  install/        Kyverno Helm release (chart pinned)
demo/             scripts for the live demo (see below)
```

## The same policies run in CI

At `maturity-level: 3` the shared pipeline adds **L3 · G5 Admission preview**:
it runs these exact policies, with `gator` and the `kyverno` CLI, against the
dev manifests and the image it has just signed. A change the cluster would
reject fails in CI first. Add `G5` to `enforce-gates` to make that block. The
cluster stays the enforcement point.

[`platform-policies.yml`](../../.github/workflows/platform-policies.yml) tests
the policies themselves on every change: gator unit tests, every demo
environment against the constraints, and the Kyverno policy against the real
signed images.

## Install on an NKP cluster

The simplest way works on any NKP edition. It installs Gatekeeper when the
cluster has none, labels the demo namespaces and waits until everything is
`Ready` ([deploy guide](../../docs/guides/deploy-on-nkp.md)):

```bash
scripts/demo.sh guardrails        # or, with the demo: scripts/demo.sh up --guardrails
```

By hand, the prerequisites are:

- **Gatekeeper running.** It is an NKP platform application: check it is
  enabled for the workspace (Kommander UI → Workspace → Applications).
  On clusters without it, also apply `platform/gitops/flux/guardrails-gatekeeper.yaml`.
- **Egress** from the Kyverno pods to `ghcr.io`, `rekor.sigstore.dev` and
  `tuf-repo-cdn.sigstore.dev`, to verify signatures.
- **Demo namespaces labelled** with `demos.nutanix.com/environment`.
  [`hello-nkp.yaml`](../gitops/flux/hello-nkp.yaml) already does it.

```bash
kubectl apply -f platform/gitops/flux/hello-nkp.yaml   # labels the namespaces
kubectl apply -f platform/gitops/flux/guardrails.yaml  # Kyverno + all policies
kubectl -n demos-platform get kustomizations           # wait for all READY=True
kubectl get constraints                                # 12 = 4 rules x 3 environments
kubectl get imagevalidatingpolicies                    # 3 = 1 rule x 3 environments
```

While the repository is private, Flux needs the `github-readonly` credential
in `demos-platform` (see the header of `guardrails.yaml`).

While the **GHCR package is private**, Kyverno also needs to pull signatures:

```bash
kubectl -n kyverno create secret docker-registry ghcr-readonly \
  --docker-server=ghcr.io --docker-username=<github-user> --docker-password=<PAT with read:packages>
```

and uncomment `credentials` in `kyverno/policies/verify-images.yaml`. Making
the package public is simpler, because the images hold nothing secret.

## Live demo: "the cluster says no"

Every check below is a **server-side dry run**: it goes through the whole
admission chain but creates nothing, so there is nothing to clean up. The
presenter's laptop needs only `kubectl` and a copy of this repository (a
`git clone`, or *Code → Download ZIP* on GitHub): the scripts use bash and sed
from a stock macOS, and run from the repository root.

**1. A typical "quick fix":** `nginx:latest`, as `kubectl run` would create it.

```bash
bash platform/policies/demo/admission-check.sh platform/policies/demo/latest-pod.yaml
```

dev admits it silently, staging admits it with a list of warnings, and prod
rejects it. Each message names the rule: registry, digest, resources,
read-only root filesystem, Pod Security.

**2. A tampered image in the right registry.** Someone with registry
credentials pushes a modified copy of the real image, skipping the pipeline.
It is in the allowed registry, pinned by digest and fully hardened, so only
the signature can catch it.

Prepare it before the demo, on GitHub: Actions → **demo · tampered image** →
Run workflow. The runner copies the dev image, changes one label, pushes it
as `:tampered` and checks that it carries no signature. Its summary shows the
exact `render-pods.sh` command to paste on the laptop:

```bash
bash platform/policies/demo/render-pods.sh <signed-ref> <tampered-ref>   # from the run summary
bash platform/policies/demo/admission-check.sh ${TMPDIR:-/tmp}/demo-admission/signed-pod.yaml
bash platform/policies/demo/admission-check.sh ${TMPDIR:-/tmp}/demo-admission/tampered-pod.yaml
```

The signed pod passes everywhere. The tampered one gets *"image is not signed
by the DevSecOps pipeline"*: a warning in staging and a rejection in prod.

**3. Where audit results show up** (dev):

```bash
kubectl get constraints -o custom-columns=NAME:.metadata.name,VIOLATIONS:.status.totalViolations
kubectl get policyreports -A
```

## Troubleshooting

| Symptom | Fix |
|---|---|
| `guardrails-gatekeeper-constraints` not ready: *no matches for kind DemosAllowedRepos* | The templates are still compiling. It retries every minute. Check `kubectl get constrainttemplates` |
| `guardrails-gatekeeper-templates` fails: *no matches for kind ConstraintTemplate* | Gatekeeper is not installed: enable the NKP platform application |
| Kyverno rejects the **signed** image | The GHCR package is private (add the pull secret), or egress to Sigstore is blocked. Check `kubectl -n kyverno logs deploy/kyverno-admission-controller` |
| hello-nkp prod Kustomization fails after installing the guardrails | Expected while prod shows `not-built-yet`: a tag, not a digest. Promote an image to prod |
| Need an exception | Gatekeeper: `excludedNamespaces` on the constraint. Kyverno: a `PolicyException`. Both are reviewed in Git like any change |
