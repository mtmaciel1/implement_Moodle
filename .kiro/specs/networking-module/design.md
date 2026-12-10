# Design Document — Módulo Networking (`terraform/modules/networking`)

## Overview

O módulo Networking é o primeiro módulo Terraform do projeto Moodle no AWS Academy Learner Lab e provisiona toda a camada de rede: VPC, 2 subnets públicas, 2 subnets privadas, Internet Gateway, route tables pública e privada com suas associações, e os security groups `sg-app` (EC2) e `sg-db` (RDS). Os outputs (`vpc_id`, `public_subnet_ids`, `private_subnet_ids`, `app_security_group_id`, `db_security_group_id`) serão consumidos pelos módulos `compute` e `database` em fases posteriores.

Este design atende integralmente aos requisitos definidos em `requirements.md` (Requisitos 1–8) e respeita as restrições do Learner Lab: região `us-east-1`, sem recursos IAM, Route 53, ACM ou CloudFront, e sem credenciais em texto literal.

**Avaliação de PBT**: este componente é Infrastructure as Code (Terraform declarativo), sem função pura com comportamento variável por entrada. PBT não se aplica ao módulo em si — a verificação é feita com testes estruturais em pytest (já existentes na suíte), `terraform validate` e inspeção de `terraform plan`. Por isso, este documento não contém seção de Correctness Properties.

## Goals

- Provisionar a topologia de rede completa com exatamente: 1 VPC, 2 subnets públicas, 2 subnets privadas, 1 IGW, 2 route tables (1 pública com rota `0.0.0.0/0 → IGW`, 1 privada sem rota para internet) e 4 associações de route table.
- Criar `sg-app` com ingresso TCP 80 de `0.0.0.0/0` e TCP 22 de `var.ssh_allowed_cidr`; egress IPv4 total.
- Criar `sg-db` com ingresso TCP 5432 exclusivamente por referência de security group ao `sg-app` (nunca CIDR).
- Expor os 5 outputs contratados, com formatos de ID válidos da AWS (`vpc-`, `subnet-`, `sg-`).
- Passar na suíte estrutural: `main.tf`/`variables.tf`/`outputs.tf` presentes, não vazios, cada um com `# TODO:`.
- Passar em `terraform validate` e produzir `terraform plan` limpo (ver contagem de recursos em Arquitetura).
- Validar variáveis na entrada: CIDR IPv4 válido para `ssh_allowed_cidr`, **rejeição** de `0.0.0.0/0` com erro de validação, e consistência de contagem entre listas de CIDRs e AZs.

## Non-Goals

- Provisionar EC2, RDS, NAT Gateway, VPC endpoints ou peering (escopo dos módulos compute/database ou fases futuras).
- Configurar provider, backend ou state remoto — já definidos em `terraform/versions.tf` na raiz; o módulo **não declara bloco `provider`**.
- Criar qualquer recurso IAM; o `LabInstanceProfile`/`LabRole` será referenciado via data source no módulo compute, não aqui.
- DNS customizado, TLS/HTTPS, CDN (bloqueados no Learner Lab).
- Infraestrutura de alta disponibilidade além das 2 AZs exigidas pelo `aws_db_subnet_group` do RDS.

## Architecture

### Topologia

```mermaid
graph TD
    INTERNET["Internet"]

    subgraph VPC["VPC 10.0.0.0/16 (us-east-1, DNS hostnames+support)"]
        IGW["aws_internet_gateway"]

        subgraph PUB["Subnets públicas (map_public_ip_on_launch = true)"]
            PUBA["10.0.1.0/24 — us-east-1a"]
            PUBB["10.0.2.0/24 — us-east-1b"]
        end

        subgraph PRIV["Subnets privadas (sem rota para internet)"]
            PRVA["10.0.11.0/24 — us-east-1a"]
            PRVB["10.0.12.0/24 — us-east-1b"]
        end

        RTPUB["Route table pública\n0.0.0.0/0 → IGW"]
        RTPRIV["Route table privada\n(sem rotas)"]
        SGAPP["sg-app\nin: TCP 80 (0.0.0.0/0), TCP 22 (ssh_allowed_cidr)\nout: all → 0.0.0.0/0"]
        SGDB["sg-db\nin: TCP 5432 ← sg-app (SG ref)"]
    end

    INTERNET -->|":80 / :22"| IGW
    IGW --> RTPUB
    RTPUB --> PUBA
    RTPUB --> PUBB
    RTPRIV --> PRVA
    RTPRIV --> PRVB
    SGDB -.->|referência SG| SGAPP
```

