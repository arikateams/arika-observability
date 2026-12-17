# Arika Production Setup Guide

## Environment Overview

| Environment | Purpose | Host layout | Branch |
|---|---|---|---|
| Local development | Build and test individual features | Developer workstation, Docker Compose | Feature branch |
| Staging | Validate releases before production | Separate EC2 host and configuration | `staging` |
| Production | Serve live users | Approved production EC2 host | `main` |

Use separate GitHub environments, secrets, database names, Redis instances,
domains, and deployment directories for staging and production.

## Local Development Setup

The repository commands below use absolute paths under `~/projects/arika`.
Adjust this base path if the repositories were cloned elsewhere. The Docker
build context must be the directory containing the selected application's
`Dockerfile`.

### Frontend

```bash
cd ~/projects/arika/arika-fe
npm ci
cp .env.example .env.local
```

Set the local API URL in `.env.local`:

```dotenv
NEXT_PUBLIC_API_URL=http://localhost:3001
```

Start the frontend:

```bash
npm run dev
```

### Backend

```bash
cd ~/projects/arika/arika-be
npm ci
cp .env.example .env
```

Set local values for:

- `MONGODB_URI`
- `JWT_ACCESS_SECRET`
- `JWT_REFRESH_SECRET`
- `RESEND_API_KEY`
- `EMAIL_FROM`
- `FRONTEND_URL`
- `CLOUDINARY_*`
- `OPENAI_API_KEY`
- `GOOGLE_*`
- `WHATSAPP_*`
- `INSTAGRAM_*`
- `TOKEN_ENCRYPTION_KEY`
- `REDIS_URL`

Generate a local encryption key:

```bash
openssl rand -hex 32
```

Start the backend:

```bash
cd ~/projects/arika/arika-be
npm run start:dev
```

Run local quality checks:

```bash
cd ~/projects/arika/arika-be
npm run lint
npm test -- --runInBand
npm run build
docker build --tag arika-backend:dev .
```

```bash
cd ~/projects/arika/arika-fe
npm run lint
bun test
npm run build
docker build --build-arg NEXT_PUBLIC_API_URL=http://localhost:3001 --tag arika-frontend:dev .
```

Start the local monitoring stack:

```bash
cd ~/projects/arika/arika-platform
cp observability/.env.monitoring.example .env
docker compose --env-file .env up -d
./observability/scripts/verify-observability.sh
```

Local endpoints:

| Service | URL |
|---|---|
| Frontend | `http://localhost:3000` |
| Backend | `http://localhost:3001` |
| Prometheus | `http://localhost:9090` |
| Grafana | `http://localhost:3005` |
| Loki | `http://localhost:3100` |
| Alertmanager | `http://localhost:9093` |

This guide deploys Arika to staging and production using Terraform, Ansible,
Nginx, PM2, GitHub Actions, Prometheus, Grafana, Loki, and Promtail.

## 1. Prerequisites

Install these tools on the operator workstation:

- Git
- Terraform 1.5 or later
- Ansible
- AWS CLI
- GitHub CLI
- Docker and Docker Compose
- SSH client
- `jq`

Required accounts and services:

- AWS account
- GitHub repositories for `arika-be`, `arika-fe`, and `arika-platform`
- MongoDB Atlas cluster
- Redis service
- Domain or DNS provider
- TLS certificate provider or Certbot
- Slack, PagerDuty, or email alert receiver

Before deployment, record:

- AWS region
- Ubuntu AMI ID
- EC2 SSH key name
- EC2 public IP or Elastic IP
- Frontend hostname
- Backend API hostname
- Monitoring hostname
- MongoDB Atlas connection URI
- Redis URI

## 2. Repository Layout

```text
arika-be/       NestJS backend
arika-fe/       Next.js frontend
arika-platform/ Terraform, Ansible, Nginx, and observability
```

Clone all repositories beside one another:

```bash
git clone git@github.com:arikateams/arika-be.git
git clone git@github.com:arikateams/arika-fe.git
git clone git@github.com:arikateams/arika-platform.git
```

