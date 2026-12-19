#!/bin/bash
# Restore the xenagos guide data from an encrypted backup slot. Drilled on xenagos-green first.
#   AGE_KEY=/path/to/age.key scripts/xenagos-restore.sh [--ns xenagos|xenagos-green] [--from prague|greece] [--slot slot-HHMM.tar.age] [--yes]
# Argo selfHeal would bring the server back mid-copy, so the Argo app is paused (skip-reconcile) for the
# copy and always un-paused on exit. The old data is kept on the PVC as /data/pre-restore-<time>/.
set -euo pipefail
NS=xenagos-green; FROM=prague; SLOT=""; YES=""
while [ $# -gt 0 ]; do case $1 in --ns) NS=$2; shift;; --from) FROM=$2; shift;; --slot) SLOT=$2; shift;; --yes) YES=1;; *) echo "unknown $1"; exit 2;; esac; shift; done
[ -r "${AGE_KEY:-}" ] || { echo "set AGE_KEY to the backup private key file"; exit 2; }
case $NS in xenagos|xenagos-green) ;; *) echo "--ns xenagos or xenagos-green"; exit 2;; esac
APP=$NS; W=$(mktemp -d); umask 077
POD=""; trap 'rm -rf "$W"; [ -n "$POD" ] && kubectl -n $NS delete pod $POD --wait=false >/dev/null 2>&1; kubectl -n $NS scale deploy/praga-guides --replicas=1 >/dev/null; kubectl -n argocd annotate app $APP argocd.argoproj.io/skip-reconcile- >/dev/null 2>&1 || true' EXIT

sec() { kubectl -n "$1" get secret "$2" -o jsonpath="{.data.$3}" | base64 -d; }
if [ "$FROM" = greece ]; then EP=http://100.85.129.88:9100; RG=greece; AK=$(sec backup minio-replication-secret DST_ACCESS_KEY); SK=$(sec backup minio-replication-secret DST_SECRET_KEY)
else EP=$(sec xenagos praga-backup S3_ENDPOINT); RG=us-east-1; AK=$(sec xenagos praga-backup S3_KEY); SK=$(sec xenagos praga-backup S3_SECRET); fi
s3() { printf 'user = "%s:%s"\n' "$AK" "$SK" | curl -sf -m 120 -K - --aws-sigv4 "aws:amz:$RG:s3" "$@"; }
if [ -z "$SLOT" ]; then
  SLOT=$(s3 "$EP/app-backups?list-type=2&prefix=praga-guides/&max-keys=1000" | python3 -c '
import re,sys; x=sys.stdin.read(); k=re.findall(r"<Key>praga-guides/(.*?)</Key>.*?<LastModified>(.*?)</LastModified>",x,re.S); print(max(k,key=lambda a:a[1])[0])'); fi
echo "restore $NS from $FROM: $SLOT"
s3 "$EP/app-backups/praga-guides/$SLOT" -o "$W/b.age"
age -d -i "$AGE_KEY" -o "$W/b.tgz" "$W/b.age"; tar tzf "$W/b.tgz" >/dev/null; echo "backup ok: $(tar tzf "$W/b.tgz" | grep -vc '/$') files"
[ -n "$YES" ] || { read -r -p "Replace the data of $NS with it? Guides lose what they saved after the backup. Type yes: " a; [ "$a" = yes ] || exit 1; }

IMG=$(kubectl -n $NS get deploy praga-guides -o jsonpath='{.spec.template.spec.containers[0].image}')
kubectl -n argocd annotate app $APP argocd.argoproj.io/skip-reconcile=true --overwrite >/dev/null
kubectl -n $NS scale deploy/praga-guides --replicas=0 >/dev/null
kubectl -n $NS wait --for=delete pod -l app=praga-guides --timeout=120s >/dev/null 2>&1 || true
POD=restore-$(date +%H%M%S)
kubectl -n $NS apply -f - >/dev/null <<EOF
apiVersion: v1
kind: Pod
metadata: { name: $POD, namespace: $NS, labels: { app: praga-restore } }
spec:
  restartPolicy: Never
  imagePullSecrets: [{ name: ghcr-pull }]
  securityContext: { runAsUser: 10001, runAsGroup: 10001, fsGroup: 10001, runAsNonRoot: true, seccompProfile: { type: RuntimeDefault } }
  containers:
    - name: r
      image: $IMG
      command: [sleep, "900"]
      volumeMounts: [{ name: data, mountPath: /data }]
      securityContext: { allowPrivilegeEscalation: false, readOnlyRootFilesystem: true, capabilities: { drop: [ALL] } }
  volumes: [{ name: data, persistentVolumeClaim: { claimName: praga-data } }]
EOF
kubectl -n $NS wait --for=condition=ready pod/$POD --timeout=180s >/dev/null
T=pre-restore-$(date +%Y%m%d-%H%M%S)
# Unpack into a staging dir first: a failed or partial unpack never touches the live data (the EXIT trap then
# brings the server back on the old data). Only a complete unpack with guides/ in it is swapped in.
kubectl -n $NS exec -i $POD -- sh -ceu "cd /data; rm -rf .restore-new; mkdir .restore-new; tar xzf - -C .restore-new
  [ -d .restore-new/guides ] || { echo 'backup has no guides/, live data left as it was'; rm -rf .restore-new; exit 1; }
  mkdir $T; for d in guides trips inbox; do if [ -e \$d ]; then mv \$d $T/; fi; done
  for d in guides trips inbox; do if [ -e .restore-new/\$d ]; then mv .restore-new/\$d ./; fi; done; rm -rf .restore-new; ls -d guides" < "$W/b.tgz"
echo "old data kept as /data/$T"
kubectl -n $NS delete pod $POD --wait=true >/dev/null; POD=""
kubectl -n $NS scale deploy/praga-guides --replicas=1 >/dev/null
kubectl -n argocd annotate app $APP argocd.argoproj.io/skip-reconcile- >/dev/null
kubectl -n $NS rollout status deploy/praga-guides --timeout=240s
echo "restored $NS from $FROM $SLOT at $(TZ=Europe/Prague date '+%F %H:%M') Prague"