### Contagem de recursos planejados (Requisito 2.6)

| Recurso | Quantidade |
|---|---|
| `aws_vpc` | 1 |
| `aws_subnet` pública | 2 |
| `aws_subnet` privada | 2 |
| `aws_internet_gateway` | 1 |
| `aws_route_table` (pública + privada) | 2 |
| `aws_route` (0.0.0.0/0 → IGW, na RT pública) | 1 |
| `aws_route_table_association` | 4 |
| `aws_security_group` (sg-app, sg-db) | 2 |
| `aws_vpc_security_group_ingress_rule` | 3 (80, 22, 5432) |
| `aws_vpc_security_group_egress_rule` | 1 (sg-app all) |
| `terraform_data` (subnet_az_consistency, precondition 8.6) | 1 |
| **Total** | **20** |

> A rota `0.0.0.0/0` é declarada como `aws_route` separado (não inline na route table) para facilitar inspeção no plano e satisfazer o critério "exatamente uma rota" de forma verificável. Se preferido, pode ser bloco `route` inline; a decisão e o trade-off estão em Trade-offs.

## Components and Interfaces

### Estrutura de arquivos (Requisito 1)

```
terraform/modules/networking/
├── main.tf       # todos os recursos de rede
├── variables.tf  # variáveis de entrada + validações
└── outputs.tf    # outputs exportados
```

Cada arquivo contém ao menos um comentário `# TODO:` descritivo (exigência do `tests/test_todo_comments.py`). Exemplos de posicionamento: em `main.tf`, um `# TODO: revisar CIDRs das subnets conforme endereçamento final do Lab`; em `variables.tf`, `# TODO: preencher ssh_allowed_cidr no terraform.tfvars com seu IP público (/32)`; em `outputs.tf`, `# TODO: confirmar nomes dos outputs com os módulos compute e database`. Todo recurso também recebe tag `Name` com `var.project_name` (estratégia de tagging uniforme: `Project = var.project_name`, `ManagedBy = "terraform"`, `Environment = "lab"`).

### Interface — variáveis (Requisito 8)

| Variável | Tipo | Default | Obrigatória | Validação |
|---|---|---|---|---|
| `project_name` | `string` | `"moodle-challenge"` | não | descrição ≥20 chars |
| `vpc_cidr` | `string` | `"10.0.0.0/16"` | não | — |
| `public_subnet_cidrs` | `list(string)` | `["10.0.1.0/24","10.0.2.0/24"]` | não | — |
| `private_subnet_cidrs` | `list(string)` | `["10.0.11.0/24","10.0.12.0/24"]` | não | — |
| `azs` | `list(string)` | `["us-east-1a","us-east-1b"]` | não | — |
| `ssh_allowed_cidr` | `string` | — (sem `default`, sem `sensitive`) | **sim** | CIDR IPv4 válido; **rejeita `0.0.0.0/0`** |

Blocos `validation` em `variables.tf`:

- `ssh_allowed_cidr`: dois blocos `validation`: (a) formato válido — `condition = can(cidrnetmask(var.ssh_allowed_cidr))`, pois `cidrnetmask` falha para CIDR inválido; (b) **rejeição de `0.0.0.0/0`** — `condition = var.ssh_allowed_cidr != "0.0.0.0/0"` com `error_message` exigindo CIDR restrito ao IP do operador (ex.: `203.0.113.10/32`), pois o enunciado exige SSH restrito ao IP do operador. Ambos os blocos falham antes do plan/apply, sem criar nenhum recurso (Requisitos 4.2 e 4.4).

- Contagem consistente (Requisito 8.6): em uma variável `azs` não é possível validar cruzando outras variáveis. A validação cruzada ocorre em `main.tf` via `precondition` do `terraform_data`-equivalente ou, de forma pragmática, pelo próprio `for_each`/índice: se `length(public_subnet_cidrs) != length(azs)`, a expressão `azs[count.index]` falha no plan com erro de índice. Para mensagem explícita, adicionamos um recurso `terraform_data "subnet_az_consistency"` (sem efeitos na AWS) com `lifecycle.precondition` verificando `length(var.public_subnet_cidrs) == length(var.azs)` e `length(var.private_subnet_cidrs) == length(var.azs)`, com `error_message` descritivo. `terraform_data` é suportado no Terraform ≥1.4 e não cria recursos na AWS.

### Interface — outputs (Requisito 6)

