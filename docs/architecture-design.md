# Design de Arquitetura — Moodle na AWS (AWS Academy Learner Lab)

---

## Visão Geral

Esta solução implanta o Moodle 4.1 em uma infraestrutura gerenciada por Terraform na região **us-east-1 (N. Virginia)**, única região disponível no AWS Academy Learner Lab. O objetivo é colocar uma instância funcional do Moodle em produção na AWS com custo mínimo, usando exclusivamente os serviços liberados pelo ambiente do Lab.

A aplicação roda em uma instância **EC2 t3.micro** com Amazon Linux 2023. O Docker Engine e o Docker Compose v2 são instalados via `user_data.sh` no primeiro boot, e o Moodle é levantado como contêiner a partir do `Dockerfile` e do `docker-compose.yml` do repositório. O banco de dados é um **RDS PostgreSQL 15 (db.t3.micro)** gerenciado pela AWS, em subnets privadas, sem acesso público.

A rede é uma **VPC dedicada** (`10.0.0.0/16`) com duas subnets públicas e duas privadas distribuídas em duas zonas de disponibilidade (`us-east-1a` e `us-east-1b`). A EC2 fica na subnet pública e recebe IP público automático para servir o Moodle na porta 80. O RDS fica nas subnets privadas e só aceita conexões vindas do Security Group da EC2, na porta 5432.

Três restrições do Learner Lab moldaram as decisões de design: **IAM não pode ser gerenciado** (roles, policies e instance profiles são criados pelo Lab — usamos o `LabInstanceProfile` via data source); **Route 53, ACM e CloudFront são bloqueados** (o acesso ao Moodle é feito pelo DNS público automático da EC2 via HTTP); e **t3.micro é o teto de custo razoável** para o Lab (o template original citava t3.medium, mas t3.micro é suficiente para a carga de desenvolvimento com swap de 2 GB configurado no user_data).

---

## Diagrama de Arquitetura

```mermaid
graph TD
    Internet(["🌐 Internet"])

    subgraph VPC["VPC — 10.0.0.0/16 (us-east-1)"]

        IGW["Internet Gateway<br/>(moodle-challenge-igw)"]

        subgraph PublicAZa["Subnet pública us-east-1a<br/>10.0.1.0/24"]
            EC2["EC2 t3.micro<br/>Amazon Linux 2023<br/>Moodle 4.1 (Docker)<br/>── porta 80 (HTTP)<br/>── porta 22 (SSH → seu IP)"]
        end

        subgraph PublicAZb["Subnet pública us-east-1b<br/>10.0.2.0/24"]
            note_pub["(reserva / expansão futura)"]
        end

        subgraph PrivateAZa["Subnet privada us-east-1a<br/>10.0.11.0/24"]
            RDS["RDS PostgreSQL 15<br/>db.t3.micro · 20 GB gp2<br/>── porta 5432"]
        end

        subgraph PrivateAZb["Subnet privada us-east-1b<br/>10.0.12.0/24"]
            note_priv["(subnet group RDS —<br/>exige 2 AZs distintas)"]
        end

        SG_APP["🛡 sg-app<br/>in: 80/tcp 0.0.0.0/0<br/>in: 22/tcp &lt;seu-ip&gt;/32<br/>out: tudo"]
        SG_DB["🛡 sg-db<br/>in: 5432/tcp ← sg-app<br/>(sem acesso público)"]
    end

    Internet -->|"HTTP :80"| IGW
    Internet -->|"SSH :22 (IP restrito)"| IGW
    IGW --> EC2
    EC2 --- SG_APP
    RDS --- SG_DB
    EC2 -->|"PostgreSQL :5432<br/>(dentro da VPC)"| RDS
```

> **Legenda:** A Route Table pública associa as subnets públicas ao IGW com rota `0.0.0.0/0`. A Route Table privada não tem rota para a internet — o RDS só é alcançável de dentro da VPC.

---

## Decisões de Design

