# Using Harbor on NKP as the registry

> **Status: draft.** Steps still need validation on an HPOC cluster. UI labels
> may differ between NKP versions.

The pipeline publishes to GHCR by default. Switching to **Harbor**, which is
native in NKP Ultimate, keeps images inside the customer's environment and
enables gate **G4** (pulls of vulnerable images are denied). It is also a
natural **Nutanix Unified Storage** story: Harbor blobs go to **NUS Objects (S3)**.

## Why Harbor in the story

| Capability | Gate / step |
|---|---|
| Projects per team, RBAC, robot accounts | Step 7 – push |
| Trivy scan on push + scheduled rescans | Step 7 – continuous scanning |
| "Prevent vulnerable images from running" by severity | **G4** |
| Immutable tag rules | No `:latest`, no overwrites |
| Stores Cosign signatures, SBOMs and attestations as OCI artifacts | Evidence for audit |
| Proxy cache for Docker Hub / GHCR | Air-gapped and rate limits |
| Replication between sites | DR, edge |

## 1. Enable Harbor

In Kommander, enable **Harbor** from the platform applications of the
workspace or management cluster. For production-like setups, configure its
storage on **Nutanix Objects** (S3 bucket) and its database on **NDB**
(PostgreSQL), as in the reference architecture.

## 2. Prepare a project

1. Create project `nutanix-coral-demos` (private).
2. Project → Configuration: enable **Automatically scan images on push** and
   **Prevent vulnerable images from running** (severity: *Critical*). This is G4.
3. Add a **tag immutability** rule (`**`).
4. Create a **robot account** with *push* + *pull* on the project.

## 3. Point the pipeline at Harbor

Harbor must be reachable from the CI runners. GitHub-hosted runners cannot
reach a cluster behind the Nutanix VPN, so this step goes together with
**self-hosted runners on NKP** (ARC). See the [roadmap](../roadmap.md).

Add repository secrets `HARBOR_USERNAME` and `HARBOR_PASSWORD` (robot
account), then in the demo's caller workflow:

```yaml
jobs:
  devsecops:
    uses: ./.github/workflows/devsecops.yml
    with:
      app-name: hello-nkp
      app-path: demos/hello-nkp/app
      deploy-path: demos/hello-nkp/deploy
      registry: harbor.example.com
      image-namespace: nutanix-coral-demos
    secrets:
      registry-username: ${{ secrets.HARBOR_USERNAME }}
      registry-password: ${{ secrets.HARBOR_PASSWORD }}
```

Update `newName` in the overlays to `harbor.example.com/nutanix-coral-demos/hello-nkp`.

## 4. Pulling from the cluster

If Harbor uses a certificate from a private CA, the nodes must trust it, or
pulls fail with `x509` errors. NKP lets you configure registry mirrors/CAs at
cluster creation. Create an image pull secret from a *pull-only* robot account.

## 5. Proxy cache (optional)

Create a **proxy cache** project for `ghcr.io` and/or Docker Hub, and reference
images as `harbor.example.com/<proxy-project>/<path>`. This is useful when the
cluster has no direct internet access.