| Output | Conteúdo | Formato esperado |
|---|---|---|
| `vpc_id` | `aws_vpc.main.id` | `vpc-...` |
| `public_subnet_ids` | `aws_subnet.public[*].id` | lista com 2 `subnet-...` |
| `private_subnet_ids` | `aws_subnet.private[*].id` | lista com 2 `subnet-...` |
| `app_security_group_id` | `aws_security_group.app.id` | `sg-...` |
| `db_security_group_id` | `aws_security_group.db.id` | `sg-...` |

`public_subnet_ids` e `private_subnet_ids` são `values(...)` ordenados por chave do `for_each` (AZ), garantindo ordem determinística `us-east-1a`, `us-east-1b`.

## Data Models

Não há modelo de dados persistente próprio; o "modelo" do módulo é o grafo de recursos Terraform acima. Os contratos relevantes para os módulos consumidores:

- `compute` usará `public_subnet_ids[0]` (AZ us-east-1a) e `app_security_group_id`.
- `database` usará `private_subnet_ids` (ambas as AZs, para o `aws_db_subnet_group`) e `db_security_group_id`.
- O estado Terraform (local ou S3) registra os IDs reais; os outputs referenciam atributos, nunca literais, garantindo identidade com os recursos criados (Requisito 6.6).

### Design recurso a recurso (`main.tf`)

```hcl
# TODO: revisar CIDRs e AZs conforme endereçamento final do Lab

resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_hostnames = true
  enable_dns_support    = true
  tags = { Name = "${var.project_name}-vpc", Project = var.project_name, ... }
}

# Subnets via for_each sobre mapa zipmap(azs, cidrs)
resource "aws_subnet" "public" {
  for_each                = zipmap(var.azs, var.public_subnet_cidrs)
  vpc_id                  = aws_vpc.main.id
  cidr_block              = each.value
  availability_zone       = each.key
  map_public_ip_on_launch = true
  tags = { Name = "${var.project_name}-public-${each.key}" }
}
# aws_subnet.private: análogo, map_public_ip_on_launch = false, tag "...-private-..."

resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id
  tags   = { Name = "${var.project_name}-igw" }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id
  tags   = { Name = "${var.project_name}-public-rt" }
}

resource "aws_route" "public_internet" {
  route_table_id         = aws_route_table.public.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.main.id
}

resource "aws_route_table_association" "public" {
  for_each       = aws_subnet.public
  subnet_id      = each.value.id
  route_table_id = aws_route_table.public.id
}

resource "aws_route_table" "private" {
  vpc_id = aws_vpc.main.id
  tags   = { Name = "${var.project_name}-private-rt" }
}
resource "aws_route_table_association" "private" {
  for_each       = aws_subnet.private
  subnet_id      = each.value.id
  route_table_id = aws_route_table.private.id
}
# (route table privada: nenhum bloco route, nenhum aws_route)

resource "aws_security_group" "app" {
  name        = "${var.project_name}-sg-app"
  description = "HTTP + SSH para a EC2 Moodle"
  vpc_id       = aws_vpc.main.id
  # sem blocos ingress/egress inline (Requisito 7.5)
}

resource "aws_vpc_security_group_ingress_rule" "app_http" {
  security_group_id = aws_security_group.app.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 80
  to_port           = 80
  ip_protocol        = "tcp"
}
resource "aws_vpc_security_group_ingress_rule" "app_ssh" {
  security_group_id = aws_security_group.app.id
  cidr_ipv4         = var.ssh_allowed_cidr
  from_port         = 22
  to_port           = 22
  ip_protocol        = "tcp"
}
resource "aws_vpc_security_group_egress_rule" "app_all" {
  security_group_id = aws_security_group.app.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"   # todos os protocolos/portas
}

resource "aws_security_group" "db" {
  name        = "${var.project_name}-sg-db"
  description = "PostgreSQL apenas da EC2 (sg-app)"
  vpc_id       = aws_vpc.main.id
}

resource "aws_vpc_security_group_ingress_rule" "db_postgres" {
  security_group_id            = aws_security_group.db.id
  referenced_security_group_id = aws_security_group.app.id  # SG ref, nunca CIDR
  from_port                    = 5432
  to_port                      = 5432
  ip_protocol                  = "tcp"
}
```

O recurso `terraform_data.subnet_az_consistency` com `precondition` fecha a validação de contagem antes de qualquer create (Requisito 8.6); a falha do IGW (Requisito 3.5) é coberta pela ordem natural do grafo de dependência: as `aws_route_table_association` dependem de `aws_route_table.public`, que não referencia o IGW, mas a `aws_route` sim — em falha do IGW o apply aborta e as associações pendentes não são criadas (comportamento padrão do Terraform em erro de dependência; associações já criadas permanecem, preservando o estado).

