# GitHub repository setup

One-time settings for the pipeline to work end to end. Settings marked
*public only* are free on public repositories and need a paid plan on private ones.

| Setting | Where | Why |
|---|---|---|
| Allow GitHub Actions to create and approve pull requests | Settings → Actions → General → Workflow permissions | `promote.yml` opens promotion PRs |
| Workflow permissions: *Read repository contents* (default) | same | Least privilege. Each workflow requests what it needs |
| GHCR package visibility | Package → Settings → Change visibility | Public packages = no pull secret on the cluster |
| Branch ruleset on `main`: require PR + 1 review, require status checks | Settings → Rules (*public only*) | Four-eyes on code and on promotions |
| Allow `github-actions[bot]` to bypass the ruleset | Ruleset → Bypass list | The dev digest commit goes straight to `main` |
| Environments with required reviewers | Settings → Environments (*public only*) | Optional extra approval for prod |
| Code scanning (SARIF upload) | `upload-sarif: true` in caller (*public only*) | Findings in the Security tab |
| Dependabot alerts + updates | Settings → Code security | Dependency and action updates (`.github/dependabot.yml`) |

With the `gh` CLI:

```bash
gh api -X PUT repos/{owner}/{repo}/actions/permissions/workflow \
  -f default_workflow_permissions=read -F can_approve_pull_request_reviews=true
```

## Before making the repository public

- [ ] `gitleaks git .` clean on the full history
- [ ] No customer names, IPs, hostnames or HPOC details in docs or manifests
- [ ] License chosen (check Nutanix guidance for employee-published repos)
- [ ] Rulesets, code scanning and environments enabled (now free)
- [ ] Remove `secretRef` from the Flux examples (public repos need no credential)
