#!/bin/bash
# Módulo Compute — user_data (cloud-init) da EC2 Moodle, Amazon Linux 2023.
# Este arquivo é um template do Terraform: as sequências $${...} são
# interpoladas por templatefile(); um literal '$' do bash precisa ser
# escrito como '$$' (ex.: $${VAR}).
#
# TODO: usar uma tag de release em repo_branch para builds reproduzíveis.

set -euxo pipefail

# ---------------------------------------------------------------------------
# 1. Docker Engine + Docker Compose v2 (plugin) + git
# ---------------------------------------------------------------------------
# O AL2023 NAO tem o pacote docker-compose-plugin nos repositorios: o Compose v2
# e o buildx (exigido pelo "compose build") sao instalados como plugins do CLI.
dnf install -y docker git
systemctl enable --now docker

PLUGINS=/usr/local/lib/docker/cli-plugins
mkdir -p "$PLUGINS"
curl -fsSL https://github.com/docker/compose/releases/download/v2.29.7/docker-compose-linux-x86_64 \
  -o "$PLUGINS/docker-compose"
curl -fsSL https://github.com/docker/buildx/releases/download/v0.17.1/buildx-v0.17.1.linux-amd64 \
  -o "$PLUGINS/docker-buildx"
chmod +x "$PLUGINS/docker-compose" "$PLUGINS/docker-buildx"
docker compose version

# ---------------------------------------------------------------------------
# 2. Swap de 2 GB — a t3.micro tem só 1 GB de RAM e o Moodle precisa de folga
# TODO: remover o swap se a instância for upgradeada para mais memória.
# ---------------------------------------------------------------------------
if [ ! -f /swapfile ]; then
  fallocate -l 2G /swapfile
  chmod 600 /swapfile
  mkswap /swapfile
  swapon /swapfile
  echo '/swapfile none swap sw 0 0' >> /etc/fstab
  # Reduz a tendência de usar swap, mantendo o kernel mais responsivo.
  sysctl -w vm.swappiness=10
  echo 'vm.swappiness=10' >> /etc/sysctl.conf
fi

# ---------------------------------------------------------------------------
# 3. Clona o repositório do GitHub
# ---------------------------------------------------------------------------
rm -rf /opt/moodle
git clone --depth 1 --branch ${repo_branch} ${repo_url} /opt/moodle

# ---------------------------------------------------------------------------
# 4. docker/.env apontando o Moodle para o RDS (não para o postgres local).
#    O compose interpola $${VAR} a partir deste arquivo no momento do up.
# ---------------------------------------------------------------------------
cat > /opt/moodle/docker/.env <<'ENVEOF'
# TODO: trocar a senha inicial do admin do Moodle no primeiro acesso.
POSTGRES_DB=${db_name}
POSTGRES_USER=${db_username}
POSTGRES_PASSWORD=${db_password}
MOODLE_DATABASE_HOST=${db_host}
MOODLE_DATABASE_PORT_NUMBER=${db_port}
MOODLE_DATABASE_NAME=${db_name}
MOODLE_DATABASE_USER=${db_username}
MOODLE_DATABASE_PASSWORD=${db_password}
MOODLE_USERNAME=admin
MOODLE_SITE_NAME=Moodle Challenge
ENVEOF
# Senha do admin gerada na propria EC2: nenhuma senha fica escrita no repositorio.
# (A imagem usa o instalador web do Moodle; esta variavel so evita aviso do compose.)
echo "MOODLE_PASSWORD=$(openssl rand -hex 12)" >> /opt/moodle/docker/.env
chmod 600 /opt/moodle/docker/.env

# ---------------------------------------------------------------------------
# 5. Override do compose para a AWS: porta 80 no host (o sg-app só libera a
#    80) e sem dependência do postgres local (o banco é o RDS).
# ---------------------------------------------------------------------------
cat > /opt/moodle/docker/aws-override.yml <<'YMLEOF'
# Override do compose para execução na EC2 (AWS): o banco é o RDS.
# TODO: adicionar opções extras (ex.: limites de memória) aqui se necessário.
services:
  moodle:
    ports:
      - "80:80"
YMLEOF

# ---------------------------------------------------------------------------
# 6. Aguarda o RDS aceitar conexões na 5432 (a instância pode ainda estar
#    terminando o provisionamento quando a EC2 sobe).
# ---------------------------------------------------------------------------
for i in $(seq 1 60); do
  if timeout 3 bash -c "</dev/tcp/${db_host}/${db_port}" 2>/dev/null; then
    echo "RDS disponível"
    break
  fi
  echo "Aguardando RDS em ${db_host}:${db_port} (tentativa $i/60)"
  sleep 10
done

# ---------------------------------------------------------------------------
# 7. Sobe apenas o serviço moodle (--no-deps pula o postgres local), na porta 80.
# ---------------------------------------------------------------------------
cd /opt/moodle/docker
docker compose -f docker-compose.yml -f aws-override.yml up -d --build --no-deps moodle
