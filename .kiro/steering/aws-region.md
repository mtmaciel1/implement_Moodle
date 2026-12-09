# Regra: Região AWS obrigatória (us-east-1)

Todo recurso AWS deste projeto deve ser criado na região **us-east-1 (N. Virginia)**, porque o ambiente é o **AWS Academy Learner Lab**, que opera exclusivamente nessa região.

Aplicações práticas:

- No Terraform, use `provider "aws"` com `region = var.aws_region` e `variable "aws_region" { default = "us-east-1" }` (já preenchido em `terraform/versions.tf`; não alterar a não ser que o professor indique).
- `aws_db_subnet_group` e as subnets privadas devem usar AZs de us-east-1 (`us-east-1a`, `us-east-1b`).
- O backend S3 (opcional, se usado) também fica em us-east-1.
- Nos workflows de CI, configure `AWS_REGION`/`AWS_DEFAULT_REGION = "us-east-1"`.
