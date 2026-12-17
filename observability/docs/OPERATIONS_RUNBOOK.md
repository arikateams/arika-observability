# Arika Observability: Operations & Troubleshooting Runbook

## Service Level Objectives

- **Availability SLO:** 99.5% of HTTP requests served by Arika succeed over a rolling 30-day window.
- **Latency SLO:** 95% of backend requests complete within 2 seconds over a rolling 5-minute window.
- **Good event:** an HTTP response that is not a 5xx and has a request duration below 2 seconds.
- **Monthly error budget:** `0.5% × total 30-day requests`.

Prometheus exposes:

- `arika_service_availability_ratio_30d`
- `arika_error_budget_remaining_ratio_30d`

When `BackendErrorBudgetBurnFast` fires, pause feature releases and investigate availability symptoms. When `BackendErrorBudgetDepleted` fires, no additional product deployments occur until the error budget is approved or recoveries restore budget.

## Central Logs

Loki stores Nginx access logs collected by Promtail. Query the `Loki` datasource in Grafana:

```logql
{job="nginx-access", status!="200"}
```

Query parameters, authorization values, cookies, passwords, secrets, API keys, and client IP addresses are not written to the central access-log stream. Application logs containing PII must use the application's redaction helpers before Loki ingestion.

## Alert Delivery

Alertmanager currently accepts and groups alerts locally. Before production use,
configure a secret-managed Slack, PagerDuty, or email receiver in
`observability/alertmanager/alertmanager.yml` and do not commit webhook URLs,
service keys, or SMTP passwords.

This runbook provides actionable procedures for DevOps engineers operating the Prometheus, Grafana, and Alertmanager stack across development, staging, and production.

---

## 1. Quick Verification & Diagnostics

### End-to-End Health Check
Run the automated test suite from the platform repository root:
```bash
./observability/scripts/verify-observability.sh
```

### Checking Active Scrape Targets in Prometheus
Query the Prometheus targets API to see the state of all scrapers:
```bash
curl -s http://127.0.0.1:9090/api/v1/targets | jq '.data.activeTargets[] | {job: .labels.job, health: .health, lastScrape: .lastScrape}'
```
Expected output: all jobs (`arika-backend`, `arika-frontend`, `nginx-log-exporter`, `node-exporter`, `prometheus`) should report `"health": "up"`.

### Checking Nginx access-log metrics
Nginx writes access logs to `/var/log/nginx/access.log`; the log exporter exposes
request counts and response-time histograms at `http://127.0.0.1:4040/metrics`.
Useful Prometheus queries include:

```promql
sum by (method, status) (rate(nginx_http_response_count_total[5m]))
histogram_quantile(0.95, sum by (le) (rate(nginx_http_response_time_seconds_hist_bucket[5m])))
```

For systemd hosts, install the exporter binary at
`/usr/local/bin/prometheus-nginxlog-exporter`, copy
`nginx/nginxlog-exporter.native.hcl` to
`/etc/prometheus-nginxlog-exporter.hcl`, and ensure the `prometheus` user can
read `/var/log/nginx/access.log` before enabling
`systemd/prometheus-nginxlog-exporter.service`.

---

## 2. Testing & Simulating Alerts

### Synthetic Alert Test
Fire a temporary mock alert directly to Alertmanager:

```bash
curl -XPOST http://127.0.0.1:9093/api/v1/alerts -H "Content-Type: application/json" -d '[
  {
    "labels": {
      "alertname": "TestDevOpsAlert",
      "severity": "warning",
      "job": "arika-backend",
      "instance": "manual-test"
    },
    "annotations": {
      "summary": "This is a manual DevOps test alert",
      "description": "Verifying Alertmanager receiver delivery pipelines."
    }
  }
]'
```

