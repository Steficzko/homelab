# Architecture Decision Records

Every non-trivial decision in this cluster is written down here — *what* was
decided, *why*, what was rejected, and what it cost. I keep them current: when a
decision is superseded or an assumption breaks, the ADR gets amended rather than
quietly overwritten. The ones I got wrong are still here on purpose.

> Numbering skips **ADR-018** — it was folded into [ADR-011](ADR-011-application-logical-backups-and-offsite-replication.md).

## Start here (if you only read five)

- **[ADR-030](ADR-030-dedicated-worker-nodes-topology-split.md) + [its amendment](ADR-030-amendment-16gib-workers.md)** — dedicated worker tier instead of a per-node RAM upgrade. The amendment is the one to read: I planned for 32 GB workers, the hardware was 16 GB, so I amended my own decision and documented exactly what that invalidated.
- **[ADR-011](ADR-011-application-logical-backups-and-offsite-replication.md)** — the backup & off-site replication strategy (block + logical layers).
- **[ADR-005](ADR-005-multi-site-dr-architecture.md)** — multi-site DR, active-passive replication to Greece (drilled, ~0 s cutover).
- **[ADR-021](ADR-021-cluster-memory-management-via-pod-placement.md)** — managing memory with pod placement instead of buying hardware (and honestly noting where ADR-030 later superseded it).
- **[ADR-001](ADR-001-gitops-toolchain.md)** — the GitOps toolchain the whole repo rests on.

## Foundations
| ADR | Decision | Status |
|---|---|---|
| [001](ADR-001-gitops-toolchain.md) | GitOps toolchain | Accepted |
| [002](ADR-002-infrastructure-split.md) | Infrastructure split (K3s / Unraid / ML machine) | Accepted |
| [003](ADR-003-networking.md) | Cluster networking stack | Accepted (ingress part **superseded** by 044) |
| [004](ADR-004-internal-dns.md) | Internal DNS: AdGuard over Pi-hole | **Superseded** (deployed, removed 2026-07-11) |
| [006](ADR-006-dev-environment.md) | Dev environment: Debian VM on Unraid + Syncthing | Accepted |
| [036](ADR-036-bootstrap-components-under-gitops.md) | ArgoCD and Longhorn manage themselves (pinned base, no prune) | Proposed |

## Networking & security
| ADR | Decision | Status |
|---|---|---|
| [044](ADR-044-traefik-replaces-ingress-nginx.md) | Traefik replaces ingress-nginx; ClusterIP only, tunnels are the sole entry | Accepted |
| [044-amend](ADR-044-amendment-2026-10-22-lan-path-immich.md) | A LAN path for Immich only (VIP `.210`, Traefik `lan` entrypoint) | Draft |
| [051](ADR-051-traefik-comp-entrypoint-tunnel-only.md) | Traefik `comp` entrypoint reachable only from the team-elwany tunnel (NetworkPolicy) | Accepted |
| [053](ADR-053-xenagos-guide-pages-on-k3s.md) | Xenagos guide pages run on k3s, deployed from git (live, green staging, Greece copy) | Accepted |
| [039](ADR-039-network-segmentation-opnsense-vlans.md) | Network segmentation: OPNsense, managed switch, VLANs | Draft (replanned, to be superseded) |
| [040](ADR-040-cluster-dns-independent-of-host-dns.md) | Cluster DNS no longer inherits the nodes' resolv.conf | Draft (running since 2026-09-16) |
| [043](ADR-043-edge-router-beelink-to-flint.md) | Edge router: Beelink interim, Flint 2 as the permanent edge | Draft |
| [045](ADR-045-managed-25g-switch-keeplink.md) | Managed 2.5 GbE switch (KeepLink) as the rack core | Draft |
| [010](ADR-010-cloudflare-zero-trust.md) | Cloudflare Zero Trust: wildcard deny + per-app carve-outs | Accepted |
| [010-amend](ADR-010-amendment-cross-tenant-wpadmin.md) | Cross-tenant CF Access on studioconcreteluka `/wp-admin` | Proposed |
| [025](ADR-025-wordpress-security-model.md) | WordPress security: Tunnel + ZT, not obscurity | Accepted |
| [027](ADR-027-cloudflare-api-credential-model.md) | Scoped, single-purpose Cloudflare API tokens per consumer | Accepted |
| [029](ADR-029-deploy-paperless-n8n-before-zero-trust.md) | Deploy paperless/n8n before ZT: acceptable risk window | Accepted |

