# Demo script: DevSecOps pipeline on NKP

| | |
|---|---|
| Duration | 24 min (short version: 12 min, acts 1, 3, 5) |
| Audience | Platform/DevOps teams, security, IT leadership |
| Message | *"Only verified software reaches production, delivered by Git, governed by NKP. You can adopt it in phases."* |

## Before the demo (preparation, ~15 min)

- [ ] NKP cluster reachable (VPN up), `kubectl` context set
- [ ] hello-nkp deployed in dev, staging and prod ([how](../../docs/pipeline/environments-and-promotion.md#deploying-on-nkp))
- [ ] Three browser tabs, one per environment (`kubectl port-forward` on 8081/8082/8083, or Ingress)
- [ ] GitHub tabs: repo, **Actions**, last green run of `demo · hello-nkp`
- [ ] Optional: Kommander UI open on the workspace → Projects → CD
- [ ] A branch ready for act 2: `git switch -c demo/leak`
- [ ] Guardrails installed for act 5 ([how](../../platform/policies/README.md#install-on-an-nkp-cluster))
- [ ] Tampered image prepared for act 5: Actions → **demo · tampered image** → Run workflow, then paste the `render-pods.sh` command from its summary

```bash
for e in dev:8081 staging:8082 prod:8083; do
  kubectl -n hello-nkp-${e%%:*} port-forward svc/hello-nkp ${e##*:}:80 >/dev/null &
done
```

## Act 1: The picture (3 min)

**Show:** the [pipeline overview](../../docs/images/pipeline-overview.svg) (12 steps, 6 gates), then the [GitOps flow](../../docs/images/gitops-flow.svg).

**Say:** "Security is not one tool at the end. It is a set of gates along the
way. Some run in the pipeline (shift-left), some are enforced by the platform
(shield-right). NKP Ultimate is where the platform half lives: Flux,
Gatekeeper, Harbor, Istio, Cilium and observability are already there."

**Show:** the three environment tabs. Point at the version (git SHA) and color per environment.

## Act 2: A gate in action (4 min)

**Do:** on the `demo/leak` branch, add a fake token to the app and open a PR:

```bash
echo 'GITHUB_TOKEN = "ghp_'"$(openssl rand -hex 18)"'"' >> demos/hello-nkp/app/src/app/main.py
git commit -am "feat: quick fix" && git push -u origin demo/leak
gh pr create --fill
```

**Show:** the PR checks. **G1 · Secret scan** fails and nothing is built or pushed.
Open the job summary.

**Say:** "This never reached the registry or the cluster. The same check runs
on the developer's laptop as a pre-commit hook, so most leaks never even
reach Git."

**Do:** close the PR and delete the branch. Note that the token is still in
the branch history, which is why the gate scans the full history.

## Act 3: A clean release (6 min)

**Do:** change the `MESSAGE` default in `demos/hello-nkp/app/src/app/main.py`
(for example, add the customer's name), open a PR and merge it.

**Show (while it runs):** the workflow graph and the **Gate report** summary:

- L0 lint + tests → L1 secrets, SAST, SCA/IaC → L2 image scan **before** push
- SBOM (CycloneDX + SPDX), **keyless Cosign signature**, SBOM attestation
- **GitOps update (dev)**: a commit pinning the new **digest** in `overlays/dev`

**Say:** "The pipeline never logs into the cluster. It changes Git, and Flux on
NKP pulls it. That is why this works behind a VPN or firewall, and why there
are no cluster credentials in CI to steal."

**Show:** the dev tab refreshes with the new message and SHA, while staging
and prod are unchanged. Optionally, in Kommander: Project → CD shows the sync.

Optional proof:

```bash
cosign verify ghcr.io/thiagocoral/nutanix-coral-demos/hello-nkp@<digest> \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com \
  --certificate-identity-regexp '^https://github.com/thiagocoral/nutanix-coral-demos/'
```

## Act 4: Promotion with four eyes (4 min)

**Do:** Actions → **promote** → `demo=hello-nkp, from=dev, to=staging`.

**Show:** the workflow **verifies the signature first**, then opens a PR that
changes a single line: the digest in `overlays/staging`.

**Say:** "We don't rebuild for staging. It is the same artifact, bit for bit,
verified again. The PR is the change request: who asked, who approved, and
what exactly changed."

**Do:** approve and merge. **Show:** the staging tab turns to the new version.
Repeat for prod if time allows (prod runs 2 replicas, so the pod name alternates on refresh).

## Act 5: The cluster says no (4 min)

**Say:** "So far the pipeline proved the image is good. Now the cluster checks
that proof before anything runs. Same rules in every environment, three
modes: dev audits, staging warns, prod denies."

**Do:** try the classic quick fix, `nginx:latest`, in all three environments.
It is a server-side dry run, so nothing is created:

```bash
bash platform/policies/demo/admission-check.sh platform/policies/demo/latest-pod.yaml
```

**Show:** dev admits it, staging admits it with warnings, prod rejects it.
Read one message out loud: unknown registry, mutable tag, runs as root, no resources.

**Do:** the hard case, a tampered copy of our own image. It sits in the right
registry, is pinned by digest and is fully hardened. Only the signature is missing:

```bash
bash platform/policies/demo/admission-check.sh ${TMPDIR:-/tmp}/demo-admission/tampered-pod.yaml
bash platform/policies/demo/admission-check.sh ${TMPDIR:-/tmp}/demo-admission/signed-pod.yaml
```

**Show:** prod rejects the tampered pod with *"image is not signed by the
DevSecOps pipeline"*, and the signed one is admitted everywhere.

**Say:** "A registry credential leaked and someone pushed a modified image. It
still cannot run in production: only what our pipeline built and signed gets
in. And the pipeline runs these same policies before it commits, so a
developer finds out in CI, not in prod."

## Act 6: Adopt in phases (3 min)

**Show:** the [maturity levels](../../docs/images/maturity-levels.svg) and the caller workflow:

```yaml
maturity-level: 3
enforce-gates: G1,G3
```

**Say:** "Nobody turns everything on day one. Start at level 0, add scanners
in *report* mode, and block only when the baseline is clean. On the cluster
you just saw the same path: dryrun, warn, deny, prod first."

**Next steps (close):** Harbor on NKP with vulnerability blocking (G4), runtime
detection with Falco (G6), and runners inside NKP for a 100% on-prem pipeline.

## Reset

```bash
git push origin --delete demo/leak 2>/dev/null; git branch -D demo/leak
# Optional: revert MESSAGE and let the pipeline redeploy dev
# Optional: delete the "tampered" version in GitHub -> Packages -> hello-nkp
```

## Troubleshooting

| Symptom | Fix |
|---|---|
| Pods `ImagePullBackOff` | GHCR package private: make it public or add a pull secret ([guide](../../docs/pipeline/environments-and-promotion.md#images-while-the-repo-is-private)) |
| Overlay shows `not-built-yet` | The pipeline has not run on `main` yet: run `demo · hello-nkp` manually |
| promote: "not permitted to create pull requests" | Enable it in [GitHub setup](../../docs/guides/github-setup.md) |
| Flux not syncing | `kubectl -n demos-gitops get gitrepositories,kustomizations`. Check the credential while the repo is private |
| G3 fails on a new base image CVE | Real finding: bump the base image, or accept it temporarily via `.trivyignore` with a reason |
| Act 5: everything ADMITTED, even in prod | Guardrails not installed, or the namespace label is missing: `kubectl get ns hello-nkp-prod --show-labels` |
| Act 5: the signed pod is rejected too | Kyverno cannot read the signature: GHCR package private or Sigstore egress blocked ([guardrails troubleshooting](../../platform/policies/README.md#troubleshooting)) |
