# Regra: Tipos de instância e AMI

Tipos de recurso fixos para este projeto (compatíveis com o orçamento do AWS Learn Lab):

- **EC2**: `t3.micro` com AMI **Amazon Linux 2023** (via data source `aws_ami`). Instância na subnet pública, com Docker instalado via `user_data.sh`.
- **RDS**: `aws_db_instance` **PostgreSQL 15**, classe `db.t3.micro`, 20 GB, `publicly_accessible = false`, em `aws_db_subnet_group` cobrindo 2 AZs privadas distintas (`us-east-1a` e `us-east-1b`).

Observação: os documentos de referência do template citam `t3.medium` para a EC2; usar `t3.micro` como tipo padrão, parametrizado por variável (ex.: `ec2_instance_type`) quando flexibilidade for necessária.