## Storage
| ADR | Decision | Status |
|---|---|---|
| [017](ADR-017-shared-nfs-media-library-multi-app.md) | Shared NFS media library, read-only per-app filtering | Accepted |
| [019](ADR-019-storage-evolution.md) | Storage evolution: Longhorn now, Ceph + TrueNAS long-term | Accepted (phases 2-3 pending) |
| [022](ADR-022-unraid-shared-service-layer.md) | Unraid as intentional shared service layer (DNS/NFS/backup) | Accepted |
| [023](ADR-023-nfs-pv-capacity-labels.md) | NFS PV capacity labels are documentation, not enforcement | Accepted |
| [024](ADR-024-pvc-lifecycle-size-once.md) | PVC lifecycle: size once with headroom, treat as immutable | Accepted |
| [041](ADR-041-longhorn-hdd-secondary-tier.md) | Longhorn HDD tier for secondary data; databases stay on SSD | Draft (decided, not built) |
| [042](ADR-042-registry-pull-through-cache.md) | Registry pull-through cache for the cluster | Parked |

## Immich & media
| ADR | Decision | Status |
|---|---|---|
| [008](ADR-008-multi-instance-immich.md) | Multiple Immich instances, per-instance Access policies | Accepted |
| [016](ADR-016-immich-postgres-filtered-restore.md) | Immich Postgres migration: filtered `pg_restore` | Accepted (shipped) |
| [020](ADR-020-shared-postgres-multi-immich.md) | Shared PostgreSQL pod for all four Immich instances | Accepted |

## AI / ML
| ADR | Decision | Status |
|---|---|---|
| [007](ADR-007-proxmox-ml-node-architecture.md) | Proxmox ML node: GPU inference + CPU transcription split | Accepted |
| [007-amend](ADR-007-amendment-ml-share-to-martunia-over-tailscale.md) | Sharing the ML boxes to martunia over Tailscale | Draft |
| [009](ADR-009-litellm-inference-gateway.md) | LiteLLM as unified inference gateway with tiered fallback | Accepted |
| [014](ADR-014-litellm-resilience-gpu-fallback.md) | LiteLLM resilience: circuit-breaker cooldown + GPU fallback | Accepted (decision 2 withdrawn) |
| [015](ADR-015-open-webui-embedding-engine-builtin.md) | Open WebUI embedding engine: switch to built-in | Accepted |
| [028](ADR-028-whisper-stt-litellm-routing.md) | Whisper STT routing via LiteLLM | Draft (unstable) |
| [033](ADR-033-dental-voice-stt-placement-and-engine.md) | Dental voice STT on RYZEN-ML, transformers engine | Accepted (**violated in prod**) |

## Applications
| ADR | Decision | Status |
|---|---|---|
| [026](ADR-026-bjj-gym-database-architecture.md) | BJJ gym management: PostgreSQL + n8n + nginx proxy | Accepted |
| [013](ADR-013-paperless-drali-isolated-exam-instance.md) | Isolated Paperless-ngx for a client's exam KB | Decommissioned |
| [037](ADR-037-paperless-multiuser-with-llm-enrichment.md) | Paperless-ngx: multi-user store with LLM metadata enrichment | Draft (not deployed) |
| [038](ADR-038-second-brain-files-first.md) | Second brain: a Markdown folder is the store, everything else disposable | Draft (phase A deployed) |

## Backups & disaster recovery
| ADR | Decision | Status |
|---|---|---|
| [005](ADR-005-multi-site-dr-architecture.md) | Multi-site DR: active-passive cluster replication | Implemented (amended form) |
| [011](ADR-011-application-logical-backups-and-offsite-replication.md) | Backup & off-site replication (block + logical) | Accepted |
| [012](ADR-012-greece-warm-standby-docker-stack.md) | Greece warm standby as a Docker/Portainer stack | Accepted |
| [012-amend](ADR-012-amendment-drop-app-teamelwany-from-dr.md) | Drop `app.teamelwany.com` from the Greece standby | Proposed |
| [031](ADR-031-gompha-dental-greece-warm-standby.md) | Gompha Greece warm standby with in-region decryption key | Accepted |
| [032](ADR-032-backup-deadmans-switch-monitoring.md) | Backup verification by dead-man's switch, not exit code | Accepted (extended) |

## Topology & resource management
| ADR | Decision | Status |
|---|---|---|
| [021](ADR-021-cluster-memory-management-via-pod-placement.md) | Memory management via pod placement, not hardware | Accepted (partially superseded by 030) |
| [030](ADR-030-dedicated-worker-nodes-topology-split.md) | Dedicated worker nodes: topology split, not RAM upgrade | Accepted (enacted) |
| [030-amend](ADR-030-amendment-16gib-workers.md) | 16 GiB workers, tier-A → preferred, rebalance enacted; 2026-10-02 update: W1 → 32 GiB, worker preference widened | Accepted |
| [035](ADR-035-scheduling-by-requests-not-taints.md) | Placement governed by requests + affinity, not taints | Proposed |
| [046](ADR-046-portable-cage-two-leg-unraid.md) | Portable homelab cage: fixed inside, adaptive access leg | Draft |

## Observability
| ADR | Decision | Status |
|---|---|---|
| [034](ADR-034-unraid-syslog-to-loki.md) | Unraid + LXC syslog shipped to Loki via promtail | Accepted |