Never commit `.env`, private keys, Terraform state, or deployment credentials.

## 3. Prepare AWS Infrastructure

Create AWS credentials for the workstation or CI identity. Do not place the
credentials in repository files.

```bash
aws configure
aws sts get-caller-identity
```

Configure production variables:

```bash
cd ~/projects/arika/arika-platform/terraform/environments/production
edit production.tfvars
```

Set at least:

```hcl
ami_id          = "ami-..."
instance_type   = "t3.micro"
instance_count  = 1
environment     = "production"
key_name        = "arika-production"
private_key_path = "/absolute/private/key/directory/"
```

Terraform creates:

- EC2 application instance
- Security group
- SSH key pair
- Elastic IP
- GP3 root volume
- Environment, project, cost-center, owner, and management tags

Initialize and validate:

```bash
cd ~/projects/arika/arika-platform
terraform -chdir=terraform/environments/production init
terraform -chdir=terraform/environments/production fmt -check
terraform -chdir=terraform/environments/production validate
terraform -chdir=terraform/environments/production plan \
  -var-file=production.tfvars
```

Review the plan, then apply it:

```bash
terraform -chdir=terraform/environments/production apply \
  -var-file=production.tfvars
```

Capture the output and assign the public IP or Elastic IP to the deployment
DNS records.

The current module is a learning/single-host setup. Before production launch,
configure remote Terraform state storage with locking and add separate
staging and production state backends.

### Staging Infrastructure

Configure staging variables:

```bash
cd ~/projects/arika/arika-platform/terraform/environments/staging
edit staging.tfvars
```

Set staging-specific values:

```hcl
ami_id           = "ami-..."
instance_type    = "t3.micro"
instance_count   = 1
environment      = "staging"
key_name         = "arika-staging"
private_key_path = "/absolute/private/key/directory/"
```

Initialize, validate, plan, and apply staging separately:

```bash
cd ~/projects/arika/arika-platform
terraform -chdir=terraform/environments/staging init
terraform -chdir=terraform/environments/staging fmt -check
terraform -chdir=terraform/environments/staging validate
terraform -chdir=terraform/environments/staging plan -var-file=staging.tfvars
terraform -chdir=terraform/environments/staging apply -var-file=staging.tfvars
```

Staging must use a separate host, secrets, database, Redis instance, and DNS
names. Do not point staging at the production MongoDB database or production
Redis instance.

## 4. Configure the Host with Ansible

### Bootstrap Staging

Create the staging inventory:

```bash
cd ~/projects/arika/arika-platform/ansible
cp inventories/staging/hosts.example.yml inventories/staging/hosts.yml
```

Set:

```yaml
arika_deploy_ssh_public_key: "ssh-ed25519 ..."
ansible_host: "<staging-public-ip>"
ansible_user: "ubuntu"
```

Run staging checks and bootstrap:

```bash
ansible-playbook -i inventories/staging/hosts.yml site.yml --syntax-check
ansible staging -i inventories/staging/hosts.yml -m ping
ansible-playbook -i inventories/staging/hosts.yml site.yml --check --diff
ansible-playbook -i inventories/staging/hosts.yml site.yml
```

### Bootstrap Production

Create the production inventory:

```bash
cd ~/projects/arika/arika-platform/ansible
cp inventories/production/hosts.example.yml inventories/production/hosts.yml
```

Set:

```yaml
arika_deploy_ssh_public_key: "ssh-ed25519 ..."
ansible_host: "<production-public-ip>"
ansible_user: "ubuntu"
```

Review the inventory, then run:

```bash
ansible-playbook -i inventories/production/hosts.yml site.yml --syntax-check
ansible production -i inventories/production/hosts.yml -m ping
ansible-playbook -i inventories/production/hosts.yml site.yml --check --diff
ansible-playbook -i inventories/production/hosts.yml site.yml
```

Ansible installs and configures:

