# Roteiro de demo: esteira DevSecOps no NKP

| | |
|---|---|
| Duração | 24 min (versão curta: 12 min, atos 1, 3 e 5) |
| Público | Times de plataforma/DevOps, segurança, liderança de TI |
| Mensagem | *"Só software verificado chega em produção, entregue pelo Git e governado pelo NKP. E dá para adotar em fases."* |

## Antes da demo (preparação, ~15 min)

- [ ] Cluster NKP acessível (VPN conectada), contexto do `kubectl` configurado
- [ ] hello-nkp implantado em dev, staging e prod ([como fazer](../../docs/pipeline/environments-and-promotion.md#deploying-on-nkp))
- [ ] Três abas no navegador, uma por ambiente (`kubectl port-forward` nas portas 8081/8082/8083, ou Ingress)
- [ ] Abas do GitHub: repositório, **Actions** e a última execução verde de `demo · hello-nkp`
- [ ] Opcional: UI do Kommander aberta em Workspace → Projects → CD
- [ ] Uma branch pronta para o ato 2: `git switch -c demo/leak`
- [ ] Guardrails instalados para o ato 5 ([como fazer](../../platform/policies/README.md#install-on-an-nkp-cluster))
- [ ] Imagem adulterada pronta para o ato 5: Actions → **demo · tampered image** → Run workflow, depois cole o comando `render-pods.sh` do resumo da execução

```bash
for e in dev:8081 staging:8082 prod:8083; do
  kubectl -n hello-nkp-${e%%:*} port-forward svc/hello-nkp ${e##*:}:80 >/dev/null &
done
```

## Ato 1: O cenário (3 min)

**Mostrar:** a [visão geral da esteira](../../docs/images/pipeline-overview.svg) (12 passos, 6 gates) e depois o [fluxo GitOps](../../docs/images/gitops-flow.svg).

**Falar:** "Segurança não é uma ferramenta no final, é uma sequência de
portões ao longo do caminho. Alguns rodam na esteira (shift-left), outros são
garantidos pela plataforma (shield-right). O NKP Ultimate é onde mora a metade
da plataforma: Flux, Gatekeeper, Harbor, Istio, Cilium e observabilidade já
vêm com ele."

**Mostrar:** as três abas dos ambientes. Apontar a versão (SHA do git) e a cor de cada ambiente.

## Ato 2: Um gate em ação (4 min)

**Fazer:** na branch `demo/leak`, adicionar um token falso ao app e abrir um PR:

```bash
echo 'GITHUB_TOKEN = "ghp_'"$(openssl rand -hex 18)"'"' >> demos/hello-nkp/app/src/app/main.py
git commit -am "feat: ajuste rapido" && git push -u origin demo/leak
gh pr create --fill
```

**Mostrar:** os checks do PR. O **G1 · Secret scan** falha, e nada é construído nem publicado.
Abrir o resumo do job.

**Falar:** "Isso nunca chegou ao registry nem ao cluster. A mesma verificação
roda no notebook do desenvolvedor como hook de pre-commit, então a maioria dos
vazamentos nem chega ao Git."

**Fazer:** fechar o PR e apagar a branch. Comentar que o token continua no
histórico da branch, e é por isso que o gate varre o histórico inteiro.

## Ato 3: Uma entrega limpa (6 min)

**Fazer:** mudar o valor padrão de `MESSAGE` em `demos/hello-nkp/app/src/app/main.py`
(por exemplo, colocando o nome do cliente), abrir um PR e fazer o merge.

**Mostrar (enquanto roda):** o grafo do workflow e o resumo **Gate report**:

- L0 lint + testes → L1 segredos, SAST, SCA/IaC → L2 scan da imagem **antes** do push
- SBOM (CycloneDX + SPDX), **assinatura Cosign keyless**, atestado do SBOM
- **GitOps update (dev)**: um commit que fixa o novo **digest** em `overlays/dev`

**Falar:** "A esteira nunca faz login no cluster. Ela altera o Git, e o Flux no
NKP puxa a mudança. Por isso funciona atrás de VPN ou firewall, e não existe
credencial do cluster no CI para ser roubada."

**Mostrar:** a aba de dev atualiza com a nova mensagem e o novo SHA, enquanto
staging e prod continuam iguais. Opcional: no Kommander, Project → CD mostra a sincronização.

Prova opcional:

```bash
cosign verify ghcr.io/thiagocoral/nutanix-coral-demos/hello-nkp@<digest> \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com \
  --certificate-identity-regexp '^https://github.com/thiagocoral/nutanix-coral-demos/'
```

## Ato 4: Promoção com quatro olhos (4 min)

**Fazer:** Actions → **promote** → `demo=hello-nkp, from=dev, to=staging`.

**Mostrar:** o workflow **verifica a assinatura primeiro** e depois abre um PR
que muda uma única linha: o digest em `overlays/staging`.

**Falar:** "Não reconstruímos a imagem para staging. É o mesmo artefato, bit a
bit, verificado de novo. O PR é a requisição de mudança: quem pediu, quem
aprovou e o que exatamente mudou."

**Fazer:** aprovar e fazer o merge. **Mostrar:** a aba de staging muda para a nova versão.
Repetir para prod se houver tempo (prod roda 2 réplicas, então o nome do pod alterna a cada refresh).

## Ato 5: O cluster diz não (4 min)

**Falar:** "Até aqui, a esteira provou que a imagem é boa. Agora o cluster
confere essa prova antes de qualquer coisa rodar. As mesmas regras em todos os
ambientes, em três modos: dev audita, staging avisa, prod bloqueia."

**Fazer:** testar o clássico ajuste rápido, `nginx:latest`, nos três ambientes.
É um dry run no servidor, então nada é criado:

```bash
bash platform/policies/demo/admission-check.sh platform/policies/demo/latest-pod.yaml
```

**Mostrar:** dev aceita, staging aceita com avisos e prod rejeita. Ler uma
mensagem em voz alta: registry desconhecido, tag mutável, roda como root, sem limites de recursos.

**Fazer:** o caso difícil, uma cópia adulterada da nossa própria imagem. Ela
está no registry certo, fixada por digest e totalmente endurecida. Só falta a assinatura:

```bash
bash platform/policies/demo/admission-check.sh ${TMPDIR:-/tmp}/demo-admission/tampered-pod.yaml
bash platform/policies/demo/admission-check.sh ${TMPDIR:-/tmp}/demo-admission/signed-pod.yaml
```

**Mostrar:** prod rejeita o pod adulterado com *"image is not signed by the
DevSecOps pipeline"*, e o assinado é aceito em todos os ambientes.

**Falar:** "Uma credencial do registry vazou e alguém publicou uma imagem
modificada. Mesmo assim, ela não roda em produção: só entra o que a nossa
esteira construiu e assinou. E a esteira roda essas mesmas políticas antes do
commit, então o desenvolvedor descobre no CI, não em produção."

## Ato 6: Adoção em fases (3 min)

**Mostrar:** os [níveis de maturidade](../../docs/images/maturity-levels.svg) e o workflow chamador:

```yaml
maturity-level: 3
enforce-gates: G1,G3
```

**Falar:** "Ninguém liga tudo no primeiro dia. Comece no nível 0, adicione os
scanners em modo *report* e só bloqueie quando a linha de base estiver limpa.
No cluster, vocês acabaram de ver o mesmo caminho: dryrun, warn, deny,
começando por produção."

**Próximos passos (fechamento):** Harbor no NKP bloqueando imagens vulneráveis
(G4), detecção em tempo de execução com Falco (G6) e runners dentro do NKP
para uma esteira 100% on-prem.

## Reset

```bash
git push origin --delete demo/leak 2>/dev/null; git branch -D demo/leak
# Opcional: voltar a MESSAGE original e deixar a esteira reimplantar dev
# Opcional: apagar a versão "tampered" em GitHub -> Packages -> hello-nkp
```

## Solução de problemas

| Sintoma | Correção |
|---|---|
| Pods em `ImagePullBackOff` | Pacote do GHCR privado: torne-o público ou crie um pull secret ([guia](../../docs/pipeline/environments-and-promotion.md#images-while-the-repo-is-private)) |
| Overlay mostra `not-built-yet` | A esteira ainda não rodou na `main`: rode `demo · hello-nkp` manualmente |
| promote: "not permitted to create pull requests" | Habilite conforme o [setup do GitHub](../../docs/guides/github-setup.md) |
| Flux não sincroniza | `kubectl -n demos-gitops get gitrepositories,kustomizations`. Confira a credencial enquanto o repositório for privado |
| G3 falha por CVE nova na imagem base | É um achado real: atualize a imagem base ou aceite temporariamente via `.trivyignore`, com justificativa |
| Ato 5: tudo ADMITTED, até em prod | Guardrails não instalados ou namespace sem o label: `kubectl get ns hello-nkp-prod --show-labels` |
| Ato 5: o pod assinado também é rejeitado | O Kyverno não consegue ler a assinatura: pacote do GHCR privado ou saída para o Sigstore bloqueada ([solução de problemas](../../platform/policies/README.md#troubleshooting)) |
