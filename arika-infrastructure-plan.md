# Arika Infrastructure: Terraform + Ansible

**Status:** Repository configuration is in progress; no Terraform apply or Ansible deployment has been run.  
**Scope:** Arika frontend and backend, with separate staging and production environments.  
**Primary tools:** Terraform for provisioning, Ansible for configuration, GitHub Actions for CI/CD.

---

## 1. Objective

Create a repeatable, reviewable infrastructure setup for Arika that separates staging from production, supports safe application deployments and rollbacks, protects secrets, and keeps infrastructure costs visible.

This document includes both the current repository layout and proposed infrastructure
work. Terraform resources have not been applied to cloud infrastructure.

## 2. Current context to preserve

Known from the existing Arika setup:

- Frontend and backend live in separate repositories: `arikateams/arika-fe` and `arikateams/arika-be`.
- Production backend hostname: `api.arika.com.ng`.
- Staging backend hostname: `staging.api.arika.com.ng`.
- Production backend has used `/opt/arika/production/arika-backend` and PM2 process `arika-backend`.
- Staging backend has used `/opt/arika/staging/arika-backend-staging` and PM2 process `arika-backend-staging`.
- Nginx has routed API hostnames to local application ports.
- GitHub Actions already participates in application CI/CD.

These details describe the known setup and may need to be verified before implementation. This plan does **not** assume that production and staging already run on separate machines.

## 3. Proposed responsibilities

### Terraform — provision infrastructure

Terraform should manage resources such as:

- Network and firewall/security-group rules.
- Compute instances or other selected hosting resources.
- DNS records, if DNS management is intentionally brought under Terraform.
- IAM roles and policies required for infrastructure automation.
- Remote Terraform state storage and state locking, where supported.
- Environment-specific variables and outputs.

Terraform should not manage application releases by copying source code onto servers. Keep application deployment in the existing CI/CD workflow.

### Ansible — configure servers

Ansible should configure provisioned hosts consistently:

- Base OS updates and required packages.
- A non-root deployment user and SSH access policy.
- Node.js runtime version, pinned to the version supported by Arika.
- Nginx virtual hosts and reverse-proxy configuration.
- PM2 or the agreed process manager.
- Application directories and ownership.
- Log rotation, service health checks, and basic host hardening.
- Firewall configuration only where its ownership is clearly defined.

Ansible should not store plaintext secrets in the repository or be used to provision cloud resources that Terraform owns.

### GitHub Actions — test and deploy application code

Keep application CI/CD separate from infrastructure provisioning:

- Frontend and backend workflows run linting, tests, and builds.
- Staging deployment happens first.
- Production deployment requires an explicit approval or protected-environment gate.
- Deployments use narrowly scoped credentials and environment-specific secrets.
- Release workflows include health verification and a documented rollback procedure.

Infrastructure changes should use a separate workflow with `terraform fmt`, `validate`, a reviewed plan, and an approval before apply.

## 4. Environment and service layout

Logical environment matrix:

| Environment | Service | Suggested hostname | Purpose |
|---|---|---|---|
| Staging | Frontend | `staging.arika.com.ng` (confirm desired hostname) | Validate frontend changes before release |
| Staging | Backend | `staging.api.arika.com.ng` | Validate API changes |
| Production | Frontend | `arika.com.ng` or current production hostname (verify) | Serve live users |
| Production | Backend | `api.arika.com.ng` | Serve live API traffic |

**Isolation requirement:** Staging must not share production application secrets, writable application data, or deployment credentials. Prefer separate compute resources and separate environment configuration. Database isolation must be designed explicitly; do not point staging at the production database.

## 5. Architecture options to decide before implementation

The existing hosting arrangement and budget need to be confirmed before choosing resources.

### Option A — separate environments on separate hosts

- One or more hosts for staging.
- Separate host(s) for production.
- Nginx terminates HTTP(S) traffic or proxies traffic from the selected TLS/DNS layer.
- Terraform provisions the hosts and network rules.
- Ansible configures each host.
- GitHub Actions deploys application releases.

