# Requirements Document

## Introduction

Este documento especifica os requisitos do módulo Terraform `terraform/modules/networking`, responsável pela camada de rede da implantação do Moodle no AWS Academy Learner Lab. O módulo provisiona a VPC, 2 subnets públicas e 2 subnets privadas em duas zonas de disponibilidade, Internet Gateway, tabelas de rotas e os security groups `sg-app` e `sg-db`. Os outputs do módulo (`vpc_id`, `public_subnet_ids`, `private_subnet_ids`, `app_security_group_id`, `db_security_group_id`) serão consumidos pelos módulos `compute` (EC2) e `database` (RDS) em fases posteriores.

O módulo deve respeitar as restrições do Learner Lab: região `us-east-1`, sem recursos IAM, sem Route 53, ACM ou CloudFront, e sem credenciais em texto literal.

## Glossary

- **Módulo Networking**: O módulo Terraform localizado em `terraform/modules/networking`, composto pelos arquivos `main.tf`, `variables.tf` e `outputs.tf`.
- **VPC**: Virtual Private Cloud da AWS com bloco CIDR `10.0.0.0/16`.
- **Subnet pública**: Subnet associada a uma route table com rota `0.0.0.0/0` apontando para o Internet Gateway, com IP público na inicialização.
- **Subnet privada**: Subnet sem rota para a internet, usada pelo RDS.
- **AZ**: Availability Zone (`us-east-1a` ou `us-east-1b`).
- **IGW**: Internet Gateway anexado à VPC.
- **sg-app**: Security Group da aplicação (EC2), com ingresso nas portas 80 e 22.
- **sg-db**: Security Group do banco (RDS), com ingresso na porta 5432 apenas a partir de `sg-app`.
- **Learner Lab**: Ambiente AWS Academy com papel `LabRole` e permissões restritas.
- **`ssh_allowed_cidr`**: Variável do módulo contendo o bloco CIDR autorizado para acesso SSH (IP do operador, nunca `0.0.0.0/0` genérico em produção).
- **Comentário `# TODO:`**: Marcador obrigatório em todo arquivo `.tf` criado dentro de `terraform/` (exceto `terraform/versions.tf`), exigido por `tests/test_todo_comments.py`.

## Requirements

### Requisito 1: Estrutura de arquivos do módulo

**User Story:** Como engenheiro de infraestrutura, eu quero que o módulo Networking contenha os arquivos obrigatórios, para que ele seja validável pela suíte de testes estruturais e consumível pelos módulos compute e database.

#### Critérios de Aceitação

1. THE Módulo Networking SHALL conter os arquivos `main.tf`, `variables.tf` e `outputs.tf` no diretório `terraform/modules/networking`, todos com conteúdo não vazio.
2. THE Módulo Networking SHALL declarar todos os recursos de rede exclusivamente em `main.tf`, compreendendo: VPC, 2 subnets públicas, 2 subnets privadas, internet gateway, route tables e associações; as entradas em `variables.tf` e as saídas em `outputs.tf`.
3. IF qualquer recurso de rede for declarado fora de `main.tf`, THEN THE suíte de testes estruturais SHALL falhar, indicando o arquivo incorreto.
4. Todo arquivo `.tf` criado em `terraform/modules/networking` SHALL conter ao menos um comentário `# TODO:` com texto descritivo após os dois-pontos (ao menos 1 caractere não-espaço), descrevendo o que deve ser configurado ou preenchido.
5. WHEN o teste `pytest tests/test_terraform_module_structure.py -v` é executado, THEN THE suíte SHALL validar a presença de `main.tf`, `variables.tf` e `outputs.tf` no módulo e encerrar com código de saída 0.
6. WHEN o teste `pytest tests/test_todo_comments.py -v` é executado, THEN THE suíte SHALL confirmar que cada arquivo `.tf` do módulo contém ao menos um comentário `# TODO:` e encerrar com código de saída 0.

### Requisito 2: VPC e subnets

**User Story:** Como engenheiro de infraestrutura, eu quero uma VPC com subnets públicas e privadas distribuídas em duas AZs, para que a EC2 fique acessível pela internet e o RDS fique isolado em rede privada.

#### Critérios de Aceitação