- Ubuntu security basics
- Node.js 22
- Docker and Docker Compose
- PM2
- Nginx
- Deployment user
- SSH key access
- Reverse-proxy configuration

Verify SSH access as the deployment user:

```bash
ssh arika@<production-public-ip>
```

## 5. Configure DNS and TLS

Configure separate DNS records for each environment:

Create DNS records:

| Name | Environment | Target |
|---|---|---|
| `staging.arika.com.ng` | Staging | Staging public IP |
| `staging.api.arika.com.ng` | Staging | Staging public IP |
| `arika.com.ng` | Production | Production public IP |
| `www.arika.com.ng` | Production | Production public IP |
| `api.arika.com.ng` | Production | Production public IP |
| `monitoring.arika.com.ng` | Production | Production public IP |

Configure HTTPS in the web server layer before accepting production traffic.
The current Nginx template serves HTTP until certificates are provisioned.

At minimum:

1. Install Certbot or an equivalent TLS manager.
2. Issue certificates for frontend and API hostnames.
3. Redirect HTTP to HTTPS.
4. Disable public access to monitoring, metrics, and database ports.

Restrict SSH to approved administrator IP ranges or use a managed access
gateway.

## 6. Configure Backend Secrets

### Staging

Create a GitHub `staging` environment and configure all backend and frontend
secrets with staging-specific values. Keep staging separate from production:

- MongoDB URI and database
- Redis URI
- JWT signing secrets
- OAuth callback URLs
- WhatsApp and Instagram credentials
- Email provider credentials
- Cloudinary credentials
- OpenAI API key
- Token encryption key
- EC2 host, SSH key, and SSH user
- Public staging frontend URL

Do not reuse production credentials or point staging to production data.

### Production

Create backend deployment secrets in the GitHub `production` environment:

| Secret or variable | Purpose |
|---|---|
| `EC2_HOST` | Production host address |
| `EC2_USER` | Deployment SSH user |
| `EC2_SSH_KEY` | Private SSH key |
| `MONGODB_URI` | MongoDB Atlas URI |
| `JWT_ACCESS_SECRET` | Access-token signing secret |
| `JWT_REFRESH_SECRET` | Refresh-token signing secret |
| `RESEND_API_KEY` | Email provider key |
| `CLOUDINARY_API_KEY` | Cloudinary API key |
| `CLOUDINARY_API_SECRET` | Cloudinary API secret |
| `OPENAI_API_KEY` | OpenAI API key |
| `GOOGLE_CLIENT_ID` | Google OAuth client ID |
| `GOOGLE_CLIENT_SECRET` | Google OAuth secret |
| `GOOGLE_CALLBACK_URL` | Google OAuth callback URL |
| `TOKEN_ENCRYPTION_KEY` | 64-character hexadecimal AES-256 key |
| `WHATSAPP_ACCESS_TOKEN` | WhatsApp integration token |
| `WHATSAPP_PHONE_NUMBER_ID` | WhatsApp phone number ID |
| `WHATSAPP_BUSINESS_ACCOUNT_ID` | WhatsApp business account ID |
| `WHATSAPP_WEBHOOK_VERIFY_TOKEN` | WhatsApp webhook verification token |
| `INSTAGRAM_ACCESS_TOKEN` | Instagram integration token |
| `INSTAGRAM_ACCOUNT_ID` | Instagram account ID |
| `INSTAGRAM_WEBHOOK_VERIFY_TOKEN` | Instagram webhook verification token |
| `REDIS_URL` | Redis connection URI |
| `FRONTEND_URL` | Allowed frontend hostname |

Do not use the example zero key in `arika-be/.env.example` for production.
Generate the key with:

```bash
openssl rand -hex 32
```

Configure the GitHub production environment with required reviewers.

## 7. Configure Frontend Secrets

Configure the staging GitHub environment with staging-specific frontend SSH
and API URL values.

Create frontend secrets in the GitHub `production` environment:

