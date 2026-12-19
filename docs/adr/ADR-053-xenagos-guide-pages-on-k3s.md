# ADR-053: Xenagos guide pages run on k3s, deployed from git

- Status: Accepted (live 2026-12-18 03:18 Prague)
- Owner order: everything on k3s, deployed from Argo-synced git
- Related: xenagos.vip ADR-0015 (app side), Plane APPS-57..65

## Context

*.xenagos.vip (the xenagos.vip `praga` app: guide pages, guest room finder) ran outside the cluster,
deployed by hand copies. Code on disk matched no git commit, and a chaos test wrote to live guide state. Real groups use it daily until mid-January 2027.

## Decision

Everything runs in namespace `xenagos`, Argo app `xenagos`, path `kubernetes/apps/xenagos`.

| Piece | What |
|---|---|
| `praga-guides` Deployment | 1 replica, `python3 -m praga.serve --dir /data/guides`, PVC `praga-data` (Longhorn, daily backup label). initContainer `refresh-pages` re-bakes page JS on every rollout. HTTP probes on `/` with a guide Host header. |
| `praga-site` Deployment | 2 replicas, static xenagos.vip + www (`--site /app/site`, noindex, no Access). |
| `cloudflared-xenagos` | Same locally-managed tunnel `d02e5755` as before; named hosts only, no wildcard (ConfigMap). 2 replicas spread across nodes (DoNotSchedule). |
| `praga-backup` CronJob | Every 20 min: tar guides/ trips/ inbox/ → age → MinIO `app-backups/praga-guides/slot-HHMM` (24 h ring) + `day-<Mon>` (7 d); size-verified; purges `*.before-reset-*` older than 30 d. |
| `praga-notify` CronJob | Every 5 min: `_notify.jsonl` → owner Telegram, prefixed 🛎. Renames to `.sending` **under `flock _notify.jsonl.lock`** (the server appends under the same lock). Keeps unsent lines on failure. |
| `xenagos-alerts` PrometheusRule | Server down, tunnel down, backup > 45 min, notify failing 30 min, PVC < 20 % free, rollout stuck 10 min, Cloudflare ranges stale; plus Loki rule `XenagosSaveFailing` (see Operations) → Alertmanager → Telegram. Outside check: `xenagos-probe` container on Greece Unraid polls a guide host and the apex every 60 s, Telegram after 3 misses (not in git: Greece is not Argo-managed). |
| NetworkPolicies | praga-guides/site reachable only from cloudflared-xenagos; egress only DNS + Cloudflare (Turnstile) / Telegram / MinIO 192.168.1.100:9100 per pod role. |
| Secrets (SOPS, applied server-side by hand) | `praga-turnstile`, `cloudflared-xenagos-creds`, `praga-backup`, `praga-telegram` (alerts bot), `praga-telegram-guides` (guide bot, GUIDE-17; not mounted until that ships), `ghcr-pull`. |

Image `ghcr.io/steficzko/praga-guides:sha-<commit>@sha256:<digest>` is built by xenagos.vip CI on
GitHub-hosted runners (tests first, node + age installed) on every push to main.

## Operations