1. THE Módulo Networking SHALL criar uma `aws_vpc` com bloco CIDR `10.0.0.0/16`, `enable_dns_hostnames = true` e `enable_dns_support = true`.
2. THE Módulo Networking SHALL criar exatamente duas subnets públicas, com blocos CIDR `10.0.1.0/24` em `us-east-1a` e `10.0.2.0/24` em `us-east-1b`, ambas com `map_public_ip_on_launch = true`, e cada uma com tag de nome que a identifique como pública.
3. THE Módulo Networking SHALL criar exatamente duas subnets privadas, com blocos CIDR `10.0.11.0/24` em `us-east-1a` e `10.0.12.0/24` em `us-east-1b`, ambas com `map_public_ip_on_launch = false`, e cada uma com tag de nome que a identifique como privada.
4. THE Módulo Networking SHALL parametrizar a região e as AZs de forma que todos os recursos sejam criados em `us-east-1` (variável `aws_region` com default `us-east-1`), sem duplicar a configuração do provider já existente em `terraform/versions.tf`.
5. WHEN as subnets são criadas, THEN THE Módulo Networking SHALL garantir que as duas subnets privadas estejam em AZs distintas (`us-east-1a` e `us-east-1b`), atendendo ao requisito de duas AZs distintas do `aws_db_subnet_group` do RDS.
6. WHEN o `terraform plan` é executado na pasta `terraform/`, THEN THE Módulo Networking SHALL produzir um plano sem erros contendo exatamente 1 VPC, 2 subnets públicas, 2 subnets privadas e 1 internet gateway.

### Requisito 3: Internet Gateway e tabelas de rotas

**User Story:** Como engenheiro de infraestrutura, eu quero roteamento de saída apenas pelas subnets públicas, para que a aplicação seja acessível via HTTP sem expor o banco à internet.

#### Critérios de Aceitação

1. THE Módulo Networking SHALL criar exatamente um `aws_internet_gateway` cujo `vpc_id` é o ID da VPC criada por este módulo.
2. THE Módulo Networking SHALL criar exatamente uma route table pública contendo exatamente uma rota com destino `0.0.0.0/0` e alvo o ID do `aws_internet_gateway`, e SHALL associar essa route table às duas subnets públicas, produzindo exatamente 2 associações (uma por subnet pública, em `us-east-1a` e `us-east-1b`).
3. THE Módulo Networking SHALL criar exatamente uma route table privada com exatamente 2 associações (uma por subnet privada, em `us-east-1a` e `us-east-1b`), e essa route table SHALL conter zero rotas com destino `0.0.0.0/0` ou `::/0` e zero rotas cujo alvo seja um internet gateway.
4. WHEN o `terraform plan` é executado com este módulo, THEN THE Módulo Networking SHALL planejar exatamente uma rota `0.0.0.0/0` com alvo o internet gateway, presente somente na route table pública, e zero rotas `0.0.0.0/0` ou `::/0` nas route tables privadas.
5. IF a criação do `aws_internet_gateway` falhar, THEN THE `terraform apply` SHALL falhar sem criar associações de route table em subnets públicas, preservando o estado existente.

### Requisito 4: Security Group da aplicação (sg-app)

**User Story:** Como engenheiro de segurança, eu quero restringir o acesso à EC2 às portas 80 e 22, para que a superfície de ataque seja mínima no ambiente do Learner Lab.

#### Critérios de Aceitação

1. THE Módulo Networking SHALL criar o security group `sg-app` com exatamente 2 regras de ingresso IPv4: a regra 1 permitindo TCP na porta 80 a partir de `0.0.0.0/0`, e a regra 2 permitindo TCP na porta 22 a partir de `var.ssh_allowed_cidr`.
2. WHEN o valor de `var.ssh_allowed_cidr` for fornecido em formato inválido de CIDR IPv4, THEN THE Módulo Networking SHALL rejeitar a execução com erro de validação de variável antes da fase de apply, sem criar nenhum recurso.
3. THE Módulo Networking SHALL criar exatamente 1 regra de egress IPv4 em `sg-app`, permitindo todos os protocolos e todas as portas com destino `0.0.0.0/0`.
4. IF `var.ssh_allowed_cidr` for definido como `0.0.0.0/0`, THEN THE Módulo Networking SHALL rejeitar o valor com erro de validação de variável (bloco `validation` em `variables.tf`) antes da fase de plan, sem criar nenhum recurso, exigindo um CIDR restrito ao IP do operador, pois o SSH deve ficar restrito ao IP do operador.
5. WHEN o apply do security group `sg-app` for concluído, THEN THE Módulo Networking SHALL garantir que conexões de entrada via portas diferentes de 80 e 22, ou a partir de origens não autorizadas pela regra da porta 22, sejam rejeitadas, sem que regras de ingresso adicionais existam no security group.

