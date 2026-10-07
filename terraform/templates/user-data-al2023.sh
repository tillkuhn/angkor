#!/usr/bin/env bash
# User data for Amazon Linux 2023 (successor of templates/user-data.sh for Amazon Linux 2)
#
# ATTENTION!!! Changing user-data will trigger destruction
# and subsequent recreation of the underlying EC2 Instance
#
# TIP: To view the user-data on a running instance, simply type:
# cat /var/lib/cloud/instance/user-data.txt
# Cloud init output can be found in /var/log/cloud-init-output.log
#
# check if not running as root, resp. via cloud init ...
if [ "$EUID" -ne 0 ]; then
  echo "[FATAL] Detected UID $UID, please run with sudo"
  exit
fi

## rule of thumb for < 2GB memory: Take memory * 2
# shellcheck disable=SC2034
SWAP_SIZE_MB=$(grep MemTotal /proc/meminfo | awk '$1 == "MemTotal:" {printf "%.0f", $2 / 512 }')
if [ ! -f /mnt/swapfile ]; then
  echo "[INFO] Enabling Swap Support with $${SWAP_SIZE_MB}MB"
  # we need to use $$ notation, or terraform will consider it a template variable
  # shellcheck disable=SC1083
  dd if=/dev/zero of=/mnt/swapfile bs=1M count=$${SWAP_SIZE_MB}
  chown root:root /mnt/swapfile
  chmod 600 /mnt/swapfile
  mkswap /mnt/swapfile
  swapon /mnt/swapfile ## to disable, run swapoff -a
  swapon -a
else
  echo "[DEBUG] Swap already enabled with $${SWAP_SIZE_MB}MB"
fi
if ! grep -E "^/mnt/swapfile" /etc/fstab >/dev/null; then
  echo "[INFO] creating fstab entry for swap"
  echo "/mnt/swapfile swap swap defaults 0 0" >>/etc/fstab
fi

# AL2023 uses dnf, there's no amazon-linux-extras and no EPEL support anymore
echo "[INFO] Updating dnf packages"
dnf -y -q upgrade --refresh

# AL2023 ships python3.9 as system python with OpenSSL 3, so the python3.8 symlink + urllib3<2 hacks are obsolete
echo "[INFO] Installing python3 with pip and developer packages"
dnf install -y -q python3 python3-pip python3-devel libffi-devel openssl-devel make gcc
python3 --version
# --root-user-action=ignore fails on older versions of pip (AL2023 ships 21.x), so we need to upgrade first w/o this option
echo "[INFO] Installing / upgrading pip"
python3 -m pip install -q --upgrade pip
python3 -m pip --version

echo "[INFO] Installing additional common python packages with pip3"
python3 -m pip install -q --disable-pip-version-check --root-user-action=ignore flask boto3 pynacl

# cronie is NOT installed by default on AL2023, but appctl.sh init-cron relies on /etc/cron.daily
echo "[INFO] Installing and enabling cronie for /etc/cron.daily jobs"
dnf install -y -q cronie
systemctl enable --now crond.service

if [ ! -x /usr/bin/docker ]; then
  echo "[INFO] Installing docker"
  dnf install -y -q docker
  docker --version
  usermod -a -G docker ec2-user
  systemctl enable docker.service
  systemctl start docker.service
else
  echo "[INFO] docker already installed"
fi

if [ ! -x /usr/bin/docker-compose ]; then
  echo "[INFO] Installing docker-compose by downloading binary docker-compose-$(uname -s)-$(uname -m)"
  curl -sSL "https://github.com/docker/compose/releases/latest/download/docker-compose-$(uname -s)-$(uname -m)" -o /usr/local/bin/docker-compose
  chmod +x /usr/local/bin/docker-compose
  ln -fs /usr/local/bin/docker-compose /usr/bin/docker-compose
  docker-compose --version
else
  echo "[INFO] docker-compose already installed in /usr/bin/docker-compose"
fi

# postgres client is available natively on AL2023 (backup-db in appctl.sh uses docker anyway)
if [ ! -x /usr/bin/psql ]; then
  echo "[INFO] Installing postgresql client including pg_dump"
  dnf install -y -q postgresql16 || dnf install -y -q postgresql15
  psql --version
else
  echo "[INFO] postgresql already installed"
fi

# no EPEL on AL2023, so we install certbot into a dedicated venv as recommended by AWS / EFF
if [ ! -x /usr/bin/certbot ]; then
  echo "[INFO] Installing certbot into /opt/certbot venv"
  python3 -m venv /opt/certbot
  /opt/certbot/bin/pip install -q --upgrade pip
  /opt/certbot/bin/pip install -q certbot
  ln -fs /opt/certbot/bin/certbot /usr/bin/certbot
  certbot --version
else
  echo "[INFO] certbot already installed"
fi

# install common packages
echo "[INFO] Installing common packages git, jq etc."
dnf install -y -q unzip git jq nmap-ncat
# nice to have, but not necessarily available in AL2023 repos, so we don't fail if missing
dnf install -y -q lzop fortune-mod || echo "[WARN] optional packages lzop / fortune-mod not available"

# certbot certonly --dry-run
echo "[INFO] Checking letsencrypt history status"
# bucket_name is not assigned, but injected into the template
# shellcheck disable=SC2154
if [ -d /etc/letsencrypt/live ]; then
  echo "[INFO] /etc/letsencrypt already exists with content (wip: care for changed domain names)"
elif aws s3api head-object --bucket "${bucket_name}" --key backup/letsencrypt.tar.gz; then
  echo "[INFO] local /etc/letsencrypt/live not found but s3 backup is available, downloading archive"
  aws s3 cp "s3://${bucket_name}/backup/letsencrypt.tar.gz" /tmp/letsencrypt.tar.gz
  tar -C /etc -xvf /tmp/letsencrypt.tar.gz
else
  echo "[INFO] No local or s3 backed up letsencrypt config found, new one will be requested"
fi
if [ ! -f /etc/ssl/certs/dhparam.pem ]; then
  # https://scaron.info/blog/improve-your-nginx-ssl-configuration.html
  echo "[INFO] Generating /etc/ssl/certs/dhparam.pem with OpenSSL and stronger key-size. this could take a while"
  openssl dhparam -out /etc/ssl/certs/dhparam.pem 2048 2>/dev/null # takes about 30s
fi

# setup app home directory with scripts and permissions
# AL2023 enforces IMDSv2, so we need a session token to access instance metadata
echo "[INFO] Setting up application home"
imds_token=$(curl -sS -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 300")
curl -sS -H "X-aws-ec2-metadata-token: $imds_token" http://169.254.169.254/latest/user-data >/home/ec2-user/user-data.sh
aws s3 cp "s3://${bucket_name}/deploy/appctl.sh" /home/ec2-user/appctl.sh
aws s3 cp "s3://${bucket_name}/deploy/.env_config" /home/ec2-user/.env_config
chmod ugo+x /home/ec2-user/appctl.sh
chown ec2-user:ec2-user /home/ec2-user/appctl.sh /home/ec2-user/user-data.sh

# appctl_targets is "all" for prod, but a side-effect free subset for candidate instances
# (no cron backups to s3, no polly kafka consumer etc.) which run in parallel to prod
echo "[INFO] Cloud Init completed, running /home/ec2-user/appctl.sh ${appctl_targets} to ramp up components"
sudo -H -u ec2-user bash -c 'cd /home/ec2-user; ./appctl.sh setup pull-secrets; ./appctl.sh ${appctl_targets}'