Verify in Alertmanager UI: [http://localhost:9093/#/alerts](http://localhost:9093/#/alerts)
The default receiver is intentionally unconfigured, so alerts are visible in
Alertmanager but are not delivered to an external channel until a receiver is configured.

---

## 3. Configuring Alert Notifications

To send alerts to your team's channels, configure a receiver and route in
`observability/alertmanager/alertmanager.yml`. Do not put webhook credentials in Git.

### Option A: Slack Incoming Webhook
```yaml
receivers:
  - name: critical-receiver
    slack_configs:
      - api_url: 'https://hooks.slack.com/services/YOUR/SLACK/WEBHOOK'
        channel: '#arika-alerts-prod'
        send_resolved: true
        title: '{{ .GroupLabels.alertname }} ({{ .CommonLabels.severity | toUpper }})'
        text: >-
          *Description:* {{ .CommonAnnotations.description }}
          *Summary:* {{ .CommonAnnotations.summary }}
```

### Option B: Discord Webhook
Discord accepts Slack-compatible webhooks by appending `/slack` to the Discord webhook URL:
```yaml
receivers:
  - name: critical-receiver
    slack_configs:
      - api_url: 'https://discord.com/api/webhooks/YOUR_ID/YOUR_TOKEN/slack'
        send_resolved: true
```

### Option C: Email via Resend SMTP
Since the backend already uses Resend, you can route critical alerts via SMTP:
```yaml
global:
  smtp_smarthost: 'smtp.resend.com:587'
  smtp_from: 'alerts@arika.com.ng'
  smtp_auth_username: 'resend'
  smtp_auth_password: 'your_resend_api_key'
  smtp_require_tls: true

receivers:
  - name: critical-receiver
    email_configs:
      - to: 'devops@arika.com.ng'
        send_resolved: true
```

After modifying the configuration, reload Alertmanager without stopping containers:
```bash
docker compose exec alertmanager kill -HUP 1
```

---

## 4. Instrumenting New Custom Metrics

### Adding a Custom Metric in NestJS (`arika-be`)
1. In your service or controller, inject a metric:
```typescript
import { InjectMetric } from '@willsoto/nestjs-prometheus';
import { Counter } from 'prom-client';

@Injectable()
export class OrderService {
  constructor(
    @InjectMetric('orders_created_total')
    private readonly ordersCounter: Counter<string>,
  ) {}

  createOrder(...) {
    // Business logic
    this.ordersCounter.inc({ status: 'success', plan: 'standard' });
  }
}
```
2. Register the provider in `src/metrics/metrics.module.ts`:
```typescript
makeCounterProvider({
  name: 'orders_created_total',
  help: 'Total orders placed on the platform',
  labelNames: ['status', 'plan'],
})
```

### Adding a Custom Metric in Next.js (`arika-fe`)
In `arika-fe/lib/metrics.ts`:
```typescript
export const signupStepCounter = new Counter({
  name: 'arika_fe_signup_step_completed_total',
  help: 'Count of completed registration wizard steps',
  labelNames: ['step_name'],
  registers: [registry],
});
```

---

## 5. Backups & Data Retention

### Prometheus TSDB Retention
By default, Prometheus is set to retain 15 days of metric history (`--storage.tsdb.retention.time=15d`). To adjust retention:
In `docker-compose.yml`, modify:
```yaml
command:
  - --config.file=/etc/prometheus/prometheus.yml
  - --storage.tsdb.path=/prometheus
  - --storage.tsdb.retention.time=30d
```

### Taking a Snapshot Backup of Prometheus TSDB
1. Enable admin API (already supported) and trigger a snapshot:
```bash
curl -XPOST http://127.0.0.1:9090/api/v1/admin/tsdb/snapshot
```
2. The snapshot will be stored under `/prometheus/snapshots/` in the `prometheus_data` volume.

---

## 6. Production Ingress & TLS (Nginx)

When hosting Grafana on `monitoring.arika.com.ng`, configure an Nginx virtual host with Let's Encrypt:

```nginx
server {
    listen 80;
    server_name monitoring.arika.com.ng;
    return 301 https://$host$request_uri;
}

server {
    listen 443 ssl http2;
    server_name monitoring.arika.com.ng;

    ssl_certificate /etc/letsencrypt/live/monitoring.arika.com.ng/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/monitoring.arika.com.ng/privkey.pem;

    location / {
        proxy_pass http://127.0.0.1:3005;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }
}
```
