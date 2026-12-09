# Regra: Segredos e variáveis sensíveis

**Nenhuma senha ou credencial em texto literal no código** (Terraform, YAML, shell, docs ou qualquer arquivo versionado).

Regras:

- No `docker-compose.yml`, variáveis de credencial (nome contendo PASSWORD, SECRET, KEY, TOKEN) devem usar interpolação `${VAR_NAME}` — nunca literal (validado por `tests/test_compose_no_hardcoded_creds.py`).
- No Terraform, variáveis sensíveis (`db_password`, `db_username`, `ec2_public_key`) são declaradas com `sensitive = true` e **sem `default`** — o valor vem do `terraform.tfvars` local (ignorado pelo Git).
- Versionar apenas `*.tfvars.example` e `.env.example`, com nomes de variáveis e `# TODO:`, sem valores reais.
- Nunca commite `.env`, `*.tfvars`, `*.pem`, `*.key`, `id_rsa`, `terraform.tfstate` (já cobertos pelo `.gitignore`; nunca usar `git add -f`).
- SG do RDS: porta 5432 apenas a partir do SG da EC2 (nunca `0.0.0.0/0`); RDS com `publicly_accessible = false`; `ssh_allowed_cidr` restrito ao próprio IP quando possível.
