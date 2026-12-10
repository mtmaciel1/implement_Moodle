# Módulo Compute — EC2 t3.micro (Amazon Linux 2023) na subnet pública,
# com Docker/Docker Compose v2 instalados via user_data.sh e Moodle apontado
# para o RDS (nunca para o postgres local do compose).
#
# TODO: considerar volume EBS dedicado (aws_ebs_volume) se o Moodle crescer.

# Instance profile pré-existente do Learn Lab — o Lab NÃO permite criar
# recursos IAM (ver regra iam-restrictions), então usamos data source.
data "aws_iam_instance_profile" "lab" {
  name = "LabInstanceProfile"
}

# AMI mais recente do Amazon Linux 2023 (x86_64), dono Amazon.
data "aws_ami" "al2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

locals {
  # db_endpoint vem no formato "host:porta" (output do módulo database).
  db_parts = split(":", var.db_endpoint)
  db_host  = local.db_parts[0]
  db_port  = length(local.db_parts) > 1 ? local.db_parts[1] : "5432"
}

resource "aws_instance" "moodle" {
  ami           = data.aws_ami.al2023.id
  instance_type = var.ec2_instance_type

  subnet_id              = var.public_subnet_id
  vpc_security_group_ids = [var.app_security_group_id]
  key_name               = var.key_name

  # Perfil pré-existente do Learn Lab (criar IAM causa AccessDenied no Lab).
  iam_instance_profile = data.aws_iam_instance_profile.lab.name

  user_data = templatefile("${path.module}/user_data.sh", {
    repo_url    = var.repo_url
    repo_branch = var.repo_branch
    db_host     = local.db_host
    db_port     = local.db_port
    db_name     = var.db_name
    db_username = var.db_username
    db_password = var.db_password
  })

  # Reexecuta o provisionamento quando o script muda.
  user_data_replace_on_change = true

  root_block_device {
    volume_size = 20
    volume_type = "gp3"
    encrypted   = true
  }

  tags = {
    Name        = "${var.project_name}-ec2"
    Environment = var.environment
    ManagedBy   = "terraform"
  }
}
