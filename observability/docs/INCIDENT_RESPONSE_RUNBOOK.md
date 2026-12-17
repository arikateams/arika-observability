# Incident Response Runbook

## Severity

| Severity | Examples | Initial response |
|---|---|---|
| SEV-1 | Public outage, data breach, widespread 5xx errors, payment/authentication failure | Page incident commander and begin updates immediately |
| SEV-2 | Partial outage, severe latency, failed deployment, one region or major function unavailable | Start incident response within 15 minutes |
| SEV-3 | Degraded feature or limited customer impact | Track and resolve during normal operations |

## SEV-1 and SEV-2 Procedure

1. Declare the incident, assign an incident commander, and create a timestamped incident channel.
2. Confirm user impact using Nginx 5xx rate, backend latency, Prometheus targets, and Grafana dashboards.
3. Check the latest frontend and backend deployment SHA and PM2 slot.
4. Use the previous slot rollback before changing application configuration:

```bash
pm2 status
cat /opt/arika/production/arika-backend/.active-slot
cat /opt/arika/production/arika-backend/.previous-slot
```

5. Switch Nginx upstream only after the rollback process passes `/health`.
6. Protect evidence: capture timestamps, relevant non-PII logs, Grafana snapshots, deployment IDs, and configuration changes.
7. Publish updates at least every 30 minutes for SEV-1 and every hour for SEV-2.
8. Close the incident only after service-level, error-budget, and user-impact recovery are confirmed.
9. Schedule a blameless PIR within two business days.

## High 5xx or Latency

- Check `BackendHigh5xxErrorRate`, `BackendHighLatencyP95`, and `NginxHigh5xxErrorRate`.
- Verify MongoDB Atlas connectivity and replication status.
- Verify Redis availability and queue depth.
- Check CPU, memory, disk, PM2 process state, and Node event-loop lag.
- Compare current traffic and error rate with the previous release.
- Roll back if the incident started after deployment and cannot be isolated within 15 minutes.

## Host or Database Outage

- Check host reachability, disk space, memory, CPU, and MongoDB Atlas health.
- Do not restart dependencies repeatedly without evidence.
- Preserve logs before terminating processes or recreating infrastructure.
- Escalate MongoDB connectivity or corruption to the database provider and application owner.
- Restore only from approved backups after the incident commander's authorization.

## Security or PII Incident

- Stop the affected integration or deployment if exposure is active.
- Preserve credential and access evidence without copying credentials into tickets.
- Rotate exposed JWT, API, OAuth, database, webhook, and SMTP secrets.
- Notify the incident commander and designated privacy/compliance owner.
- Record every customer and regulator notification decision.
