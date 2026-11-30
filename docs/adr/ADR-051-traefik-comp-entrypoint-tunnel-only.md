# ADR-051: Traefik's comp entrypoint is reachable only from the team-elwany tunnel

- **Status:** Accepted, 2026-11-30 (owner: "do the a and adr it")
- **Related:** ADR-044 (Traefik, tunnels as the sole entry), `kubernetes/infrastructure/traefik/values.yaml`
  (`ports.comp`, `extraObjects`), `kubernetes/apps/elwanycomp/*/ingress.yaml`, ElwanyComp README D18

## Context

ElwanyComp, production and staging, has its own Traefik entrypoint, `comp` (pod port 8447, Service port 8081).
The app's per-address rate limits key on `CF-Connecting-IP` (`ELWANYCOMP_CLIENT_IP_HEADER`). It can trust that
header only if every request reaching `comp` came through Cloudflare, where cloudflared sets it.

The values file already keeps `comp` off the LAN LoadBalancer for this reason. Inside the cluster nothing
guarded it, because the `traefik` namespace had no NetworkPolicy. On 2026-11-30 a spectator load test proved
the gap:

- A plain Job in another pod hit `10.42.3.102:8447` with a forged `CF-Connecting-IP` per thread (10.77.x.y).
- The app treated each thread as a separate visitor: 0 of about 87,900 requests were limited.
- Without the header, run 1 had all requests keyed as `unknown`, and 16,264 were limited.

Any pod in any namespace could therefore step around the per-address limits.

Checked the same day:

- **Cloudflare:** only one tunnel routes to `traefik.traefik.svc.cluster.local:8081`, `k3sTeamELwany` (id
  98ea5620…). Its four hostnames are competitions, comp-staff, comp-test and comp-test-staff. That tunnel runs
  in the `cloudflare-tunnel/cloudflared-elwany` pods (their logs show the same tunnel id). No other tunnel on
  the account points there.
- **The cluster:** only the `elwanycomp` and `elwanycomp-staging` Ingresses use the `comp` entrypoint, and
  `comp` is not `asDefault`.

## Decision

A NetworkPolicy `traefik/comp-tunnel-only`, shipped through the chart's `extraObjects`, selects the Traefik pods
with Ingress rules only:

1. Port **8447** (`comp`) is accepted only from pods labelled `app: cloudflared-elwany` in namespace
   `cloudflare-tunnel`.
2. Every other port Traefik serves stays open to **every source**, exactly as before: 8000 web, 8443 websecure,
   8444 lan, 8445 agents, 8446 trusted, 8080 ping/probes, 9100 metrics.

Egress is not touched.

## Consequences

- **Header trust holds:** no in-cluster pod other than the tunnel can reach `comp`, so `CF-Connecting-IP` there
  always comes from Cloudflare. README D18's trust argument is now true inside the cluster as well as on the
  LAN.
- **A port nobody lists is closed.** A selected pod refuses whatever no rule allows. Adding a Traefik
  entrypoint therefore means adding its port to rule 2, or it is silently closed. The values comment says so.
- **Moving the comp hostnames to another tunnel** needs that tunnel's pod label added to rule 1, or those
  hostnames return 502.
- **New tunnel pods start a few seconds late.** kube-router refuses a brand-new cloudflared-elwany pod until it
  has learned that pod's IP (see the netpol admission-lag note). cloudflared retries, so a new pod
  serves a few seconds later; the other replica keeps serving meanwhile.
- **In-cluster load tests** must go through the tunnel, or run from a pod given that label for the run.

## Not covered (siblings, open)

- `web` and `websecure` stay open to every pod. Apps on those entrypoints that trust `CF-Connecting-IP` for
  their own limits have the same in-cluster gap. `saas-gompha` staging and `saas-gompha-licensing` staging
  (`api.yaml`) claim that trust.
- Closing `web`/`websecure` the same way means listing every tunnel deployment plus the probes, and it is a
  separate decision.