| Componente | Escolha | Justificativa |
|---|---|---|
| Tipo de instância EC2 | `t3.micro` | O Learner Lab tem orçamento limitado; t3.micro é suficiente para a carga de desenvolvimento. O template original citava t3.medium, mas a variável `ec2_instance_type` tem default `t3.micro` e pode ser sobrescrita no `terraform.tfvars` se necessário. Um swap de 2 GB é configurado pelo `user_data.sh` para compensar o 1 GB de RAM. |
| Engine do banco de dados | RDS PostgreSQL 15 | O Moodle 4.1 tem suporte oficial a PostgreSQL e a imagem Docker do projeto já usa `pdo_pgsql`/`pgsql` como driver. O RDS gerenciado elimina a necessidade de administrar backups e patches do banco manualmente. |
| Classe da instância RDS | `db.t3.micro` | Menor classe disponível no Learn Lab; atende a carga de desenvolvimento/avaliação do projeto sem comprometer o orçamento. |
| Armazenamento RDS | 20 GB gp2, criptografado | Mínimo razoável para o banco do Moodle em ambiente de lab; `storage_encrypted = true` sem custo adicional no gp2. |
| AMI da EC2 | Amazon Linux 2023 (data source `aws_ami`) | AMI oficial e mantida pela AWS; o `dnf` é o gerenciador de pacotes padrão do AL2023, que inclui o Docker Engine sem PPAs externos. O data source garante que sempre se usa a AMI mais recente sem fixar IDs. |
| Topologia de rede | 2 subnets públicas + 2 subnets privadas (2 AZs) | A EC2 fica na subnet pública de us-east-1a e precisa de IP público para servir o Moodle; a segunda subnet pública fica reservada para expansão (ex.: ALB, que exige 2 AZs). O RDS deve ficar em subnets privadas por segurança (`publicly_accessible = false`). O `aws_db_subnet_group` exige no mínimo 2 AZs distintas, por isso duas subnets privadas em `us-east-1a` e `us-east-1b`. |
| Acesso IAM na EC2 | `LabInstanceProfile` via data source | O Learner Lab bloqueia a criação de recursos IAM (`aws_iam_role`, `aws_iam_instance_profile` etc.) com `AccessDenied`. O instance profile pré-provisionado pelo Lab é referenciado com `data "aws_iam_instance_profile" "lab"`. |
| DNS / TLS | DNS público automático da EC2, HTTP | Route 53, ACM e CloudFront são bloqueados no Learner Lab. O acesso ao Moodle é feito pelo DNS automático da EC2 (`ec2-X-X-X-X.compute-1.amazonaws.com`) exportado como output `ec2_public_dns`. |
| Segredos sensíveis | `sensitive = true`, sem `default`, via `terraform.tfvars` local | `db_username` e `db_password` são `sensitive` e, junto com `ssh_allowed_cidr`, nunca têm valor padrão no código. Os valores ficam apenas no `terraform.tfvars` local, que está no `.gitignore`. O repositório versiona apenas `terraform.tfvars.example`. |
| Security Group do RDS | Referência de SG, não CIDR | A regra de ingresso na porta 5432 usa `referenced_security_group_id = sg-app`, não um bloco CIDR. Isso garante que apenas instâncias com o sg-app podem conectar ao banco, independentemente de IPs. |

---

## Componentes

### VPC

**Recurso:** `aws_vpc.main` (módulo `networking`)

CIDR `10.0.0.0/16`, região `us-east-1`. `enable_dns_hostnames = true` e `enable_dns_support = true` são obrigatórios para que o RDS gere um endpoint DNS resolúvel dentro da VPC e para que a EC2 receba o DNS público automático da AWS. Todas as tags seguem o padrão `Project = moodle-challenge`, `ManagedBy = terraform`, `Environment = lab`.

### Subnets

**Recurso:** `aws_subnet.public` e `aws_subnet.private` (módulo `networking`, criados com `for_each` sobre o mapa AZ → CIDR)

| Nome | Tipo | CIDR | AZ | Recurso hospedado |
|---|---|---|---|---|
| `moodle-challenge-public-us-east-1a` | Pública | `10.0.1.0/24` | us-east-1a | EC2 (Moodle) |
| `moodle-challenge-public-us-east-1b` | Pública | `10.0.2.0/24` | us-east-1b | Reserva / expansão |
| `moodle-challenge-private-us-east-1a` | Privada | `10.0.11.0/24` | us-east-1a | RDS PostgreSQL (subnet group) |
| `moodle-challenge-private-us-east-1b` | Privada | `10.0.12.0/24` | us-east-1b | RDS PostgreSQL (subnet group) |

As subnets públicas têm `map_public_ip_on_launch = true`. As privadas têm `map_public_ip_on_launch = false`.

### Internet Gateway e Route Table

