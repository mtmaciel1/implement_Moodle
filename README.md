# Moodle Docker AWS Challenge

Implantação do **Moodle 4.1** em dois ambientes: local com Docker Compose e na AWS com Terraform. Localmente, o Moodle e o PostgreSQL 15 sobem como contêineres. Na AWS, a infraestrutura é provisionada na região `us-east-1` usando três módulos Terraform (`networking`, `database`, `compute`), com a aplicação rodando em uma EC2 t3.micro via Docker e o banco em um RDS PostgreSQL gerenciado.

→ **[Design de Arquitetura](docs/architecture-design.md)**

---

## Pré-requisitos

| Ferramenta | Versão mínima |
|---|---|
| Docker Engine (com Compose v2) | 24.x |
| Terraform | 1.4+ |
| AWS CLI | 2.x |
| Python | 3.8+ (para os testes) |

---

## Rodando local

```bash
cd docker
cp .env.example .env
# Edite .env e preencha as senhas (POSTGRES_PASSWORD, MOODLE_PASSWORD etc.)
docker compose up -d
```

Acesse `http://localhost:8080`. Para acompanhar os logs: `docker compose logs -f moodle`. Para parar: `docker compose down`.

---

## Subindo na AWS

> As credenciais do Learner Lab expiram em ~4 horas. Copie os valores de **AWS Details** no portal AWS Academy antes de cada sessão.

```bash
# 1. Ligue o Learner Lab e configure as credenciais temporárias
# Cole o bloco de AWS Details em ~/.aws/credentials (inclui o aws_session_token)
aws sts get-caller-identity  # confere se as credenciais estão ativas

# 2. Preencha as variáveis sensíveis
cd terraform
cp terraform.tfvars.example terraform.tfvars
# Edite terraform.tfvars: db_username, db_password, ssh_allowed_cidr (<seu-ip>/32)

# 3. Inicializa, planeja e aplica
terraform init
terraform plan
terraform apply

# 4. O output ec2_public_dns é o endereço do Moodle (porta 80)

# 5. Ao terminar a sessão, destrua tudo para não consumir crédito
terraform destroy
```

**Restrições do Learner Lab:** IAM (roles, policies), Route 53, ACM e CloudFront são bloqueados. O acesso ao Moodle é feito pelo DNS público automático da EC2 via HTTP.

---

## Módulos Terraform

| Módulo | O que provisiona |
|---|---|
| `networking` | VPC `10.0.0.0/16`, 2 subnets públicas e 2 privadas em `us-east-1a`/`us-east-1b`, Internet Gateway, route tables e os dois Security Groups (sg-app: portas 80 e 22; sg-db: porta 5432 apenas a partir do sg-app) |
| `database` | RDS PostgreSQL 15, classe `db.t3.micro`, 20 GB gp2, em subnet group privado, `publicly_accessible = false` |
| `compute` | EC2 `t3.micro` com Amazon Linux 2023, Docker + Compose v2 instalados via `user_data.sh`, `LabInstanceProfile` referenciado via data source (criação de IAM é bloqueada no Lab) |

---

## GitHub Actions

| Workflow | Gatilho | O que faz |
|---|---|---|
| `docker-lint.yml` | push / PR que altere `docker/**` | Roda `hadolint` no `docker/Dockerfile` e valida o `docker-compose.yml` |
| `terraform-validate.yml` | push / PR em `main` (path `terraform/**`) | Roda `terraform fmt -check` e `terraform validate` |
| `terraform-plan.yml` | PR em `main` (path `terraform/**`) + `workflow_dispatch` | Configura credenciais AWS, roda `terraform init`, `validate` e `plan -no-color`, e posta o resultado como comentário no PR |
| `health-check.yml` | `workflow_dispatch` | Roda `scripts/health-check.sh` contra a URL informada |

### Secrets necessários para o `terraform-plan`

Cadastre em **Settings → Secrets and variables → Actions**:

| Secret | Valor |
|---|---|
| `AWS_ACCESS_KEY_ID` | Access Key ID do Learner Lab (AWS Details) |
| `AWS_SECRET_ACCESS_KEY` | Secret Access Key do Learner Lab |
| `AWS_SESSION_TOKEN` | Session Token do Learner Lab (obrigatório — credenciais temporárias STS) |
| `DB_USERNAME` | Usuário master do RDS |
| `DB_PASSWORD` | Senha master do RDS |
| `SSH_ALLOWED_CIDR` | CIDR do seu IP para SSH (ex.: `203.0.113.10/32`) |

---

## Uso do Kiro

O desenvolvimento usou três recursos do Kiro:

- **Spec** no módulo `networking` — o spec em `.kiro/specs/networking-module` (requirements, design e tasks) guiou a criação da VPC, subnets, IGW, route tables e Security Groups.
- **Bug Fix** — os workflows `docker-lint.yml` e `terraform-validate.yml` foram corrigidos no modo Bug Fix: o hadolint falhava no Dockerfile (DL3008, DL3059 e SC2336), corrigido com a união de `RUN` consecutivos, `cp -a` e um `hadolint ignore=DL3008`; o `terraform-validate` não criava o job porque `hashFiles()` não está disponível em `if:` de nível de job no GitHub Actions.
- **Steering** — arquivos em `.kiro/steering/` definiram regras de região AWS (`us-east-1`), serviços bloqueados (Route 53, ACM, CloudFront, IAM), tipos de instância, estilo de commit e tratamento de segredos, aplicados automaticamente em todas as edições.

---

## Evidências

### Moodle rodando local

![Moodle local — dashboard](docs/img/01-moodle-local-dashboard.png)

### docker compose ps

![docker compose ps](docs/img/02-docker-compose-ps.png)

### Kiro Spec — Requirements

![Kiro Spec requirements](docs/img/03-kiro-spec-requirements.png)

### Kiro Spec — Design

![Kiro Spec design](docs/img/04-kiro-spec-design.png)

### Kiro Spec — Tasks

![Kiro Spec tasks](docs/img/05-kiro-spec-tasks.png)

### Tasks do módulo networking concluídas

![Networking tasks concluídas](docs/img/06-kiro-networking-tasks-concluidas.png)

### Módulo database gerado pelo Kiro

![Database module](docs/img/07-kiro-database-module.png)

### Bug Fix nos workflows

![Bug fix workflows](docs/img/08-kiro-workflow-bugfix.png)

### Testes (pytest -v)

![pytest -v](docs/img/09-pytest-verbose.png)

### terraform fmt e validate

![terraform fmt e validate](docs/img/11-terraform-validate.png)

### GitHub Actions — terraform plan comentado no PR

![Terraform plan no PR](docs/img/10-github-actions-plan-pr.png)

---

## Testes

```bash
pip install pytest hypothesis pyyaml
pytest tests/ -v
```

Os testes verificam estrutura do repositório e configuração (extensões PHP no Dockerfile, ausência de credenciais literais no Compose, padrões do `.gitignore`, módulos Terraform, comentários `# TODO:` nos arquivos de configuração e seções da documentação) sem precisar de infraestrutura AWS.