**Rollout (zero downtime).** Merge in xenagos.vip → CI pushes the image → bump the digest in the five
manifests that pin it (deployment, site, backup-cronjob, notify-cronjob, cf-ranges-check) → PR + merge in homelab → Argo
syncs. Strategy RollingUpdate maxSurge 1 / maxUnavailable 0 with required same-node podAffinity (RWO PVC).
The overlap is safe because every writer in the app takes a per-file `flock` (xenagos.vip #35). Verified
18 Dec: restart under 0.2 s polling from Greece, 207 OK / 0 failed.

**Adding a guide (order matters; serve.py only checks the Access header is present).**
1. Cloudflare Access app `<g>.xenagos.vip/app`, guide e-mail + owner's two, session 2160 h.
2. Hostname in `cloudflared.yaml` ConfigMap (git), then `cloudflared tunnel route dns d02e5755… <g>.xenagos.vip`.
3. Restart `cloudflared-xenagos` (ConfigMap has no checksum annotation).
4. Folder last: `mkdir /data/guides/<g>`; `--refresh` writes sw.js, icons and manifest.

**Building a trip from a new list** (in the pod, from `/app`):
`python3 -m praga.page /data/trips/<g>-<trip>.json <list files…> --outdir /data/guides`.
Exit 2 = refused because saved ticks or payments would be orphaned; `--force` overrides deliberately.
PDF lists need `pdftotext` (poppler-utils, in the image).

**Restore.** `AGE_KEY=<backup key> scripts/xenagos-restore.sh --ns xenagos|xenagos-green --from prague|greece [--slot …]`.
Scaling to 0 alone does not hold: Argo selfHeal brings the replica back mid-copy. The script pauses the Argo app
(`argocd.argoproj.io/skip-reconcile`), scales to 0, copies through a helper pod that mounts the PVC, unpacks into a staging dir and swaps
it in only when the unpack is complete (a failed unpack leaves the live data untouched), keeps the old data as
`/data/pre-restore-<time>/`, scales back and always un-pauses on exit. Drill 18 Dec on green from the
Greece copy: 76 s end to end, about 60 s without server, Argo stayed paused. Earlier the same day: Prague slot and
Greece slot both equal the live PVC except files changed after them.

**Off-site copy.** `backup-replication/minio-replication` mirrors the whole `app-backups` bucket, including
`praga-guides/`, to Greece MinIO every hour. Checked 18 Dec: all 72 objects present in Greece, same names and
sizes; newest arrived about 5 min after upload. Restore from the Greece copy: 161/161 files, data byte-identical.

**Green (staging).** Namespace `xenagos-green`, Argo app `xenagos-green`, path `kubernetes/apps/xenagos-green`.
Same server with `PRAGA_GREEN=1`: host `<guide>-green.xenagos.vip` (today only `stefanos-green`), a green bar on
every page. Own tunnel `4493becb`, so green never restarts the live connectors. The whole host is behind
Cloudflare Access (owner only), which is why green may use Turnstile's published test keys.
Runs `ghcr.io/steficzko/praga-guides:main` on purpose (not digest-pinned): `green-updater` (every 5 min)
deletes the pod when `:main` moves; deleting the pod, not patching the Deployment, keeps Argo selfHeal out of it.
Data is a throwaway copy of live (`scripts/xenagos-green-refresh.sh`, reads live only); no backup label, no
notify, no alerts. Flow: merge → green within 5 min → owner checks → digest bump to live as above.
Tests and load runs go to green, never to live.

**Alerts beyond pod/cronjob/disk.** `XenagosSaveFailing` (Loki: any save or guest send answering 5xx for 5 min),
`XenagosRolloutStuck` (replicas ≠ available for 10 min, e.g. refresh-pages failing while the old pod serves),
`XenagosCloudflareRangesStale` (hourly `cf-ranges-check` compares the NetworkPolicy with cloudflare.com/ips-v4;
Turnstile is fail-closed, so stale ranges would break guest look-ups silently). All critical → Telegram.
Not yet drilled: losing a node (only restarts were); backup and notify jobs follow the server pod's node.

**Rollback.** Revert the homelab image-bump PR (previous digest). Data rollback = restore above.

**Who deploys, and when** (owner, 19 Dec):
- The homelab side is the only one that applies changes to the cluster and decides whether a build goes live.
  The app side ships pull requests and asks the homelab side whenever it is in doubt about infrastructure.
- Before every live bump, the homelab side double-checks safety: the diff, the tests, the green run, a fresh
  backup, and the rollback.
- Changes a guide would see reach live only at night, 22:00–07:00 Prague.
- **HOTFIX:** when guides are blocked or data is at risk, a pull request marked HOTFIX with passing tests goes live
  at once, any hour, after the homelab side's check and without waiting for the owner's look at green. The owner
  is told afterwards.

## Consequences

- Each deploy is a homelab PR; no hand edits on the PVC except trip builds and resets, done in the pod.
- Single replica stays: the file state model does not scale out, only overlaps during rollout.
- Tested 18 Dec (stress, chaos, offline, 2–3 users × phones): all nine findings fixed and re-tested.
