# Implementation Plan: Módulo Networking (terraform/modules/networking)

## Overview

Implementação da camada de rede do projeto Moodle no AWS Academy Learner Lab, conforme `requirements.md` (Requisitos 1–8) e `design.md`. O plano cria primeiro a estrutura raiz do Terraform (que ainda não existe no workspace: `terraform/versions.tf` com provider us-east-1 e `terraform/main.tf` raiz), depois o módulo `terraform/modules/networking` em três arquivos (`variables.tf`, `main.tf`, `outputs.tf`), e finaliza com verificação via pytest, `terraform fmt` e `terraform validate`.

Restrições aplicáveis a todas as tarefas:

- Região `us-east-1` exclusivamente.
- Nenhum recurso `aws_iam_*`, `aws_route53_*`, `aws_acm_*`, `aws_cloudfront_*`.
- Nenhum bloco `provider` dentro do módulo (`terraform/modules/networking`) — provider fica em `terraform/versions.tf`.
- Todo `.tf` criado (exceto `terraform/versions.tf`) contém ao menos um comentário `# TODO:` com texto descritivo.
- Nenhum segredo em texto literal; `ssh_allowed_cidr` é variável obrigatória sem default.
- Commits seguem Conventional Commits (`feat: ...`, `chore: ...`).
- Regras de SG como recursos standalone (`aws_vpc_security_group_ingress_rule`/`egress_rule`), nunca inline.

## Tasks

- [ ] 1. Estrutura raiz do Terraform
  - [ ] 1.1 Criar `terraform/versions.tf` com provider e versões
    - Criar o diretório `terraform/` e o arquivo `versions.tf` contendo `terraform { required_version, required_providers (aws ~> 5.0) }` e `provider "aws" { region = var.aws_region }` com `variable "aws_region" { default = "us-east-1" }`.
    - Arquivo isento de `# TODO:` (exclusão explícita do `tests/test_todo_comments.py`), mas pode conter TODO opcionalmente se ajudar o operador — não obrigatório aqui.
    - _Verificação:_ `terraform fmt -check` no diretório (ou checagem de sintaxe HCL se CLI indisponível).
    - _Requirements: 2.4, 7.6_

  - [ ] 1.2 Criar `terraform/main.tf` raiz instanciando o módulo networking
    - Criar `terraform/main.tf` com bloco `module "networking" { source = "./modules/networking" ... }` repassando `project_name` e `ssh_allowed_cidr` (obrigatória, lida de `terraform.tfvars` local — nunca commited).
    - Incluir `# TODO: preencher terraform.tfvars com ssh_allowed_cidr = "<seu-ip>/32"`.
    - Criar `terraform/terraform.tfvars.example` com as variáveis de exemplo e `# TODO:` (sem valores reais).
    - _Verificação:_ referências ao módulo resolvem após o passo 2 (terraform validate no passo 5).
    - _Requirements: 6.6, 8.3, 8.4_

- [ ] 2. Módulo Networking — variáveis (`variables.tf`)
  - [ ] 2.1 Criar `terraform/modules/networking/variables.tf` com as 6 variáveis e validações
    - `project_name` (string, default `"moodle-challenge"`), `vpc_cidr` (string, default `10.0.0.0/16`), `public_subnet_cidrs` (list(string), default `["10.0.1.0/24","10.0.2.0/24"]`), `private_subnet_cidrs` (list(string), default `["10.0.11.0/24","10.0.12.0/24"]`), `azs` (list(string), default `["us-east-1a","us-east-1b"]`), `ssh_allowed_cidr` (string, **sem default**, **sem sensitive**, obrigatória).
    - Cada variável com `description` de no mínimo 20 caracteres explicando finalidade e formato.
    - `validation` para `ssh_allowed_cidr`: (a) `condition = can(cidrnetmask(var.ssh_allowed_cidr))` com `error_message` descritivo (Requisito 4.2); (b) `condition = var.ssh_allowed_cidr != "0.0.0.0/0"` com `error_message` exigindo CIDR restrito ao IP do operador — o valor `0.0.0.0/0` deve ser REJEITADO com erro, não aceito com aviso (Requisito 4.4).
    - Nenhum bloco `provider` neste arquivo.
    - _Verificação:_ `pytest tests/test_todo_comments.py -v` deve reportar o arquivo como OK (após criação do diretório).
    - _Requirements: 8.1, 8.2, 8.3, 8.5, 4.2, 4.4_

