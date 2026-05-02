#!/usr/bin/env bash
set -euo pipefail

# ── Load .env ─────────────────────────────────────────────────────────────────
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [[ ! -f "$SCRIPT_DIR/.env" ]]; then
  echo "ERROR: .env file not found. Copy env.example → .env and fill in values."
  exit 1
fi

# shellcheck source=/dev/null
source "$SCRIPT_DIR/.env"

# ── Validate required variables ───────────────────────────────────────────────
: "${GITLAB_URL:?GITLAB_URL is required in .env}"
: "${GITLAB_RUNNER_TOKEN:?GITLAB_RUNNER_TOKEN is required in .env}"
: "${GITLAB_RUNNER_NAME:?GITLAB_RUNNER_NAME is required in .env}"
: "${CLOUDFLARE_TUNNEL_TOKEN:?CLOUDFLARE_TUNNEL_TOKEN is required in .env}"

echo "==> Starting containers..."
docker compose -f "$SCRIPT_DIR/docker-compose.yml" --env-file "$SCRIPT_DIR/.env" up -d cloudflared
sleep 3

CONFIG="$SCRIPT_DIR/config/config.toml"
if grep -q "url = \"$GITLAB_URL\"" "$CONFIG" 2>/dev/null; then
  echo "==> Runner already registered in config.toml — skipping registration."
else
  echo "==> Registering GitLab Runner..."
  # The image entrypoint is already `gitlab-runner`, so the command starts with `register` directly.
  # With glrt- tokens (new workflow), tags/locked/run-untagged are set in the GitLab UI — not here.
  docker compose -f "$SCRIPT_DIR/docker-compose.yml" --env-file "$SCRIPT_DIR/.env" run --rm gitlab-runner \
    register \
      --non-interactive \
      --url            "$GITLAB_URL" \
      --token          "$GITLAB_RUNNER_TOKEN" \
      --name           "$GITLAB_RUNNER_NAME" \
      --executor       docker \
      --docker-image   docker:latest \
      --docker-volumes "/var/run/docker.sock:/var/run/docker.sock"
fi

echo "==> Starting GitLab Runner..."
docker compose -f "$SCRIPT_DIR/docker-compose.yml" --env-file "$SCRIPT_DIR/.env" up -d

echo ""
echo "✓ Done! Runner '$GITLAB_RUNNER_NAME' is registered and running."
echo "  Tags, locked status, and run-untagged policy are set on the GitLab server."
