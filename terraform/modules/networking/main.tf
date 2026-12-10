# Módulo Networking — recursos de rede (VPC, subnets, IGW, rotas, SGs)
#
# TODO: revisar CIDRs das subnets e AZs conforme o endereçamento final do Lab
# antes do primeiro apply (defaults: 10.0.1.0/24, 10.0.2.0/24 públicas;
# 10.0.11.0/24, 10.0.12.0/24 privadas em us-east-1a/us-east-1b).

locals {
  tags = {
    Project     = var.project_name
    ManagedBy   = "terraform"
    Environment = "lab"
  }
}

# ---------------------------------------------------------------------------
# VPC e subnets
# ---------------------------------------------------------------------------

resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = merge(local.tags, {
    Name = "${var.project_name}-vpc"
  })
}

resource "aws_subnet" "public" {
  for_each                = zipmap(var.azs, var.public_subnet_cidrs)
  vpc_id                  = aws_vpc.main.id
  cidr_block              = each.value
  availability_zone       = each.key
  map_public_ip_on_launch = true

  tags = merge(local.tags, {
    Name = "${var.project_name}-public-${each.key}"
  })
}

resource "aws_subnet" "private" {
  for_each                = zipmap(var.azs, var.private_subnet_cidrs)
  vpc_id                  = aws_vpc.main.id
  cidr_block              = each.value
  availability_zone       = each.key
  map_public_ip_on_launch = false

  tags = merge(local.tags, {
    Name = "${var.project_name}-private-${each.key}"
  })
}

# ---------------------------------------------------------------------------
# Internet Gateway e tabelas de rotas
# ---------------------------------------------------------------------------

resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = merge(local.tags, {
    Name = "${var.project_name}-igw"
  })
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  tags = merge(local.tags, {
    Name = "${var.project_name}-public-rt"
  })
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

# Route table privada: SEM nenhuma rota para a internet (nenhum bloco route,
# nenhum aws_route). O RDS fica isolado em rede privada.
resource "aws_route_table" "private" {
  vpc_id = aws_vpc.main.id

  tags = merge(local.tags, {
    Name = "${var.project_name}-private-rt"
  })
}

resource "aws_route_table_association" "private" {
  for_each       = aws_subnet.private
  subnet_id      = each.value.id
  route_table_id = aws_route_table.private.id
}

# ---------------------------------------------------------------------------
# Consistência AZ/CIDR (validação antes de criar qualquer recurso)
# ---------------------------------------------------------------------------

# TODO: validar a mensagem do precondition abaixo quando variar o número de
# AZs no Lab (atualmente 2 AZs: us-east-1a e us-east-1b).
resource "terraform_data" "subnet_az_consistency" {
  input = {
    azs     = var.azs
    public  = var.public_subnet_cidrs
    private = var.private_subnet_cidrs
  }

  lifecycle {
    precondition {
      condition     = length(var.public_subnet_cidrs) == length(var.azs)
      error_message = "Incompatibilidade: a quantidade de blocos CIDR em public_subnet_cidrs (${length(var.public_subnet_cidrs)}) difere da quantidade de AZs (${length(var.azs)}). Ajuste as listas para ter o mesmo número de elementos."
    }

    precondition {
      condition     = length(var.private_subnet_cidrs) == length(var.azs)
      error_message = "Incompatibilidade: a quantidade de blocos CIDR em private_subnet_cidrs (${length(var.private_subnet_cidrs)}) difere da quantidade de AZs (${length(var.azs)}). Ajuste as listas para ter o mesmo número de elementos."
    }
  }
}

# ---------------------------------------------------------------------------
# Security Group da aplicação (sg-app) — regras standalone, nunca inline
# ---------------------------------------------------------------------------

resource "aws_security_group" "app" {
  name        = "${var.project_name}-sg-app"
  description = "Acesso HTTP (80) e SSH (22) para a EC2 Moodle"
  vpc_id      = aws_vpc.main.id

  tags = merge(local.tags, {
    Name = "${var.project_name}-sg-app"
  })
}

resource "aws_vpc_security_group_ingress_rule" "app_http" {
  security_group_id = aws_security_group.app.id
  description       = "HTTP de qualquer origem (aplicação pública)"
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 80
  to_port           = 80
  ip_protocol       = "tcp"
}

resource "aws_vpc_security_group_ingress_rule" "app_ssh" {
  security_group_id = aws_security_group.app.id
  description       = "SSH restrito ao CIDR do operador"
  cidr_ipv4         = var.ssh_allowed_cidr
  from_port         = 22
  to_port           = 22
  ip_protocol       = "tcp"
}

resource "aws_vpc_security_group_egress_rule" "app_all" {
  security_group_id = aws_security_group.app.id
  description       = "Egress IPv4 total (todos protocolos e portas)"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}

# ---------------------------------------------------------------------------
# Security Group do banco (sg-db) — PostgreSQL apenas a partir do sg-app,
# por referência de security group (nunca CIDR)
# ---------------------------------------------------------------------------

resource "aws_security_group" "db" {
  name        = "${var.project_name}-sg-db"
  description = "PostgreSQL (5432) apenas a partir do sg-app da EC2"
  vpc_id      = aws_vpc.main.id

  tags = merge(local.tags, {
    Name = "${var.project_name}-sg-db"
  })
}

resource "aws_vpc_security_group_ingress_rule" "db_postgres" {
  security_group_id            = aws_security_group.db.id
  description                  = "PostgreSQL apenas da EC2 (sg-app), via referência de SG"
  referenced_security_group_id = aws_security_group.app.id
  from_port                    = 5432
  to_port                      = 5432
  ip_protocol                  = "tcp"
}
