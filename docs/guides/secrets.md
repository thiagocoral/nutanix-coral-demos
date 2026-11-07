# Secrets for demos

Demos often need credentials (an NAI endpoint API key, S3 keys for Nutanix
Objects, a database password). The rules are:

- **Never commit a plaintext secret.** Gitleaks (G1) blocks it in pre-commit and in CI.
- **Apps read secrets from environment variables**, sourced from a Kubernetes
  Secret named `<app>-secrets`. Every demo's base Deployment has:

  ```yaml
  envFrom:
    - secretRef:
        name: <app>-secrets
        optional: true   # the app starts without it
  ```

Pick the option that fits the situation, from simplest to most production-like:

| # | Option | Good for | Secret lives in |
|---|---|---|---|
| 1 | Typed in the app UI at demo time | Quick demos, shared screens | Browser session only |
| 2 | `kubectl create secret` from a local `.env` | Delivering a ready-to-use demo | Cluster only |
| 3 | SOPS + age, decrypted by Flux | GitOps end-to-end, secrets versioned | Git (encrypted) |
| 4 | External Secrets Operator + Vault/OpenBao | Customer reference architecture | External vault |

## 1. Runtime input

Demos that call external services should offer a settings form, so the
presenter can paste a key for the current session. Keep it in memory or a
cookie-backed session only. Do not log it, and do not persist it.

## 2. From a local `.env` (recommended default)

Each demo may ship a `.env.example` listing the variables it needs. Copy it,
fill it in, then:

```bash
cp demos/<demo>/.env.example .env.<demo>      # .env* files are git-ignored
kubectl -n <app>-dev create secret generic <app>-secrets --from-env-file=.env.<demo>
kubectl -n <app>-dev rollout restart deployment/<app>
```

## 3. SOPS + age in Git (Flux decrypts)

Flux's kustomize-controller decrypts SOPS-encrypted manifests natively.

```bash
age-keygen -o age.agekey                               # keep this file out of Git
kubectl -n demos-gitops create secret generic sops-age --from-file=age.agekey
sops --encrypt --age <public-key> --encrypted-regex '^(data|stringData)$' \
  secret.yaml > deploy/overlays/dev/secret.enc.yaml
```

Then add `secret.enc.yaml` to the overlay and add this to the Flux Kustomization:

```yaml
spec:
  decryption:
    provider: sops
    secretRef:
      name: sops-age
```

## 4. External Secrets Operator (NKP native)

NKP Ultimate ships External Secrets Operator (pre-installed on the management
cluster since 2.16.1). Point a `ClusterSecretStore` at Vault/OpenBao (or a
cloud vault) and declare an `ExternalSecret` producing `<app>-secrets`. The
app does not change. This is the target for the level 3 platform work (see the
[roadmap](../roadmap.md)).