- [ ] 3. Módulo Networking — recursos de rede (`main.tf`)
  - [ ] 3.1 Criar `aws_vpc` e subnets públicas/privadas via `for_each` com `zipmap`
    - `aws_vpc.main`: `cidr_block = var.vpc_cidr`, `enable_dns_hostnames = true`, `enable_dns_support = true`, tags `Name`, `Project`, `ManagedBy = "terraform"`, `Environment = "lab"`.
    - `aws_subnet.public` com `for_each = zipmap(var.azs, var.public_subnet_cidrs)`, `map_public_ip_on_launch = true`, tag `Name = "${var.project_name}-public-${each.key}"`; `aws_subnet.private` análogo com `map_public_ip_on_launch = false` e tag `-private-`.
    - _Verificação:_ contagem planejada de 1 VPC + 2 públicas (10.0.1.0/24 us-east-1a, 10.0.2.0/24 us-east-1b) + 2 privadas (10.0.11.0/24, 10.0.12.0/24).
    - _Requirements: 2.1, 2.2, 2.3, 2.5, 2.6_

  - [ ] 3.2 Criar IGW, route tables, `aws_route` e associações
    - `aws_internet_gateway.main` (`vpc_id = aws_vpc.main.id`).
    - `aws_route_table.public` + `aws_route.public_internet` (`0.0.0.0/0` → `gateway_id` do IGW) + `aws_route_table_association.public` com `for_each = aws_subnet.public` (2 associações).
    - `aws_route_table.private` **sem nenhum bloco `route` nem `aws_route`** + `aws_route_table_association.private` (2 associações).
    - _Verificação:_ exatamente 1 rota `0.0.0.0/0` na RT pública e zero na privada; 4 associações totais.
    - _Requirements: 3.1, 3.2, 3.3, 3.4, 3.5_

  - [ ] 3.3 Criar `terraform_data` de consistência AZ/CIDR
    - `terraform_data "subnet_az_consistency"` com `lifecycle.precondition` verificando `length(var.public_subnet_cidrs) == length(var.azs)` e `length(var.private_subnet_cidrs) == length(var.azs)`, `error_message` explícito (Requisito 8.6).
    - _Verificação:_ `terraform plan` com listas de tamanhos distintos falha com a mensagem antes de criar recursos.
    - _Requirements: 8.6_

  - [ ] 3.4 Criar `sg-app` e regras standalone
    - `aws_security_group.app` (sem blocos `ingress`/`egress` inline) + `aws_vpc_security_group_ingress_rule.app_http` (TCP 80, `cidr_ipv4 = "0.0.0.0/0"`), `aws_vpc_security_group_ingress_rule.app_ssh` (TCP 22, `cidr_ipv4 = var.ssh_allowed_cidr`), `aws_vpc_security_group_egress_rule.app_all` (`ip_protocol = "-1"`, `cidr_ipv4 = "0.0.0.0/0"`).
    - _Verificação:_ inspeção do plano: exatamente 2 ingress + 1 egress em sg-app; nenhuma regra inline.
    - _Requirements: 4.1, 4.3, 4.5, 7.5_

  - [ ] 3.5 Criar `sg-db` com ingresso 5432 por referência de SG
    - `aws_security_group.db` + `aws_vpc_security_group_ingress_rule.db_postgres` (TCP 5432, `referenced_security_group_id = aws_security_group.app.id`, **sem `cidr_ipv4`**), nenhuma outra regra de ingresso.
    - _Verificação:_ plano mostra única regra 5432 originada do sg-app; nenhum CIDR público em sg-db.
    - _Requirements: 5.1, 5.2, 5.4, 5.5_

  - [ ] 3.6 Adicionar comentários `# TODO:` e tags uniformes em `main.tf`
    - Ao menos um `# TODO:` descritivo no topo (ex.: revisar CIDRs/AZs conforme endereçamento final); todos os recursos com tags `Project`/`ManagedBy`/`Environment`.
    - _Verificação:_ `pytest tests/test_todo_comments.py -v` exit 0.
    - _Requirements: 1.4_