### Requisito 5: Security Group do banco (sg-db)

**User Story:** Como engenheiro de segurança, eu quero que o PostgreSQL seja acessível apenas pela instância da aplicação, para que o RDS nunca fique exposto à internet.

#### Critérios de Aceitação

1. WHEN o Módulo Networking cria o security group `sg-db`, THE Módulo Networking SHALL conter exatamente 1 regra de ingresso, TCP na porta 5432, cuja origem é o ID do `sg-app` informado por referência de security group, sem nenhuma origem em notação CIDR.
2. THE Módulo Networking SHALL garantir que nenhuma regra de ingresso de `sg-db`, em qualquer porta, use a origem `0.0.0.0/0` nem qualquer CIDR que represente acesso público.
3. IF o plano Terraform do Módulo Networking for gerado, THEN THE Módulo Networking SHALL produzir o valor do output do ID de `sg-db`, de forma que os módulos consumidores possam referenciá-lo ao provisionar o RDS.
4. WHEN um módulo consumidor usa o output do ID de `sg-db` para o RDS, THE Módulo Networking SHALL permitir que o RDS resultante seja provisionado com `publicly_accessible = false` e com a porta de escuta 5432.
5. IF uma regra de ingresso com origem diferente do `sg-app` for adicionada a `sg-db`, THEN THE Módulo Networking SHALL rejeitá-la de forma que o plano resultante mantenha apenas a regra de ingresso TCP 5432 com origem `sg-app`.

### Requisito 6: Outputs do módulo

**User Story:** Como consumidor do módulo (módulos compute e database), eu quero receber os identificadores dos recursos de rede, para que a EC2 e o RDS possam ser provisionados nas subnets e grupos corretos.

#### Critérios de Aceitação

1. THE Módulo Networking SHALL exportar o output `vpc_id` com o ID da VPC criada, no formato de ID de VPC da AWS (começando com "vpc-"), não vazio após a aplicação bem-sucedida do módulo.
2. THE Módulo Networking SHALL exportar o output `public_subnet_ids` como lista contendo exatamente 2 elementos, cada um com o ID de uma subnet pública criada (formato começando com "subnet-"), sem valores nulos ou vazios, após a aplicação bem-sucedida do módulo.
3. THE Módulo Networking SHALL exportar o output `private_subnet_ids` como lista contendo exatamente 2 elementos, cada um com o ID de uma subnet privada criada (formato começando com "subnet-"), sem valores nulos ou vazios, após a aplicação bem-sucedida do módulo.
4. THE Módulo Networking SHALL exportar os outputs `app_security_group_id` e `db_security_group_id`, cada um com o ID (formato começando com "sg-") de um security group criado pelo módulo, não vazios após a aplicação bem-sucedida.
5. IF qualquer output listado nos critérios 1 a 4 estiver ausente, vazio, nulo ou com formato inválido após a aplicação bem-sucedida do módulo, THEN o plano de Terraform SHALL falhar na validação dos módulos consumidores, indicando erro no output correspondente.
6. WHEN o módulo compute referencia `public_subnet_ids` e o módulo database referencia `private_subnet_ids` e `db_security_group_id`, THEN THE Módulo Networking SHALL fornecer valores idênticos aos IDs reais dos recursos criados na VPC, de modo que a EC2 seja alocada em uma subnet contida em `public_subnet_ids` e o RDS em subnets contidas em `private_subnet_ids`.

### Requisito 7: Conformidade com restrições do Learner Lab

**User Story:** Como participante do desafio no AWS Academy Learner Lab, eu quero que o módulo respeite as permissões do `LabRole`, para que o `terraform apply` conclua sem erros de `AccessDenied`.

#### Critérios de Aceitação

