# Run the pipeline and deploy apps on NKP

A hands-on guide to using this repository end to end. You set up the DevSecOps
pipeline on your own copy, deploy a demo app on an NKP cluster, ship a change
and promote it, and then add an app of your own.

> This repository is an independent demonstration, not a Nutanix product. See the
> [disclaimer](../README.md#disclaimer) before you use any of it.

## What is in this folder

| Script | What it does |
|---|---|
| [`demo.sh`](demo.sh) | Puts a demo on any NKP cluster (Starter, Pro or Ultimate) or any Kubernetes cluster: `check`, `up`, `guardrails`, `status`, `sync`, `open`, `down`. Needs only `kubectl` and `curl` |
| [`new-demo.py`](new-demo.py) | Scaffolds a new app from the `hello-nkp` reference: app, Kustomize overlays, pipeline caller and Flux file |

Run `scripts/demo.sh --help` or `python scripts/new-demo.py --help` for every option.

## How the pieces fit

```text
 Pull request ──► devsecops.yml: lint, tests, G1 secrets, G2 code, G3 image (nothing is pushed)
 Merge to main ─► devsecops.yml: push signed image + SBOM, commit the digest to overlays/dev
                  Flux on NKP pulls Git ─► dev
 promote.yml ───► verifies the signature, opens a PR on overlays/staging (then prod)
 Merge the PR ──► Flux pulls Git ─► staging / prod, checked again by admission (G5)
```

The pipeline never connects to the cluster. Flux, running inside NKP, pulls
from Git, so the cluster only needs outbound access, even behind a VPN or firewall.
More on this in [environments and promotion](../docs/pipeline/environments-and-promotion.md).

## Prerequisites

| Where | What you need |
|---|---|
| Laptop | `git`, `kubectl`, `curl`, and the [`gh` CLI](https://cli.github.com) (optional, used in the examples). macOS works as is. On Windows, use WSL or Git Bash |
| Laptop, to build apps | Python 3.12, to run `pytest` and `ruff` before you push |
| NKP cluster | A **workload** cluster and a kubeconfig with cluster-admin (Kommander UI → Clusters → the cluster → *Download kubeconfig*) |
| Cluster network | Egress to `github.com` and `ghcr.io`. The guardrails also need `rekor.sigstore.dev` and `tuf-repo-cdn.sigstore.dev` |
| GitHub | An account that can fork the repository and run Actions |

## Step 1 · Make your own copy

The pipeline signs images with the identity of the repository that built them,
and the cluster only admits images signed by that identity. Each copy is
therefore self-contained: fork it, then point it at itself.

1. **Fork** the repository on GitHub and clone your fork.
2. **Apply the one-time GitHub settings** in [GitHub setup](../docs/guides/github-setup.md).
   At minimum, allow GitHub Actions to create pull requests (`promote.yml` opens them).
3. **Replace the upstream owner and repository** with yours in the files below.
   `<owner>/<repo>` is your fork, for example `acme/nkp-demos`.

   | File | What to change |
   |---|---|
   | `platform/gitops/flux/<demo>.yaml` | `url:` of the `GitRepository` Flux reads |
   | `platform/gitops/flux/guardrails.yaml` | `url:` of the `GitRepository` for the policies |
   | `platform/policies/kyverno/policies/verify-images.yaml` | Image glob `ghcr.io/<owner>/<repo>/*` and the signer `subjectRegExp` |
   | `platform/policies/gatekeeper/constraints/allowed-repos.yaml` | Allowed registry prefix `ghcr.io/<owner>/<repo>/` |
   | `.github/CODEOWNERS` | Your GitHub user or team |

   A quick way to find every occurrence:

   ```bash
   git grep -n "thiagocoral/nutanix-coral-demos"
   ```

   Leave the image names in `demos/*/deploy/overlays/*` alone: the pipeline
   (dev) and `promote.yml` (staging, prod) rewrite them with your registry.
4. Commit and push to `main` of your fork.

## Step 2 · Run the pipeline once

The push in step 1 starts `demo · hello-nkp` in the **Actions** tab. To start it by hand:

```bash
gh workflow run demo-hello-nkp.yml --ref main
gh run watch
```

When it finishes:

- The job summary lists each gate (G1, G2, G3, G5) with its result.
- A signed image and its SBOM are in **Packages** (`ghcr.io/<owner>/<repo>/hello-nkp`).
- A commit `deploy(dev): hello-nkp <sha>` pinned the new digest in `overlays/dev`.

Make the package **public** (*Package → Settings → Change visibility*) so the
cluster pulls it without a secret. To keep it private, follow
[private forks and packages](../docs/pipeline/environments-and-promotion.md#private-forks-and-packages).

## Step 3 · Deploy on NKP

Point `kubectl` at the workload cluster, then:

```bash
scripts/demo.sh check              # what the cluster has and what is missing; changes nothing
scripts/demo.sh up --guardrails    # ~5 min: Flux if missing, dev/staging/prod, admission guardrails
scripts/demo.sh status             # sync state, digest, pods and one URL per environment
```

`up` reuses the Flux that NKP ships and installs it only when the cluster has
none. It creates the three namespaces, a service account that is admin in those
namespaces only, and one Flux `Kustomization` per environment. With
`--guardrails` it adds Kyverno and Gatekeeper policies in rollout mode: dev
`dryrun`, staging `warn`, prod `deny`.

| If… | Then |
|---|---|
| Your fork is private | `export GITHUB_TOKEN=<fine-grained PAT, Contents: read-only>` before `check` and `up` |
| The URL stays `pending` (no load balancer) | `scripts/demo.sh open` port-forwards dev, staging and prod to `localhost:8081`–`8083` |
| You prefer the NKP UI (Projects → Continuous Deployment) | Follow path A in the [deploy guide](../docs/guides/deploy-on-nkp.md), then run `scripts/demo.sh guardrails` |

Right after `up`, only **dev** runs the new image. staging and prod run
whatever their overlays pin until you promote.

## Step 4 · Ship a change and promote it

1. Change the app, for example the default `MESSAGE` in `demos/hello-nkp/app/src/app/main.py`, and test it locally:

   ```bash
   cd demos/hello-nkp/app
   pip install -r requirements.txt -r requirements-dev.txt
   pytest && ruff check .
   ```

2. Open a pull request. The pipeline runs every gate but pushes nothing.
3. Merge it. The pipeline pushes the signed image and pins it in `overlays/dev`.
   Run `scripts/demo.sh sync` so Flux pulls now instead of within its 1–5 minute interval.
4. Promote dev → staging:

   ```bash
   gh workflow run promote.yml -f demo=hello-nkp -f from=dev -f to=staging
   ```

   `promote.yml` reads the digest from dev, **verifies its Cosign signature**,
   and opens a PR that changes only the staging digest.
5. Review and merge that PR. Merging is the deployment, and the review is
   the approval record. Run `scripts/demo.sh sync`.
6. Repeat with `-f from=staging -f to=prod`.

`scripts/demo.sh status` now shows the same digest in all three environments.

## Step 5 · Add your own app

```bash
python scripts/new-demo.py my-app --title "My app" --products NKP
```

This creates:

| Path | Contents |
|---|---|
| `demos/my-app/app/` | FastAPI app with `/healthz` and `/readyz`, tests, non-root Dockerfile |
| `demos/my-app/deploy/` | Hardened `base/` and `overlays/{dev,staging,prod}`, with empty digests |
| `demos/my-app/demo.yaml`, `README.md`, `DEMO-SCRIPT*.md` | Metadata and doc skeletons |
| `.github/workflows/demo-my-app.yml` | Pipeline caller: about 40 lines that call `devsecops.yml` |
| `platform/gitops/flux/my-app.yaml` | Namespaces `my-app-{dev,staging,prod}` and their Flux sources |

Then:

1. Write your app in `demos/my-app/app/` and keep the rules from [CONTRIBUTING](../CONTRIBUTING.md#adding-a-demo):
   Python 3.12, configuration through environment variables, health endpoints, tests.
2. In `deploy/base`, open the NetworkPolicy egress only to what the app calls.
   Keep the hardened pod spec (non-root, read-only root filesystem, resources, probes).
3. Credentials go in the optional `my-app-secrets` Secret, never in Git. See the [secrets guide](../docs/guides/secrets.md).
4. Push to `main`. The new caller runs the pipeline and pins the first digest in `overlays/dev`.
5. Deploy it next to the others:

   ```bash
   scripts/demo.sh up --demo my-app
   scripts/demo.sh status --demo my-app
   ```

6. Promote with `-f demo=my-app`.

## Tune the pipeline for a team

Two inputs in the caller workflow (`.github/workflows/demo-<name>.yml`) set how strict it is:

```yaml
    with:
      maturity-level: 2        # 0 foundation · 1 shift-left · 2 supply chain · 3 admission preview
      enforce-gates: G1,G3     # gates that block; the others only report
```

Start at the level the team already meets. Let new gates **report** for a few
sprints, then add them to `enforce-gates`. The cluster follows the same idea
with `dryrun → warn → deny`. Details in the [maturity model](../docs/pipeline/maturity-model.md).

Tool versions are pinned in `.github/actions/setup-security-tools/action.yml`.
Change them there, in one place, for every app.

## Clean up

```bash
scripts/demo.sh down                # removes what `up` created for the demo
scripts/demo.sh down --guardrails   # also Kyverno and the policies
```

Flux stays installed, and so does Gatekeeper when NKP provides it.

## When something fails

| Symptom | Where to look |
|---|---|
| A gate fails in CI | The job summary names the finding. Fix it, or record an accepted risk as in the [maturity model](../docs/pipeline/maturity-model.md#handling-accepted-risk) |
| `promote.yml` refuses to promote | The digest was not signed by **this** repository's `devsecops.yml` on `main` (step 1, item 3) |
| `up` waits on Flux forever | `kubectl -n demos-gitops describe kustomization <demo>-dev`: usually no egress to `github.com`, or a wrong `url:` |
| Pods in `ImagePullBackOff` | The package is private, or the cluster cannot reach `ghcr.io` |
| The signed image is rejected in prod | Kyverno cannot reach Sigstore, or the policy still names another repository |

More cases are in the [deploy guide](../docs/guides/deploy-on-nkp.md#troubleshooting)
and the [admission guardrails](../platform/policies/README.md).