- [ ] 4. Módulo Networking — outputs (`outputs.tf`)
  - [ ] 4.1 Criar `terraform/modules/networking/outputs.tf` com os 5 outputs
    - `vpc_id = aws_vpc.main.id`; `public_subnet_ids = values(aws_subnet.public)[*].id` (ordem determinística por chave/AZ); `private_subnet_ids` análogo; `app_security_group_id = aws_security_group.app.id`; `db_security_group_id = aws_security_group.db.id`. Todos com `description`. Incluir `# TODO:` (ex.: confirmar nomes com módulos compute/database).
    - _Verificação:_ referências resolvem em `terraform validate`; formato `vpc-`/`subnet-`/`sg-` garantido por atributo (não literal).
    - _Requirements: 6.1, 6.2, 6.3, 6.4, 6.5, 6.6, 1.4_

- [ ] 5. Verificação e integração
  - [ ] 5.1 Rodar suíte pytest estrutural
    - `pytest tests/test_terraform_module_structure.py -v` e `pytest tests/test_todo_comments.py -v` — ambos exit 0.
    - _Requirements: 1.1, 1.5, 1.6_

  - [ ] 5.2 Rodar `terraform fmt`, `init -backend=false` e `validate`
    - `terraform fmt -check` (ou `terraform fmt`) em `terraform/`; `terraform init -backend=false`; `terraform validate` com `ssh_allowed_cidr` suprida via `-var` de teste — exit 0, sem variáveis obrigatórias sem valor.
    - Se o binário Terraform estiver indisponível, verificar sintaxe HCL manualmente (parse python-hcl2) e registrar a pendência.
    - _Requirements: 7.6, 1.2, 8.4_

  - [ ] 5.3 Verificar plano com credenciais do Lab (manual)
    - `terraform plan -var="ssh_allowed_cidr=<ip>/32"` — 17 to add, 0 change, 0 destroy; `terraform plan` sem a variável interrompe pedindo valor; `terraform plan -var="ssh_allowed_cidr=300.1.2.3/33"` falha na validação.
    - _Verificação:_ inspeção manual do plano contra a tabela de contagem do design.
    - _Requirements: 2.6, 3.4, 4.2, 8.4_

  - [ ] 5.4 Commit semântico
    - Commit dos arquivos criados com mensagens `feat: adiciona módulo networking com VPC, subnets e security groups` (e `chore: adiciona estrutura raiz do terraform` se separado). Nunca commiter `terraform.tfvars` nem `*.tfstate`.
    - _Requirements: 1.1, 7.4_

- [ ] 6. Checkpoint final
  - Ensure all tests pass, ask the user if questions arise.
  - Confirmar: pytest verde, `terraform validate` exit 0 (ou sintaxe verificada), plano com 17 recursos conforme design, nenhum recurso proibido (IAM/Route53/ACM/CloudFront), nenhum segredo em literal.

## Notes

- Tarefas marcadas com `*` são opcionais; nenhuma tarefa de teste deste plano foi marcada como opcional porque a suíte pytest é critério de aceitação dos Requisitos 1.5/1.6.
- PBT não se aplica (IaC declarativo, sem Correctness Properties no design) — verificação via testes estruturais, `terraform validate` e inspeção de plano.
- O passo 5.3 requer credenciais do Learner Lab e é manual; os demais são executáveis por agente de código.
- Cada tarefa referencia os critérios de aceitação correspondentes de `requirements.md` para rastreabilidade.

## Task Dependency Graph

```json
{
  "waves": [
    { "id": 0, "tasks": ["1.1"] },
    { "id": 1, "tasks": ["2.1", "3.1"] },
    { "id": 2, "tasks": ["1.2", "3.2", "3.3", "3.4", "3.5"] },
    { "id": 3, "tasks": ["3.6", "4.1"] },
    { "id": 4, "tasks": ["5.1", "5.2"] },
    { "id": 5, "tasks": ["5.3", "5.4"] }
  ]
}
```