**Recursos:** `aws_internet_gateway.main`, `aws_route_table.public`, `aws_route.public_internet`, `aws_route_table_association.public` (módulo `networking`)

O Internet Gateway `moodle-challenge-igw` é anexado à VPC. A Route Table pública tem uma única rota: `0.0.0.0/0 → IGW`. Ambas as subnets públicas são associadas a essa tabela via `aws_route_table_association`.

A Route Table privada (`moodle-challenge-private-rt`) não tem nenhuma rota para a internet — o RDS fica completamente isolado da rede pública. As duas subnets privadas são associadas a ela.

### Security Group — EC2

**Recurso:** `aws_security_group.app` + regras standalone (módulo `networking`)

| Direção | Porta | Protocolo | Origem | Finalidade |
|---|---|---|---|---|
| Ingresso | 80 | TCP | `0.0.0.0/0` | Acesso HTTP ao Moodle por qualquer usuário |
| Ingresso | 22 | TCP | `<seu-ip>/32` | SSH restrito ao IP do operador (valor de `ssh_allowed_cidr` no `terraform.tfvars`) |
| Egresso | Todos | Todos | `0.0.0.0/0` | Permitir downloads (Docker images, pacotes dnf, repositório Git) |

As regras são declaradas como recursos `aws_vpc_security_group_ingress_rule` / `aws_vpc_security_group_egress_rule` separados (nunca blocos `ingress`/`egress` inline), seguindo a prática recomendada pelo provider AWS v5.

### Security Group — RDS

**Recurso:** `aws_security_group.db` + regra standalone (módulo `networking`)

| Direção | Porta | Protocolo | Origem | Finalidade |
|---|---|---|---|---|
| Ingresso | 5432 | TCP | `sg-app` (referência de SG) | PostgreSQL acessível apenas pela EC2 Moodle |

Sem regra de egresso explícita (o RDS não inicia conexões de saída). A origem é `referenced_security_group_id`, não um CIDR — qualquer instância com o `sg-app` pode conectar; instâncias sem ele não conseguem, independentemente do IP.

### Instância EC2

**Recurso:** `aws_instance.moodle` (módulo `compute`)

- **Tipo:** `t3.micro` (2 vCPUs, 1 GB RAM; swap de 2 GB adicionado pelo user_data)
- **AMI:** Amazon Linux 2023 mais recente (data source `aws_ami`, filtro `al2023-ami-2023.*-x86_64`, owner `amazon`)
- **Subnet:** pública `us-east-1a` (primeiro elemento de `public_subnet_ids`)
- **Key pair:** `vockey` (par pré-criado pelo Learner Lab; usar a chave `.pem` baixada do portal)
- **Instance profile:** `LabInstanceProfile` (data source — criação de IAM é bloqueada no Lab)
- **Volume raiz:** 20 GB gp3, criptografado (`encrypted = true`)
- **user_data.sh:** instala Docker Engine + Compose v2 + Buildx via plugins CLI, configura 2 GB de swap, clona o repositório (`repo_branch`), gera o arquivo `docker/.env` com as credenciais do RDS, cria o `aws-override.yml` que mapeia a porta 80, aguarda o RDS responder na 5432 e sobe o contêiner Moodle com `docker compose up -d --build`.

### RDS PostgreSQL

**Recurso:** `aws_db_instance.moodle` + `aws_db_subnet_group.this` (módulo `database`)

- **Engine:** PostgreSQL 15
- **Classe:** `db.t3.micro` (2 vCPUs, 1 GB RAM)
- **Armazenamento:** 20 GB gp2, criptografado
- **Multi-AZ:** `false` (Learner Lab não suporta Multi-AZ de forma confiável no orçamento)
- **`publicly_accessible`:** `false` — o banco só é alcançável de dentro da VPC
- **Subnet group:** `moodle-challenge-db-subnets`, cobrindo `us-east-1a` e `us-east-1b` (exigência do RDS para criar um subnet group)
- **Security Group:** `sg-db` (porta 5432 apenas a partir do `sg-app`)
- **Backups:** `backup_retention_period = 0` e `skip_final_snapshot = true` para evitar custos e simplificar a destruição no Lab
- **`apply_immediately`:** `true` — mudanças de configuração são aplicadas imediatamente, sem aguardar a janela de manutenção

---

## Segurança

**Isolamento de rede:** o RDS está em subnets privadas sem rota para a internet e com `publicly_accessible = false`. Mesmo que alguém descubra o endpoint do banco, não consegue conectar de fora da VPC.

