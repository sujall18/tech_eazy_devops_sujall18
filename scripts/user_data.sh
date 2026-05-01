#!/bin/bash
set -euo pipefail

LOG_FILE="/var/log/app-deploy.log"
exec > >(tee -a "$LOG_FILE") 2>&1

echo "=== Deployment started at $(date) ==="

# Update package index and install dependencies
apt-get update -y
apt-get install -y openjdk-21-jdk git maven curl

# Create a dedicated non-root user to run the application
if ! id -u appuser &>/dev/null; then
  useradd -r -m -d /opt/appuser -s /bin/false appuser
fi

# Clone application source
APP_DIR="/opt/techeazy-devops"
rm -rf "$APP_DIR"
git clone https://github.com/techeazy-consulting/techeazy-devops.git "$APP_DIR"
chown -R appuser:appuser "$APP_DIR"

# Build as the app user
cd "$APP_DIR"
sudo -u appuser mvn clean package -q -DskipTests

echo "=== Build complete ==="

# Create a systemd service so the app restarts automatically on failure
cat > /etc/systemd/system/techeazy-app.service <<EOF
[Unit]
Description=TechEazy DevOps Application
After=network.target

[Service]
Type=simple
User=appuser
WorkingDirectory=/opt/techeazy-devops
ExecStart=/usr/bin/java -jar target/techeazy-devops-0.0.1-SNAPSHOT.jar
Restart=on-failure
RestartSec=10
StandardOutput=append:/var/log/techeazy-app.log
StandardError=append:/var/log/techeazy-app.log

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable techeazy-app
systemctl start techeazy-app

echo "=== App service started, running health check ==="

# Wait up to 2 minutes for the app to respond on port 80
for i in $(seq 1 12); do
  if curl -sf http://localhost:80 > /dev/null 2>&1; then
    echo "=== App is healthy (attempt $i) — deployment complete at $(date) ==="
    exit 0
  fi
  echo "Health check attempt $i/12 — waiting 10s..."
  sleep 10
done

echo "=== ERROR: App did not become healthy within 2 minutes ==="
systemctl status techeazy-app --no-pager
exit 1
