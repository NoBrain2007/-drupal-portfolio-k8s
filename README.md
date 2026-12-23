# Drupal Portfolio on Kubernetes

My personal portfolio site (Drupal 11, PostgreSQL 16) packaged as a container and
run on Kubernetes with **horizontal autoscaling**, verified with a load test.

Built locally on a k3d cluster first; AWS EKS deployment is next on the roadmap.

## Architecture

```mermaid
flowchart LR
    U[Browser / k6 load test] --> I[Traefik Ingress<br/>localhost:8081]
    I --> S[Service: portfolio]
    S --> P1[Drupal pod]
    S --> P2[Drupal pod]
    S --> Pn[... up to 8 pods]
    H[HorizontalPodAutoscaler<br/>2-8 pods @ 50% CPU] -. scales .-> S
    M[metrics-server] -. CPU usage .-> H
    P1 --> DB[(PostgreSQL 16<br/>StatefulSet + volume)]
    P2 --> DB
    Pn --> DB
    K[Secret: DB password, hash salt] -.-> P1
    K -.-> DB
```

## Tech stack

| Layer | Tool |
|---|---|
| CMS | Drupal 11, PHP 8.4, Apache |
| Database | PostgreSQL 16 (StatefulSet with persistent volume) |
| Container | Docker (official `drupal:11-php8.4-apache` base) |
| Kubernetes | k3d / k3s: 1 control-plane + 2 worker nodes |
| Ingress | Traefik |
| Autoscaling | HorizontalPodAutoscaler + metrics-server |
| Load testing | k6 (runs as a pod inside the cluster) |
| Local development | DDEV |

## Load test results

20 virtual users hitting the homepage for 3 minutes (`loadtest/k6.js`):

| Metric | Result |
|---|---|
| Total requests | 28,100 |
| Throughput | ~147 req/s |
| Failed requests | **0%** |
| Median response | 115 ms |
| p95 response | 245 ms |
| Scale-out | **2 → 4 → 8 pods in ~30 s** |
| Scale-in | back to 2 pods ~5 min after load stopped |

Autoscaler during the test (`kubectl get hpa -w`, trimmed):

```
TARGETS          REPLICAS   AGE
cpu: 1%/50%      2          4m9s
cpu: 1219%/50%   2          5m1s
cpu: 2404%/50%   4          5m18s
cpu: 1175%/50%   8          5m33s
cpu: 631%/50%    8          6m6s
cpu: 1%/50%      8          8m47s
```

## Repository layout

```
Dockerfile          production image: code + composer deps baked in, no database
.dockerignore       keeps vendor/, core, contrib, DDEV files out of the build
k8s/postgres.yaml   PostgreSQL StatefulSet + Service
k8s/drupal.yaml     Drupal Deployment + Service + Ingress
k8s/hpa.yaml        HorizontalPodAutoscaler (2-8 pods, 50% CPU)
loadtest/k6.js      k6 load test
K8S-RUNBOOK.txt     day-to-day start / rebuild / troubleshooting steps
config/sync/        Drupal configuration (exported)
web/                Drupal docroot, custom theme in web/themes/custom/portfolio
```

## Design decisions

- **Twelve-factor configuration.** `settings.php` reads the database credentials and
  hash salt from environment variables only when `DB_HOST` is set, so the same file
  works in DDEV and in Kubernetes. Secrets live in a Kubernetes Secret, never in git.
- **Immutable image.** Code and Composer dependencies are baked into the image; every
  pod is identical, which is what makes horizontal scaling safe.
- **Stateless web tier, stateful database.** Drupal pods can be added or removed
  freely; only PostgreSQL keeps data on a persistent volume.

## Problems solved along the way

- **Pods never became Ready.** Apache logs showed the readiness probe getting
  `400`: the kubelet calls the pod by IP, and Drupal's `trusted_host_patterns`
  rejected it. Fixed by sending `Host: localhost` in the probe.
- **Corrupted database dump.** DDEV printed its startup messages into the
  `pg_dump` output. Caught by `psql -v ON_ERROR_STOP=1` before anything was
  imported; re-exported with DDEV already running.
- **More pods is not more capacity.** At 8 pods the cluster was still at ~600% CPU,
  because all pods share one laptop's 12 cores. Pod autoscaling needs node
  autoscaling behind it, which is planned for EKS.

## Run it locally

Requires Docker Desktop, k3d, kubectl and DDEV. Full steps in
[`K8S-RUNBOOK.txt`](K8S-RUNBOOK.txt); short version:

```bash
docker build -t portfolio:0.2 .
k3d cluster create portfolio --agents 2 -p "8081:80@loadbalancer"
k3d image import portfolio:0.2 -c portfolio
kubectl create secret generic portfolio-secrets \
  --from-literal=DB_PASSWORD="$(openssl rand -hex 16)" \
  --from-literal=HASH_SALT="$(openssl rand -hex 32)"
kubectl apply -f k8s/postgres.yaml
# import the database (runbook step 2.6), then:
kubectl apply -f k8s/drupal.yaml -f k8s/hpa.yaml
```

Site: http://localhost:8081

## Roadmap

- [x] Containerize Drupal
- [x] Local Kubernetes cluster (k3d)
- [x] PostgreSQL StatefulSet + Drupal Deployment + Ingress
- [x] Horizontal Pod Autoscaler, verified with k6
- [ ] Shared file storage for uploads (S3)
- [ ] Helm chart
- [ ] AWS EKS with Terraform (RDS, ECR, cluster autoscaling)
- [ ] CI/CD with GitHub Actions
- [ ] Monitoring with Prometheus + Grafana