| Secret | Purpose |
|---|---|
| `NEXT_PUBLIC_API_URL` | Public backend URL |
| `SERVER_SSH_KEY` | Frontend deployment private key |
| `SERVER_KNOWN_HOSTS` | SSH host key |
| `SERVER_USER` | Deployment SSH user |
| `SERVER_HOST` | Frontend host |
| `SERVER_PATH` | Frontend directory |
| `SERVER_PORT` | SSH port, normally `22` |

The frontend deployment workflow uses Next.js standalone mode and runs the
server as a dedicated PM2 process slot.

## 8. Protect GitHub Branches

Configure repository rules for `main` and `staging`:

1. Require pull requests before merging.
2. Require at least one approving review.
3. Require CI to pass.
4. Require CodeQL status checks.
5. Require branches to be current.
6. Restrict direct pushes and force-pushes.
7. Prevent deletion of protected branches.

Configure the production environment with required reviewers. Set backend and
frontend concurrency groups to prevent overlapping releases.

### Promote Staging to Production

1. Open a pull request from a feature branch to `staging`.
2. Run staging CI and deployment.
3. Confirm staging health, logs, metrics, and rollback.
4. Open a pull request from `staging` to `main`.
5. Require peer review and passing CI.
6. Merge to `main`.
7. Require production environment approval.
8. Run backend and frontend production deployments.
9. Verify production health and preserve rollback evidence.

## 9. Deploy MongoDB-Dependent Schema Changes

MongoDB and Atlas are shared by both active PM2 release slots.

Before deployment:

1. Make schema changes additive and backward-compatible.
2. Deploy code that tolerates old and new document shapes.
3. Run migrations as a separate, reviewed operation.
4. Avoid destructive field renames or deletes during cutover.
5. Use an expand/contract sequence for indexes and required fields.
6. Test migration rollback or forward-fix behavior.

MongoDB credentials must not be written to a repository or Docker image.

## 10. Deploy Backend with Two PM2 Slots

The backend workflow alternates ports and directories:

| Slot | Application directory | PM2 name | Port |
|---|---|---|---|
| Blue | `/opt/arika/production/arika-backend` | `arika-backend-blue` | `3001` |
| Green | `/opt/arika/production/arika-backend-green` | `arika-backend-green` | `3002` |

For a deployment:

1. CI and tests pass.
2. The inactive slot receives source, dependencies, build, and `.env`.
3. The candidate PM2 process starts.
4. `/health` is checked at the candidate port.
5. Nginx configuration is tested and atomically reloaded.
6. Nginx switches to the candidate upstream.
7. The previous PM2 process is stopped.
8. The active-slot file is updated.

The previous slot remains recoverable only while its source directory and build
remain available.

## 11. Deploy Frontend with Two PM2 Slots

The frontend workflow alternates ports and directories:

| Slot | Application directory | PM2 name | Port |
|---|---|---|---|
| Blue | `/opt/arika/production/arika-fe` | `arika-fe-blue` | `3000` |
| Green | `/opt/arika/production/arika-fe-green` | `arika-fe-green` | `3003` |

The candidate receives the build, starts on its port, passes an HTTP check,
and becomes the Nginx upstream. The previous frontend process is then stopped.

## 12. Roll Back a Deployment

Automatic backend and frontend rollback paths:

1. Select the previous slot from `.previous-slot`.
2. Restore its recorded Git SHA.
3. Rebuild dependencies and application code.
4. Start the previous PM2 process.
5. Check `/health` or `/`.
6. Switch Nginx upstream to the previous port.
7. Stop the failed active process.

Manual backend rollback:

```bash
cd /opt/arika/production/arika-backend
cat .previous-slot
cat .active-slot
pm2 status
sudo nginx -t
sudo nginx -s reload
```

Database changes are not automatically rolled back. Use a forward fix or an
approved reversible migration plan.

## 13. Configure Observability

Prepare Grafana credentials:

```bash
cd ~/projects/arika/arika-platform
cp observability/.env.monitoring.example .env
```

Set:

