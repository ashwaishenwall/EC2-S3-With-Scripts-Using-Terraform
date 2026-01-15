#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'

# Defaults (can be overridden via environment variables)
DB_ROOT_PASS="${DB_ROOT_PASS:-ChangeMe123!}"
DB_NAME="${DB_NAME:-mydb}"
DB_USER="${DB_USER:-myuser}"
DB_PASS="${DB_PASS:-userpass123!}"

# Update package list
apt-get update

# Install Nginx and MySQL server non-interactively
DEBIAN_FRONTEND=noninteractive apt-get install -y mysql-server nginx

# Enable and start nginx
if systemctl list-unit-files | grep -q '^nginx\.service'; then
	systemctl enable --now nginx.service
else
	systemctl enable --now nginx || true
fi

# Create a basic index page (idempotent)
mkdir -p /var/www/html
cat > /var/www/html/index.html <<'HTML'
<!doctype html>
<html><head><meta charset="utf-8"><title>nginx</title></head>
<body><h1>Nginx is running</h1></body></html>
HTML
chown -R www-data:www-data /var/www/html || true

# Start and enable MySQL service (try common service names)
if systemctl list-unit-files | grep -q '^mysql\.service'; then
	systemctl enable --now mysql.service
elif systemctl list-unit-files | grep -q '^mysqld\.service'; then
	systemctl enable --now mysqld.service
else
	systemctl daemon-reload || true
	systemctl enable --now mysql || true
fi

# Wait for MySQL to become available
for i in {1..30}; do
	if mysqladmin ping &>/dev/null; then
		break
	fi
	sleep 1
done

# Secure installation and create DB/user (idempotent)
mysql <<-EOSQL
ALTER USER 'root'@'localhost' IDENTIFIED WITH mysql_native_password BY '${DB_ROOT_PASS}';
DELETE FROM mysql.user WHERE User='';
DROP DATABASE IF EXISTS test;
DELETE FROM mysql.db WHERE Db='test' OR Db='test\\_%';
FLUSH PRIVILEGES;
CREATE DATABASE IF NOT EXISTS \`${DB_NAME}\`;
CREATE USER IF NOT EXISTS '${DB_USER}'@'%' IDENTIFIED BY '${DB_PASS}';
GRANT ALL PRIVILEGES ON \`${DB_NAME}\`.* TO '${DB_USER}'@'%';
FLUSH PRIVILEGES;
EOSQL

echo "MySQL installed and configured. DB=${DB_NAME}, USER=${DB_USER}"