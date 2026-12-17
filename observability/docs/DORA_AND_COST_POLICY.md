# DORA and Cost Policy

## DORA Metrics

Run DORA extraction after GitHub Actions deployment history is available:

```bash
./scripts/track-dora.sh arikateams/arika-be main dora-backend.json
./scripts/track-dora.sh arikateams/arika-fe main dora-frontend.json
```

Track these metrics monthly:

| Metric | Target | Definition |
|---|---|---|
| Deployment frequency | Multiple per week | Successful deployment workflow runs |
| Lead time for changes | Decreasing trend | Commit/pr merge through successful deployment |
| Change failure rate | Decreasing trend | Failed deployments divided by completed deployments |
| Mean time to recovery | Decreasing trend | Failure detection through next successful recovery |

The initial script provides transparent workflow timestamps and should be replaced or supplemented with PR merge and deployment-approval event data for stronger lead-time accuracy.

## Cost Controls

- Tag every EC2, Elastic IP, volume, and monitoring resource with `Project`, `Environment`, `CostCenter`, and `Owner`.
- Use AWS Budgets alerts at 80% and 100% of the monthly spend threshold.
- Review stopped instances and unattached Elastic IPs weekly.
- Right-size EC2 instances using CPU, memory, and disk utilization from Grafana.
- Stop non-production instances outside approved operating hours.
- Delete old deployment directories and application logs according to retention policy.
- Review MongoDB Atlas and data-transfer spend monthly.

Use the read-only review script:

```bash
./scripts/aws-cost-review.sh us-east-1
```
