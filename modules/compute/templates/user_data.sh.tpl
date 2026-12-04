#!/bin/bash
# Bootstraps a React + Spring Boot application instance. Everything is
# installed and started automatically; no manual steps are required.
set -euxo pipefail
exec > >(tee /var/log/user-data.log | logger -t user-data -s 2>/dev/console) 2>&1

echo "=== Installing Java 17 and nginx ==="
dnf install -y java-17-amazon-corretto-headless nginx jq

# Dedicated, unprivileged service account for the backend.
id app >/dev/null 2>&1 || useradd --system --home-dir /opt/app --shell /sbin/nologin app
install -d -o app -g app -m 0750 /opt/app

echo "=== Fetching the database password from SSM Parameter Store ==="
DB_PASSWORD=$(aws ssm get-parameter \
  --name "${db_password_parameter_name}" \
  --with-decryption \
  --region "${aws_region}" \
  --query Parameter.Value \
  --output text)

cat > /etc/module7-app.env <<ENV
SPRING_DATASOURCE_URL=jdbc:postgresql://${db_host}:${db_port}/${db_name}
SPRING_DATASOURCE_USERNAME=${db_username}
SPRING_DATASOURCE_PASSWORD=$DB_PASSWORD
SPRING_DATASOURCE_HIKARI_MAXIMUM_POOL_SIZE=5
APP_ENVIRONMENT=${environment}
SERVER_PORT=8080
ENV
chmod 600 /etc/module7-app.env
chown root:root /etc/module7-app.env

echo "=== Downloading the Spring Boot jar from S3 ==="
aws s3 cp "s3://${artifact_bucket}/backend/app.jar" /opt/app/app.jar --region "${aws_region}"
chown app:app /opt/app/app.jar

cat > /etc/systemd/system/module7-app.service <<'UNIT'
[Unit]
Description=Module 7 Spring Boot backend
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
User=app
Group=app
EnvironmentFile=/etc/module7-app.env
WorkingDirectory=/opt/app
ExecStart=/usr/bin/java -Xms128m -Xmx384m -jar /opt/app/app.jar
SuccessExitStatus=143
Restart=always
RestartSec=5
NoNewPrivileges=true
PrivateTmp=true

[Install]
WantedBy=multi-user.target
UNIT

systemctl daemon-reload
systemctl enable --now module7-app

echo "=== Publishing the React build ==="
rm -rf /usr/share/nginx/html/*
aws s3 sync "s3://${artifact_bucket}/frontend/" /usr/share/nginx/html/ --delete --region "${aws_region}"
echo "ok" > /usr/share/nginx/html/health.html
chown -R nginx:nginx /usr/share/nginx/html
restorecon -R /usr/share/nginx/html || true

cat > /etc/nginx/nginx.conf <<'NGINX'
user nginx;
worker_processes auto;
error_log /var/log/nginx/error.log notice;
pid /run/nginx.pid;

events {
    worker_connections 1024;
}

http {
    include /etc/nginx/mime.types;
    default_type application/octet-stream;

    log_format main '$remote_addr - $remote_user [$time_local] "$request" '
                    '$status $body_bytes_sent "$http_referer" '
                    '"$http_user_agent" "$http_x_forwarded_for"';

    access_log /var/log/nginx/access.log main;
    sendfile on;
    keepalive_timeout 65;
    server_tokens off;

    server {
        listen ${app_port} default_server;
        server_name _;
        root /usr/share/nginx/html;
        index index.html;

        # React single-page application
        location / {
            try_files $uri $uri/ /index.html;
        }

        # Spring Boot REST API
        location /api/ {
            proxy_pass http://127.0.0.1:8080;
            proxy_http_version 1.1;
            proxy_set_header Host $host;
            proxy_set_header X-Real-IP $remote_addr;
            proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
            proxy_set_header X-Forwarded-Proto $scheme;
            proxy_connect_timeout 5s;
            proxy_read_timeout 30s;
        }
    }
}
NGINX

setsebool -P httpd_can_network_connect 1 || true
nginx -t
systemctl enable nginx
systemctl restart nginx

echo "=== Application instance bootstrap complete ==="