```dotenv
GRAFANA_ADMIN_USER=arika-admin
GRAFANA_ADMIN_PASSWORD=<strong-random-password>
SLACK_WEBHOOK_URL=<secret>
```

Do not commit the resulting `.env`.

Start the monitoring stack:

```bash
cd ~/projects/arika/arika-platform
docker compose --env-file .env up -d
./observability/scripts/verify-observability.sh
```

Verify:

- Prometheus targets
- Alertmanager health
- Grafana health
- Loki readiness
- Promtail ingestion
- Backend and frontend metrics
- Nginx access metrics
- Host CPU, memory, and disk metrics

Configure one external Alertmanager receiver through a secret-managed
configuration process. Do not commit webhook URLs or SMTP passwords.

## 14. Configure SLO and Error-Budget Response

The project defines:

- 99.5% availability over 30 days
- P95 backend latency below 2 seconds
- 0.5% monthly error budget

When `BackendErrorBudgetBurnFast` fires:

1. Pause feature deployments.
2. Confirm user impact.
3. Investigate 5xx and latency symptoms.
4. Roll back if correlated with a deployment.

When `BackendErrorBudgetDepleted` fires:

1. Preserve incident evidence.
2. Require operations approval before the next feature release.
3. Prioritize reliability and rollback work.

## 15. Configure Incident Response

Before launch:

1. Assign an incident commander rotation.
2. Assign a privacy/compliance owner.
3. Add an external alert receiver.
4. Test notification delivery.
5. Review `observability/docs/INCIDENT_RESPONSE_RUNBOOK.md`.
6. Keep `POST_INCIDENT_REVIEW_TEMPLATE.md` available for every PIR.
7. Review `PRIVACY_AND_RETENTION_POLICY.md` with legal/compliance owners.

## 16. Cost and DORA Reporting

Run AWS and DORA reviews:

```bash
cd ~/projects/arika/arika-platform
./scripts/aws-cost-review.sh us-east-1
./scripts/track-dora.sh arikateams/arika-be main dora-backend.json
./scripts/track-dora.sh arikateams/arika-fe main dora-frontend.json
```

Track monthly:

- Deployment frequency
- Lead time
- Change failure rate
- Mean time to recovery
- AWS monthly spend
- Unattached Elastic IPs
- Stopped instances
- Untagged resources
- MongoDB Atlas spend

Configure AWS Budgets at 80% and 100% of the monthly spend threshold.

## 17. Production Readiness Checklist

Before opening public traffic:

- [ ] Remote Terraform state and locking are configured.
- [ ] AWS and infrastructure plans were reviewed.
- [ ] SSH is restricted to approved sources.
- [ ] TLS certificates are active.
- [ ] Database and Redis are private or provider-controlled.
- [ ] GitHub branch protection is enabled.
- [ ] Required peer reviewers are configured.
- [ ] Secrets are stored outside Git and Docker layers.
- [ ] Docker images run as non-root users.
- [ ] HIGH/CRITICAL container scan findings are resolved.
- [ ] Unit and integration tests pass.
- [ ] Staging deployment has succeeded.
- [ ] Backend and frontend PM2 cutovers have been tested.
- [ ] Rollback has been tested.
- [ ] Health endpoints respond.
- [ ] External alert notifications are delivered.
- [ ] Loki and Prometheus retain approved data.
- [ ] PII redaction is verified.
- [ ] MongoDB backup and restore are tested.
- [ ] AWS cost tags and budget alerts are active.
- [ ] DORA reporting is scheduled.
- [ ] PIR and incident owners are assigned.

Replace the final checkbox placeholder with `[ ]` or `[x]` during release review.

## 18. Post-Launch Routine

- Review GitHub branch and environment access monthly.
- Patch host and container base images.
- Rotate secrets and SSH credentials on the approved schedule.
- Review AWS costs and right-sizing weekly.
- Review DORA metrics monthly.
- Run rollback tests quarterly.
- Test MongoDB restore procedures quarterly.
- Review Loki and Prometheus retention monthly.
- Conduct a blameless PIR within two business days of significant incidents.
