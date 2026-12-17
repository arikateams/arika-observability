# Arika Platform

Infrastructure and observability for Arika live in this repository. The frontend
and backend application source remain in the sibling `arika-fe/` and `arika-be/`
repositories.

## Repository layout

- `ansible/` — Ubuntu host bootstrap, Nginx proxy configuration, and environment inventories.
- `nginx/` — shared Nginx configuration used by the local Compose stack and host setup.
- `observability/` — Prometheus, Grafana, Alertmanager, Loki, and exporter configuration.
- `terraform/` — environment configuration and reusable modules.
- `docker-compose.yml` — local app and monitoring stack; expects the sibling app repositories.

## Local development and monitoring

From `arika-platform/`, copy the monitoring example environment file and set
non-default Grafana credentials:

```sh
cp observability/.env.monitoring.example .env
```

Create `../arika-be/.env` with the backend's required local environment
variables, including its database and Redis URLs. Then validate and start the
stack:

```sh
docker compose config
docker compose up -d
./observability/scripts/verify-observability.sh
```

The local Nginx container proxies the frontend and API and writes access logs
to a shared volume. `prometheus-nginxlog-exporter` converts those logs into
request and latency metrics. For the systemd Nginx deployment, configure the
native log format from `nginx/native-log-format.conf`.

## Bootstrap staging and production hosts

From this directory, create an ignored inventory for each environment and edit
the host address, initial Ubuntu SSH user, and `arika_deploy_ssh_public_key`:

```sh
cp ansible/inventories/staging/hosts.example.yml ansible/inventories/staging/hosts.yml
cp ansible/inventories/production/hosts.example.yml ansible/inventories/production/hosts.yml
```

Install Ansible on the control machine, then validate and bootstrap staging:

```sh
cd ansible
ansible-playbook -i inventories/staging/hosts.yml site.yml --syntax-check
ansible staging -i inventories/staging/hosts.yml -m ping
ansible-playbook -i inventories/staging/hosts.yml site.yml --check --diff
ansible-playbook -i inventories/staging/hosts.yml site.yml
```

The first run uses the existing Ubuntu admin account. It creates the `arika`
deploy account, installs its SSH key, Node.js 22, PM2, Docker/Compose, and
configures Nginx. Verify SSH access as `arika` before using that account for
later runs. Repeat for production only after confirming the staging host.
Bootstrap locks the root password but allows root key-based SSH; password SSH
for other users is unchanged. Review [`ansible/README.md`](ansible/README.md)
for inventory details and privilege implications.

The proxy expects the frontend on port `3000` and API on `3001`. DNS must point
the environment hostnames to the correct server. The Ansible role configures
HTTP only; provision TLS separately before using `https://` URLs.

## Application CI/CD

Each app repository contains its own CI and deployment workflows. Pull requests
to `staging` or `main` run CI. A push to `staging` deploys to the staging GitHub
environment; a push to `main` deploys to production after CI passes. The
backend's staging and production workflows share deployment logic but use
separate GitHub environments, hosts, and credentials. Configure each app
repository's required GitHub secrets and environment variables as documented
in its README. Protect the production environment with required reviewers if
deployments need approval.

## Terraform

Run Terraform from the selected environment directory under
`terraform/environments/`. State files, `.terraform/` data, and `*.tfvars` files
are kept local and excluded from Git. Never commit environment credentials.

## DORA and cost reporting

Use the platform scripts to produce deployment and cost reports:

```bash
./scripts/track-dora.sh arikateams/arika-be main dora-backend.json
./scripts/track-dora.sh arikateams/arika-fe main dora-frontend.json
./scripts/aws-cost-review.sh us-east-1
```

The DORA script uses GitHub Actions workflow history and is transparent about
its lead-time, change-failure, and MTTR limitations. Monthly targets and cost
controls are defined in `observability/docs/DORA_AND_COST_POLICY.md`.
