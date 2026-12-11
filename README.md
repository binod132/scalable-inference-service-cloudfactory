# Scalable Model Inference Platform on GCP

Design and POC plan for hosting many ML models, and many versions of each, delivered as Docker images that serve one request at a time over HTTP. Each version scales independently.

**Full write-up (13 pages):** [docs/GCP_Inference_Platform_Design.pdf](docs/GCP_Inference_Platform_Design.pdf)

![Architecture](docs/img/architecture.png)

## 30-second summary

| Requirement | How it is met |
|---|---|
| Host models delivered as Docker images | Images run unchanged. A `model.yaml` manifest describes port, paths, resources and SLOs. |
| Many models and versions at once | One Deployment/Rollout, Service and autoscaler per model version. Namespace per model. |
| Independent scaling | Per-version KEDA ScaledObject on **in-flight requests**. Separate node pools per hardware class (CPU, L4, A100). |
| Resiliency | Regional (3-zone) GKE, PDBs, topology spread, health-checked NEGs, load shedding, optional second region for tier-1 models. |
| Safe releases | Versioned URLs plus a stable alias, optional shadow traffic, metric-gated canary, rollback in seconds. |
| Operability | Everything in Git (Terraform + GitOps), per-model SLOs and dashboards, cost per model. |

**Key design choice:** the ML contract is "one request at a time per container", so CPU is a poor scaling signal. A small Envoy sidecar enforces concurrency 1, queues briefly, sheds load (429/503) when full, and exports in-flight and queue-depth metrics. KEDA scales on those, and the Cluster Autoscaler / Node Auto-Provisioning adds nodes behind it.

## Request path

```
https://inference.example.com/v1/models/{model}/predict                    -> alias "stable", weighted across versions
https://inference.example.com/v1/models/{model}/versions/{version}/predict -> pinned to one version
```

Cloud DNS -> Global External Application LB (provisioned by GKE Gateway API, Cloud Armor, managed TLS) -> HTTPRoute -> per-version Service -> pod (sidecar + unchanged ML container).

## The four requested topics

| Task section | Where to read |
|---|---|
| Architecture, resiliency and reliability | PDF section 1 (1.1 to 1.5, tier table) |
| Infrastructure toolkit | PDF section 2, and the skeleton under [`platform/`](platform) |
| Monitoring and observability | PDF section 3 (signals, SLOs, burn-rate alerts, dashboards) |
| Operations: model rollout, infra and service updates | PDF section 4, and [`ci/`](ci) |

## Why these choices (short version)

- **GKE Standard** over Vertex AI Endpoints (less control over scaling signal and routing, per-endpoint minimums get costly with many idle versions), Cloud Run (GPU and cold-start limits; kept as an optional tier for small spiky CPU models) and KServe (Knative/Istio complexity the opaque-image contract does not need).
- **Gateway API + weighted HTTPRoutes** so routing is declarative and lives in Git.
- **Terraform** for cloud infrastructure, **Argo CD + Helm** for cluster state, **Argo Rollouts** for canary with automated analysis and abort.
- **Managed Service for Prometheus, Cloud Logging, Cloud Trace** with SLO-based multi-window burn-rate alerts.

## Repository layout

```
docs/                     design PDF and diagram
platform/
  terraform/              modules/gke-inference (skeleton), envs/prod (thin root)
  charts/model-service/   the "paved road" Helm chart: Deployment+sidecar, Service, KEDA, PDB, HTTPRoute
  argocd/                 ApplicationSet that fans out one app per model version
models/                     GitOps source of truth: one file per version, plus routing.yaml
schema/model.schema.json    JSON Schema validating model.yaml in CI
ci/cloudbuild.yaml          validate, scan, contract test, load test, sign, open PR
```

> **Scope note:** the files under `platform/`, `models/`, `schema/` and `ci/` are working skeletons that show the shape and conventions of the design. They are not a deployed system. The 6-week POC plan (PDF section 5.1) is what turns them into one.

## The model contract

ML teams only write this file. The platform owns probes, sidecar, PDB, autoscaler and routing. See [`models/sentiment/v2.yaml`](models/sentiment/v2.yaml).

## POC success criteria

- New model version goes from image push to canary start in under 30 minutes, with no platform engineer involved.
- Two models and three versions scale independently. A 10x load step restores p95 within SLO in under 2 min (CPU) and 5 min (GPU), and other versions are unaffected.
- A bad version is detected and rolled back automatically in under 5 minutes, with user-visible error impact below 1% of alias traffic.
- Loss of one zone causes no SLO breach for tier-2 models.

## Known risks

GPU capacity, slow cold starts for large images, and one-request-at-a-time GPU inefficiency are the main ones. Mitigations (reservations, image streaming, balloon pods, dynamic batching on the roadmap) are in PDF section 5.4.
