# Privacy and Data Retention Policy

## Data Classes

- **Public:** marketing content and public status pages.
- **Internal:** deployment identifiers, system health, aggregate metrics.
- **Confidential:** account metadata, business configuration, integration identifiers.
- **Restricted:** passwords, authentication secrets, access tokens, OAuth data, PII, and payment-adjacent data.

## PII Handling

- Do not log raw IP addresses, email addresses, phone numbers, passwords, authorization headers, cookies, refresh tokens, or API keys.
- Mask or hash identifiers before centralized analysis.
- Require allowlisted fields for application audit logs.
- Access logs must not include request bodies or raw authorization headers.
- Apply a PII data-handling review before adding a new log field or external integration.

## Encryption

- Encrypt MongoDB Atlas data in transit and at rest using provider-managed controls.
- Use TLS for public frontend, API, monitoring, and database connections.
- Encrypt integration secrets at rest in application storage and protect encryption keys separately.
- Never commit private keys, `.env` files, Terraform state, or secret values to Git.

## Retention

| System | Default retention | Deletion owner |
|---|---|---|
| Nginx access logs | 30 days | Platform operator |
| Loki logs | 30 days | Platform operator |
| Prometheus metrics | 15 days locally | Platform operator |
| Incident evidence | 1 year unless legal hold applies | Incident commander |
| Post-incident reviews | 3 years | Operations owner |
| Application database | Business-defined by data category | Data owner |

## Subject Access and Deletion

- Route requests through the designated privacy/compliance owner.
- Verify identity before retrieval or deletion.
- Delete application data according to legal, contractual, and operational retention rules.
- Audit all export and deletion requests.
- Backups must retain access controls and delete data according to the approved lifecycle.

## Compliance

The project should map each data flow to applicable obligations such as NDPR/NDPA and GDPR. This repository does not itself establish legal compliance; a qualified privacy/compliance owner must approve the final policy and transfer/export process.
