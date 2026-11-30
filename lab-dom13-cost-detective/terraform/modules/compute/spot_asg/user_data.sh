#!/bin/bash
# Stateless demo app: nginx serving a page that says which instance answered
# and whether it is Spot or On-Demand.
set -euo pipefail
dnf install -y nginx
token=$(curl -sX PUT http://169.254.169.254/latest/api/token -H "X-aws-ec2-metadata-token-ttl-seconds: 300")
md() { curl -s -H "X-aws-ec2-metadata-token: $token" "http://169.254.169.254/latest/meta-data/$1"; }
cat > /usr/share/nginx/html/index.html <<HTML
<!doctype html><html><head><meta charset="utf-8"><title>${name}</title></head>
<body style="font-family:sans-serif;margin:3em">
<h1>${name}</h1>
<table cellpadding="6">
<tr><td>Instance</td><td>$(md instance-id)</td></tr>
<tr><td>Type</td><td>$(md instance-type)</td></tr>
<tr><td>AZ</td><td>$(md placement/availability-zone)</td></tr>
<tr><td>Purchase option</td><td><b>$(md instance-life-cycle)</b></td></tr>
</table></body></html>
HTML
echo ok > /usr/share/nginx/html/health
systemctl enable --now nginx