1. THE Módulo Networking SHALL conter apenas blocos `resource` cujos tipos estejam restritos a `aws_vpc`, `aws_subnet`, `aws_internet_gateway`, `aws_route_table`, `aws_route_table_association`, `aws_security_group` e `aws_security_group_rule` (ou `aws_vpc_security_group_ingress_rule`/`aws_vpc_security_group_egress_rule` equivalentes do provider AWS versão ~> 5.0), sendo que a presença de qualquer `resource` com tipo fora dessa lista constitui falha.
2. THE Módulo Networking SHALL estar livre de blocos `resource` cujo tipo comece com `aws_iam_`, incluindo `aws_iam_role`, `aws_iam_user`, `aws_iam_instance_profile` e derivados; o instance profile `LabInstanceProfile`, quando necessário, SHALL ser referenciado exclusivamente via `data "aws_iam_instance_profile"` no módulo Compute.
3. THE Módulo Networking SHALL estar livre de blocos `resource` cujo tipo comece com `aws_route53_`, `aws_acm_` ou `aws_cloudfront_`; a verificação SHALL cobrir 100% dos arquivos `.tf` do módulo.
4. THE Módulo Networking SHALL estar livre de valores literais de segredo (senha, token, chave privada) em qualquer arquivo `.tf`.
5. THE Módulo Networking SHALL declarar as regras de ingresso e saída do `aws_security_group` por meio de `aws_security_group_rule` (ou `aws_vpc_security_group_ingress_rule`/`egress_rule`), de modo que nenhuma regra em linha (blocos `ingress`/`egress` dentro do `aws_security_group`) exista.
6. WHEN `terraform validate` é executado no diretório `terraform/`, THEN THE configuração SHALL concluir com código de saída 0, sem erros de sintaxe, sem variáveis obrigatórias sem valor e sem referências não resolvidas a recursos ou data sources.

### Requisito 8: Variáveis do módulo

**User Story:** Como consumidor do módulo raiz, eu quero variáveis bem documentadas com defaults seguros, para que o módulo seja reutilizável e auditável.

#### Critérios de Aceitação

1. THE Módulo Networking SHALL declarar as variáveis `project_name`, `vpc_cidr`, `public_subnet_cidrs`, `private_subnet_cidrs`, `azs` e `ssh_allowed_cidr` em `variables.tf`, cada uma com bloco `description` não vazio de no mínimo 20 caracteres explicando finalidade e formato esperado da variável.
2. THE Módulo Networking SHALL definir `vpc_cidr` com default `10.0.0.0/16` e type string, `public_subnet_cidrs` com default `["10.0.1.0/24", "10.0.2.0/24"]` e type lista de strings, `private_subnet_cidrs` com default `["10.0.11.0/24", "10.0.12.0/24"]` e type lista de strings, e `azs` com default `["us-east-1a", "us-east-1b"]` e type lista de strings, sem bloco `default` para `ssh_allowed_cidr`.
3. THE Módulo Networking SHALL tratar `ssh_allowed_cidr` como variável obrigatória (sem `default`, sem `sensitive`), cujo valor informado pelo operador deve ser um CIDR IPv4 válido e, preferencialmente, um prefixo `/32` correspondente exclusivamente ao IP público do operador.
4. WHEN `terraform plan` é executado no módulo raiz sem que `ssh_allowed_cidr` receba valor (via `terraform.tfvars`, variável de ambiente `TF_VAR_ssh_allowed_cidr` ou flag `-var`), THEN THE Terraform SHALL interromper a execução antes de calcular o plano e solicitar o valor como entrada obrigatória.
5. IF o operador fornece `ssh_allowed_cidr` com valor `0.0.0.0/0`, THEN THE Terraform SHALL rejeitar o valor com erro de validação antes do cálculo do plano (conforme Requisito 4, critério 4), sem criar nenhum recurso, exigindo um CIDR restrito ao IP do operador (preferencialmente /32).
6. IF a quantidade de elementos de `public_subnet_cidrs` ou `private_subnet_cidrs` difere da quantidade de elementos de `azs`, THEN THE Terraform SHALL falhar na validação com erro indicando incompatibilidade entre número de subnets e número de AZs, antes da criação de qualquer recurso.