**Benefit:** clearer isolation and simpler failure boundaries.  
**Trade-off:** higher cost than sharing a host.

### Option B — shared host with strict logical separation

- Staging and production share compute capacity but use separate users, directories, processes, Nginx server blocks, secrets, and data stores.
- Terraform and Ansible still manage the host and its configuration.

**Benefit:** lower cost for a learning or early-stage setup.  
**Trade-off:** weaker isolation; host failure or resource exhaustion can affect both environments. This is not equivalent to production-grade infrastructure isolation.

**Decision:** Do not choose between these options until the current cloud provider, existing instances, budget, and availability requirements have been checked.

## 6. Suggested repository structure

A dedicated infrastructure repository could use this layout:

```text
arika-platform/
├── README.md
├── docs/
│   ├── architecture.md
│   ├── operations.md
│   └── disaster-recovery.md
├── terraform/
│   ├── modules/
│   │   ├── network/
│   │   ├── compute/
│   │   └── dns/
│   └── environments/
│       ├── staging/
│       └── production/
└── ansible/
    ├── ansible.cfg
    ├── inventories/
    │   ├── staging/
    │   └── production/
    ├── group_vars/
    ├── roles/
    │   ├── common/
    │   ├── nodejs/
    │   ├── nginx/
    │   └── app_runtime/
    └── site.yml
```

The repository now contains this combined platform layout. The Ansible role currently
manages the Nginx reverse proxy; the remaining infrastructure components are still
subject to the decisions below.

## 7. Terraform design rules

- Keep staging and production state separate.
- Use a remote state backend with access control and locking where supported; do not commit state files.
- Pin Terraform and provider versions.
- Use variables for environment-specific settings and outputs for values Ansible needs.
- Avoid hard-coded credentials, private keys, and secret values.
- Apply least-privilege IAM permissions.
- Restrict inbound SSH to approved administrative sources or use a managed access method.
- Expose only required application ports; do not expose databases publicly.
- Tag/name resources consistently, for example `arika-staging-*` and `arika-production-*`.
- Review the plan before applying changes.
- Check existing resources and billing before provisioning anything to avoid duplication and unexpected charges.

## 8. Ansible design rules

- Use separate staging and production inventories.
- Prefer reusable roles over a large monolithic playbook.
- Keep playbooks idempotent: a second run should not cause unintended changes.
- Use Ansible Vault or an approved secret manager for sensitive variables.
- Do not commit decrypted vault files, `.env` files, SSH private keys, or credentials.
- Run configuration changes against staging first.
- Use handlers for service restarts when configuration changes.
- Add verification tasks for Nginx configuration, application process status, and health endpoints.
- Avoid making Ansible and Terraform both authoritative for the same resource or setting.

## 9. Secrets and access control

Secrets may include database credentials, JWT/authentication secrets, OAuth credentials, email provider keys, and deployment credentials.

Requirements:

- Keep staging and production secrets separate.
- Store runtime secrets in an approved secret manager or protected CI/CD environment.
- Never put secret values in Terraform outputs, plans intended for broad sharing, logs, or Git.
- Limit GitHub Actions permissions and use short-lived identity federation where the selected provider supports it.
- Protect the production environment with reviewer approval.
- Rotate credentials if they are accidentally exposed.

## 10. Networking and TLS

- Serve public web traffic only on the required HTTP/HTTPS entry points.
- Redirect HTTP to HTTPS after TLS is configured.
- Keep SSH access restricted.
- Keep databases, caches, and internal management ports private.
- Define a single clear owner for each firewall rule to avoid Terraform/Ansible drift.
- Decide whether TLS and DNS are managed by the cloud provider, a DNS/CDN provider, or Nginx/Certbot before implementation.

## 11. Monitoring, backup, and recovery

Minimum operational requirements:

