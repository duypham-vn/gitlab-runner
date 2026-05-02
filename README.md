# GitLab Runner for Local Testing — via Docker + Cloudflare Tunnel

Runs a GitLab Runner inside Docker on local machine with a Cloudflare tunnel for a stable public identity, and is locked so only your authorised projects can use it.

---

## Architecture

```
GitLab CI ──► polls ──► gitlab-runner (Docker)
                              │
                         docker.sock (runs job containers locally)
                              │
                    cloudflared (outbound tunnel → Cloudflare network)
```

The runner makes **outbound-only** connections — no open inbound ports on your local machine.  
`cloudflared` gives the runner a stable Cloudflare identity so the tunnel stays healthy across IP changes and sleep/wake cycles.

---

## Security model

| Layer                 | How it works                                                                                                                 |
| --------------------- | ---------------------------------------------------------------------------------------------------------------------------- |
| **Runner token**      | Only the holder of `GITLAB_RUNNER_TOKEN` can register this runner                                                            |
| **Locked runner**     | `--locked true` binds the runner to the project/group it was registered from — other projects cannot use it                  |
| **Tag enforcement**   | `--run-untagged false` means only jobs that explicitly set `tags: [local-machine]` (or whatever you set) are dispatched here |
| **Cloudflare tunnel** | No port is exposed on your local machine; all traffic flows outbound through Cloudflare                                      |

---

## Prerequisites

- [Docker Desktop](https://www.docker.com/products/docker-desktop/) running on local machine
- A Cloudflare account with a tunnel created (Zero Trust → Networks → Tunnels)
- A GitLab project or group (gitlab.com or self-hosted)

---

## One-time setup

### 1. Create a Cloudflare Tunnel

1. Open **Cloudflare Zero Trust** → **Networks** → **Tunnels** → **Create a tunnel**
2. Choose **Cloudflared** connector type
3. Copy the **tunnel token** shown on the install page

### 2. Create a GitLab Runner token

**Project runner** (recommended — most locked-down):

> GitLab project → Settings → CI/CD → Runners → New project runner  
> Enable **"Run untagged jobs"? No** and set your tag (e.g. `local-machine`), then copy the token.

**Group runner** (if you want it shared across multiple projects in the same group):

> GitLab group → Settings → CI/CD → Runners → New group runner

### 3. Configure secrets

```bash
cp env.example .env
# Edit .env and fill in all four values
```

### 4. Register and start

```bash
./setup.sh
```

That's it. The runner appears as **Online** in your GitLab project's Runner settings.

---

## Day-to-day commands

```bash
# Start
docker compose --env-file .env up -d

# Stop
docker compose down

# View logs
docker compose logs -f

# Check runner status
docker exec gitlab-runner gitlab-runner status

# Restart after config.toml edits (no re-registration needed)
docker compose restart gitlab-runner
```

---

## Using the runner in .gitlab-ci.yml

```yaml
build:
  tags:
    - local-machine # must match GITLAB_RUNNER_TAGS in .env
  image: node:20
  script:
    - npm ci
    - npm run build
```

Jobs **without** a matching tag will not be dispatched to this runner.

---

## Troubleshooting

| Symptom                                   | Fix                                                                  |
| ----------------------------------------- | -------------------------------------------------------------------- |
| Runner shows "offline"                    | `docker compose logs gitlab-runner` — check token and URL            |
| Cloudflare tunnel not connecting          | `docker compose logs cloudflared` — verify `CLOUDFLARE_TUNNEL_TOKEN` |
| Jobs stuck "pending"                      | Confirm the job has a matching `tags:` entry                         |
| `config.toml` missing `[[runners]]` block | Re-run `./setup.sh` (it calls `gitlab-runner register`)              |
