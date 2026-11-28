#!/usr/bin/env bash
# Install the provisioned Grafana dashboards on runs-server.
#   First run:  registers the provider + copies dashboards, restarts Grafana once (provider config
#               is only read at startup).
#   Later runs: just copy changed JSON; Grafana picks it up within ~30s (restart is harmless but unneeded).
# Run from anywhere; asks for the VM sudo password once. Override target: VM=user@host ./install-...sh
set -euo pipefail
VM="${VM:-skminfotech@192.168.4.101}"
KEY="${KEY:-$HOME/.ssh/id_ed25519}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SSH_OPTS=(-i "$KEY")

DASHBOARDS=("$ROOT/grafanna/Logs_All_Services.json")   # add more files here to provision them too

for f in "${DASHBOARDS[@]}" "$ROOT/grafana-dashboards-provider.yaml"; do
  python3 -c 'import json,sys; json.load(open(sys.argv[1]))' "$f" 2>/dev/null || [[ "$f" == *.yaml ]] || { echo "invalid JSON: $f" >&2; exit 1; }
done

echo "Copying files to $VM:/tmp/grafana-prov ..."
ssh "${SSH_OPTS[@]}" "$VM" 'rm -rf /tmp/grafana-prov && mkdir -p /tmp/grafana-prov'
scp "${SSH_OPTS[@]}" -q "${DASHBOARDS[@]}" "$ROOT/grafana-dashboards-provider.yaml" "$VM:/tmp/grafana-prov/"

echo "Installing (sudo password for the VM will be asked once)..."
ssh -t "${SSH_OPTS[@]}" "$VM" '
  set -e
  sudo install -d -m 750 -o root -g grafana /var/lib/grafana/dashboards
  sudo install -m 640 -o root -g grafana /tmp/grafana-prov/*.json /var/lib/grafana/dashboards/
  sudo install -m 640 -o root -g grafana /tmp/grafana-prov/grafana-dashboards-provider.yaml /etc/grafana/provisioning/dashboards/runs-server.yaml
  sudo systemctl restart grafana-server
  rm -rf /tmp/grafana-prov
  sleep 6
  systemctl is-active grafana-server
'
echo "Done. Check: journalctl -u grafana-server --since -2min | grep -i provision"