- Health endpoint checks for both API environments.
- Application and Nginx logs with rotation and a retention policy.
- Monitoring for disk, memory, CPU, process health, and certificate expiry.
- Database backup strategy with retention and a tested restore procedure.
- Documented recovery steps for a failed host or bad release.
- Deployment rollback instructions based on a known-good release/commit.
- Alerts for failed deployments and persistent health-check failures.

A backup is not considered reliable until a restore has been tested. Infrastructure recreation alone does not restore application data.

## 12. Implementation phases

### Phase 0 — discovery and safety

- Identify the current cloud provider, region, instances, DNS provider, and existing resources.
- Record which services share hosts and which ports they use.
- Review current monthly spend and free-tier/credit constraints.
- Confirm the production frontend hostname and staging frontend hostname.
- Confirm database/cache hosting, backup requirements, and data separation.
- Decide whether to reuse existing resources or provision replacements.

**Exit criterion:** an agreed inventory and architecture decision with no unknown resource ownership.

### Phase 1 — infrastructure foundation

- Create the infrastructure repository and baseline documentation.
- Configure Terraform versions, providers, state, and environment separation.
- Implement only the agreed network and compute resources.
- Review the Terraform plan before any apply.
- Verify outputs and resource tags.

**Exit criterion:** infrastructure can be planned and reviewed safely for staging without affecting production.

### Phase 2 — configuration management

- Create Ansible inventories and reusable roles.
- Configure a staging host from a clean, repeatable state.
- Verify SSH restrictions, Nginx configuration, runtime version, and process manager.
- Run the playbook twice to check idempotency.

**Exit criterion:** staging configuration is reproducible and passes health checks.

### Phase 3 — staging application delivery

- Connect the existing staging CI/CD workflow.
- Deploy the frontend and backend with separate staging variables and secrets.
- Verify DNS/TLS, API health, frontend-to-API communication, logs, and rollback.
- Confirm staging uses non-production data and credentials.

**Exit criterion:** a release can be deployed, verified, and rolled back in staging.

### Phase 4 — production adoption

- Review staging evidence and the production migration plan.
- Back up relevant data and preserve a known-good application release.
- Apply production infrastructure changes only after approval.
- Migrate or configure production deliberately; avoid replacing existing resources blindly.
- Verify public endpoints, logs, backups, monitoring, and rollback.

**Exit criterion:** production has a tested operational and recovery procedure.

### Phase 5 — ongoing operations

- Review infrastructure plans and dependency updates regularly.
- Monitor costs, patch hosts, rotate secrets, and test backups.
- Document incidents and update the runbooks.
- Keep infrastructure changes separate from routine application releases.

## 13. Acceptance checklist

- [ ] Staging and production have separate configuration and Terraform state.
- [ ] Existing resources and costs were checked before provisioning.
- [ ] No secrets or state files are committed to Git.
- [ ] Network access follows least privilege.
- [ ] Ansible is idempotent and has separate inventories.
- [ ] Frontend and backend deployments are independently verifiable.
- [ ] Staging is validated before production.
- [ ] Production deployments have approval and rollback steps.
- [ ] Health checks and useful logs are available.
- [ ] Backups have a documented, tested restore procedure.
- [ ] Resource ownership between Terraform, Ansible, DNS, and CI/CD is clear.

## 14. Decisions still required

Before writing actual Terraform or Ansible configuration, confirm:

1. **Cloud provider and region:** reuse the current host/provider, or target a new environment?
2. **Hosting model:** separate staging/production hosts, or a lower-cost shared host initially?
3. **Frontend hosting:** serve Next.js on a managed platform or on infrastructure managed by Terraform?
4. **Data services:** where are PostgreSQL/Redis (or other databases/caches) hosted, and how will staging data be isolated?
5. **DNS/TLS ownership:** which provider manages DNS and certificates?
6. **Budget:** monthly ceiling and whether existing credits/free-tier resources must be used.
7. **Availability target:** acceptable downtime and recovery expectations.

**Next step:** confirm the frontend hostname and host inventory, then test the Ansible proxy on staging before production.