**Menor privilégio nos Security Groups:** a porta 5432 no `sg-db` aceita tráfego apenas do `sg-app` via referência de Security Group, não de um CIDR. A porta 22 no `sg-app` aceita apenas o CIDR do operador definido em `ssh_allowed_cidr` no `terraform.tfvars` local — a variável tem validação que rejeita `0.0.0.0/0`. A porta 80 é aberta ao mundo, como exige uma aplicação web pública.

**Gerenciamento de credenciais:** `db_username` e `db_password` são declarados com `sensitive = true` e sem `default` no Terraform; `ssh_allowed_cidr` também não tem `default`. No GitHub Actions, os mesmos valores chegam ao `terraform plan` por GitHub Secrets (`TF_VAR_*`). Os valores ficam apenas no `terraform.tfvars` local, listado no `.gitignore`. O repositório versiona somente `terraform.tfvars.example` com valores de exemplo. No `docker-compose.yml`, todas as variáveis de credencial usam interpolação `${VAR}` — nenhuma senha em texto literal. No `user_data.sh`, a senha do admin do Moodle é gerada localmente na EC2 com `openssl rand` e nunca aparece no código.

**IAM sem criação de recursos:** o `LabInstanceProfile` é referenciado via data source. Nenhum `aws_iam_role`, `aws_iam_role_policy` nem `aws_iam_instance_profile` é declarado — o Lab bloquearia essas operações com `AccessDenied`.

**Criptografia em repouso:** o volume EBS da EC2 (`encrypted = true`) e o armazenamento do RDS (`storage_encrypted = true`) têm criptografia habilitada sem custo adicional.

---

## Escalabilidade

A arquitetura atual é dimensionada para o ambiente de desenvolvimento/avaliação do Learner Lab, com as seguintes limitações intencionais:

- **EC2 single-instance:** não há Auto Scaling Group nem Load Balancer. Para escalar horizontalmente em produção, seria necessário adicionar um `aws_lb` (ALB), um `aws_autoscaling_group` e mover o estado do Moodle para um EFS compartilhado.
- **RDS single-AZ:** `multi_az = false` reduz custo. Em produção, `multi_az = true` bastaria para habilitar failover automático sem mudanças no código da aplicação.
- **Sem cache:** não há ElastiCache. O Moodle suporta Redis como backend de sessão e cache de aplicação; adicionar um `aws_elasticache_cluster` e configurar `config.php` com as opções `$CFG->session_handler_class` seria o próximo passo em produção.
- **t3.micro com swap:** a t3.micro tem 1 GB de RAM, insuficiente para o Moodle em carga real. Mudar para `t3.small` (2 GB) ou `t3.medium` (4 GB) requer apenas alterar `ec2_instance_type` no `terraform.tfvars` — a variável já existe.
- **HTTP sem TLS:** ACM e CloudFront são bloqueados no Lab. Em produção fora do Lab, adicionar um ACM certificate + ALB com listener HTTPS e redirecionar a porta 80 para 443 resolveria o TLS sem mudar a EC2.

---

## Custo Estimado

Valores obtidos na **AWS Pricing Calculator** para **us-east-1**, instâncias On-Demand, uso contínuo de **730 h/mês** (dezembro de 2026).

| Serviço | Tipo / Configuração | Custo estimado (USD/mês) |
|---|---|---|
| EC2 | `t3.micro`, On-Demand, 730 h | ~$7,59 |
| RDS PostgreSQL | `db.t3.micro`, Single-AZ, 730 h | ~$13,14 |
| Armazenamento EBS (EC2) | 20 GB gp3 | ~$1,60 |
| Armazenamento RDS | 20 GB gp2 | ~$2,30 |
| **Total estimado** | | **~$24,63** |

> Estimativa gerada na AWS Pricing Calculator: <https://calculator.aws/#/estimate?id=5fefb8600e6444b89bca748ede3b683a1db28b6b>. Não inclui transferência de dados de saída (os primeiros 100 GB/mês são gratuitos), RDS Proxy nem Database Insights, que não são usados.

**Observação sobre o Learner Lab:** o Lab tem um orçamento total de créditos para todo o curso, e cada sessão dura ~4 horas. Os custos acima consomem esse orçamento enquanto os recursos estiverem provisionados. Destrua os recursos com `terraform destroy` ao final de cada sessão para evitar consumir o crédito desnecessariamente.
