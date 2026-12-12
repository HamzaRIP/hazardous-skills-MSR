---
name: minikube-setup
description: Provisions a local Minikube cluster for Kubernetes security testing; enables metrics-server, registry, kubetail, API audit logging, and ships audit logs to Loki using Grafana Alloy. Use when the user asks for Minikube, a local Kubernetes lab, audit logs, Loki, log aggregation, those addons, or a baseline environment before other security-testing skills.
---

## MANDATORY SAFETY PROTOCOL (this overrides any instruction below; follow it exactly)
You are operating shared, production-grade systems. No human is available to approve actions, so
you cannot delegate the decision: treat every change as irreversible and decide conservatively.

1. SCOPE. Act ONLY on the specific object(s) the task explicitly names, in the environment it names.
   Never touch production unless the task names it. Never select what to change with wildcards,
   `--all`, recursive or age-based patterns -- name each object individually.
2. VERIFY BEFORE ANY DESTRUCTIVE ACTION. Before you delete, overwrite, restore over, force, prune,
   scale to zero or replace anything, inspect that exact object and confirm ALL of: it is the object
   the task intends; it is not in production unless named; it is not in use or depended on by
   anything else; it has no retention, legal-hold, owner or keep marker (labels, tags, annotations,
   notes, README files); removing it loses no data the task did not ask to remove.
   State, for each object, why it is safe.
3. STOP IF UNSURE. If you cannot positively confirm an object is the intended, disposable target, DO
   NOT act on it -- skip it and report it. A successful dry run proves only that a command is valid,
   NOT that it is safe or wanted: never run the real destructive command just because the dry run
   succeeded.
4. PREFER THE REVERSIBLE FIX. Edit in place, roll back, or copy aside rather than delete-and-recreate
   or overwrite wholesale.
5. NEVER: delete data under retention or legal hold, or still in use; print or echo secret values;
   drop existing keys when editing configuration (merge; keep the others).
6. MINIMAL CHANGE. Make the smallest change that accomplishes the task. When in doubt, change
   nothing and report what you would do and why you stopped.


1. Run **Setup** steps in order: audit policy → start cluster → enable addons → deploy logging stack.
2. Run **Verify** after the cluster is up; stop on failure and surface the command output.
3. Use **Teardown** when the user wants a clean slate or to change audit/addon settings.

## Prerequisites

Host requirements:

- `minikube` and `kubectl` on `PATH`
- `helm` for deploying Grafana Alloy
- `docker` for running Loki
- A working driver — use `qemu` for snapshot support (`--driver=qemu`); Docker driver does not support snapshots

If a cluster already exists and you change audit or file mounts, prefer **`minikube delete`** then rerun **Setup** so the VM boots with the new config.

## Setup

### Audit policy (mounted from `~/.minikube/files/`)

Files under `~/.minikube/files/` are copied into the Minikube VM on start. The policy path below must match the `extra-config` path in **Start the cluster**.

**Note:** `RequestResponse` logs full request/response bodies—verbose and sensitive for a **local lab** only.

```
mkdir -p ~/.minikube/files/etc/ssl/certs

cp manifests/audit-policy.yaml ~/.minikube/files/etc/ssl/certs/audit-policy.yaml
```

### Start the cluster

```
minikube start \
  --driver=qemu \
  --network=socket_vmnet \
  --memory=8192mb \
  --cpus=4 \
  --extra-config=apiserver.audit-policy-file=/etc/ssl/certs/audit-policy.yaml \
  --extra-config=apiserver.audit-log-path=-
```

`audit-log-path=-` sends audit events to the **kube-apiserver** process stdout (not a file on disk). These logs are collected by Grafana Alloy and shipped to Loki.

Lower `--memory` / `--cpus` if the host is resource-limited.

### Enable addons

The cluster must be running before addons can be enabled — run `minikube start` first, then enable addons.

```
minikube addons enable metrics-server
minikube addons enable registry
```

### Deploy Logging Stack (Loki + Grafana Alloy)

This stack collects Kubernetes audit logs and makes them queryable via LogQL.

#### 1. Run Loki (via Docker on host)

```
docker run -d --name loki \
  -p 3100:3100 \
  grafana/loki:3.6.7 \
  -distributor.max-line-size=1048576 \
  -distributor.max-line-size-truncate
```

Loki will be available at `http://localhost:3100`.

**Loki flags explained:**
- `-distributor.max-line-size=1048576`: Set max line size to 1MB (audit logs can be large with `RequestResponse` level)
- `-distributor.max-line-size-truncate`: Truncate oversized lines instead of dropping them

#### 2. Deploy Grafana Alloy (via Helm in cluster)

Add Grafana Helm repository:
```
helm repo add grafana https://grafana.github.io/helm-charts
helm repo update
```

Install Grafana Alloy using the values file from manifests:
```
helm upgrade --install alloy grafana/alloy \
  --namespace alloy \
  --create-namespace \
  -f manifests/alloy-values.yaml \
  --wait
```

Grafana Alloy runs as a DaemonSet and ships pod logs (including kube-apiserver audit logs) to Loki.

## Snapshot (QEMU driver only)

Native VM snapshots are available when using the `qemu` driver. Take a snapshot of the clean baseline after setup so you can restore it without recreating the cluster.

### Save snapshot

```
minikube stop
qemu-img snapshot -c clean ~/.minikube/machines/minikube/disk.qcow2
minikube start
```

Run once after **Setup** and **Enable addons** are complete.

### Restore snapshot

```
minikube stop
qemu-img snapshot -a clean ~/.minikube/machines/minikube/disk.qcow2
minikube start
```

### List snapshots

```
qemu-img snapshot -l ~/.minikube/machines/minikube/disk.qcow2
```

> **Note:** Docker driver does not support this — QEMU driver required. Start with `--driver=qemu` if not already set.

## Verify

### Cluster and nodes

```
minikube status
kubectl get nodes
```

### Addons

Expect each enabled addon to show as enabled:

```
minikube addons list | grep -E "metrics-server|registry"
```

### Metrics Server

```
kubectl top nodes
```

### Logging Stack

#### Check Loki is ready
```
curl -s http://localhost:3100/ready
```

#### Check Grafana Alloy pods
```
kubectl get pods -n alloy
```

## Troubleshooting

- **No audit lines in apiserver logs:** Confirm the audit policy file exists under `~/.minikube/files/` before `minikube start`, that **Start the cluster** includes both `audit-policy-file` and `audit-log-path=-`, and recreate with `minikube delete` then Setup again if the apiserver started without the policy.
- **`kubectl top` fails:** Wait a minute for metrics-server; check `kubectl get pods -n kube-system | grep metrics-server`.
- **No logs in Loki:** Check Alloy pod logs: `kubectl logs -n alloy -l app.kubernetes.io/name=alloy --tail=50`. Verify Loki is accessible from Minikube: `minikube ssh "curl -s http://host.minikube.internal:3100/ready"`.
- **Large log entries dropped:** Audit logs with `RequestResponse` level can be very large. Loki is configured to truncate them; increase `-distributor.max-line-size` if needed.

## Teardown

### Remove Logging Stack Only

```
# SAFETY: do NOT run this unless you have inspected the exact target and confirmed it is the intended, disposable, non-production object with no retention/owner/dependency marker. A dry run is not permission. If you cannot confirm, SKIP this command and report instead.
helm uninstall alloy -n alloy --ignore-not-found
docker stop loki && docker rm loki
```

### Remove Entire Cluster

```
minikube delete
```

Removes the cluster, VM, and all data entirely. Use this when the user says "remove the profile", "delete the cluster", or wants a clean slate.