## Error Handling

| Cenário | Comportamento esperado |
|---|---|
| `ssh_allowed_cidr` ausente | Terraform interrompe antes do plan pedindo o valor (variável obrigatória, Requisito 8.4) |
| `ssh_allowed_cidr` CIDR inválido | `validation` com `can(cidrnetmask(...))` falha antes do apply, nenhum recurso criado (Requisito 4.2) |
| `ssh_allowed_cidr = 0.0.0.0/0` | `validation` rejeita o valor com erro antes do plan; nenhum recurso criado (Requisito 4.4) |
| Contagem CIDRs ≠ contagem AZs | `precondition` do `terraform_data` falha no plan com mensagem explícita (Requisito 8.6) |
| Falha na criação do IGW | Apply aborta; associações de RT pendentes não são criadas (Requisito 3.5) |
| Output ausente/vazio em consumidor | Referência do módulo consumidor falha na validação com erro no output correspondente (Requisito 6.5) |
| Recurso fora da lista permitida | Rejeitado em revisão/teste estrutural; lista permitida fixa (Requisito 7.1) |

Sem tratamento de runtime adicional — módulo IaC declarativo; erros de permissão do Lab (`AccessDenied`) não são tratáveis no código, apenas evitados respeitando a lista de recursos permitidos.

## Testing Strategy

PBT não se aplica (IaC declarativo, sem função pura do módulo). Estratégia de verificação em três camadas:

1. **Testes estruturais (pytest, já existentes)**
   - `pytest tests/test_terraform_module_structure.py -v` — presença de `main.tf`, `variables.tf`, `outputs.tf` no diretório do módulo.
   - `pytest tests/test_todo_comments.py -v` — cada `.tf` contém `# TODO:`.
   - Testes manuais/CI adicionais sugeridos (podem virar arquivos futuros em `tests/`): parse HCL (biblioteca `python-hcl2`) verificando contagem de recursos por tipo, ausência de `aws_iam_*`/`aws_route53_*`/`aws_acm_*`/`aws_cloudfront_*`, ausência de blocos `ingress`/`egress` inline em `aws_security_group`, presença de `referenced_security_group_id` (não `cidr_ipv4`) na regra 5432, e defaults das variáveis conforme Requisito 8.2.

2. **Validação estática do Terraform (CI — `terraform-validate.yml`)**
   - `terraform fmt -check` no diretório `terraform/`.
   - `terraform init -backend=false && terraform validate` — saída 0, sem variáveis obrigatórias sem valor em modo non-interactive quando `ssh_allowed_cidr` é suprida via `-var` de teste.

3. **Plano (manual, com credenciais do Lab)**
   - `terraform plan -var="ssh_allowed_cidr=<ip>/32"` — plano com 20 to add, 0 change, 0 destroy; inspeção de: 1 VPC, 2+2 subnets nas AZs corretas, 1 IGW, rota `0.0.0.0/0` apenas na RT pública, regras de SG conforme tabela acima.
   - `terraform plan` **sem** `ssh_allowed_cidr` — deve interromper pedindo o valor (Requisito 8.4).
   - `terraform plan -var="ssh_allowed_cidr=300.1.2.3/33"` — deve falhar na validação (Requisito 4.2).
   - `terraform plan -var="ssh_allowed_cidr=0.0.0.0/0"` — deve falhar na validação, rejeitando o CIDR aberto (Requisito 4.4).

4. **Verificação de integração (fase compute/database)** — os outputs alimentam EC2/RDS; a conformidade final (RDS `publicly_accessible = false`, porta 5432 só do sg-app) é verificada por plano dos módulos consumidores e teste de conectividade após o apply.

### Rastreabilidade Requisitos → Design

| Requisito | Onde é atendido |
|---|---|
| 1 (estrutura de arquivos + TODO) | Components/Interface, arquivos com `# TODO:` |
| 2 (VPC/subnets) | Arquitetura + `aws_vpc`/`aws_subnet` em Data Models |
| 3 (IGW/RTs) | Arquitetura + `aws_route` separado |
| 4 (sg-app) | Regras `app_http`/`app_ssh`/`app_all` |
| 5 (sg-db) | Regra `db_postgres` com SG reference |
| 6 (outputs) | Tabela de outputs |
| 7 (Lab constraints) | Lista fixa de recursos, sem IAM/Route53/ACM/CloudFront, regras standalone |
| 8 (variáveis) | Tabela de variáveis + validações + `terraform_data` precondition |
