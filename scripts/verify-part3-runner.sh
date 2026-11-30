#!/usr/bin/env bash
set -euo pipefail
app=rudra-patel-module6
ns=ymb-part3
repo="https://github.com/${GITOPS_REPO}.git"
mkdir -p evidence
cleanup() {
    kubectl -n "$ns" get pods,svc,deploy,statefulset -o wide > evidence/kubernetes-state.log 2>&1 || true
    kubectl -n argocd get application "$app" -o json > evidence/argocd-application-status.json 2>/dev/null || true
    kubectl -n "$ns" logs deploy/transactions-sync --tail=50 > evidence/syncer.log 2>&1 || true
}
trap cleanup EXIT
minikube start -p ymb-part3-runner --driver=docker --cpus=3 --memory=5200
minikube -p ymb-part3-runner addons enable metrics-server
helm repo add argo https://argoproj.github.io/argo-helm
kubectl create namespace argocd
tls_dir="$(mktemp -d)"
openssl req -new -newkey rsa:2048 -nodes -x509 -days 1 -subj '/CN=Part 3 Runner CA' \
  -keyout "$tls_dir/ca.key" -out "$tls_dir/ca.crt" 2>/dev/null
openssl req -new -newkey rsa:2048 -nodes -subj '/CN=localhost' \
  -keyout "$tls_dir/tls.key" -out "$tls_dir/server.csr" 2>/dev/null
printf 'subjectAltName=DNS:localhost,IP:127.0.0.1\nextendedKeyUsage=serverAuth\n' > "$tls_dir/server.ext"
openssl x509 -req -in "$tls_dir/server.csr" -CA "$tls_dir/ca.crt" -CAkey "$tls_dir/ca.key" \
  -CAcreateserial -days 1 -extfile "$tls_dir/server.ext" -out "$tls_dir/tls.crt" 2>/dev/null
kubectl -n argocd create secret tls argocd-server-tls --cert="$tls_dir/tls.crt" --key="$tls_dir/tls.key"
sudo install -m 644 "$tls_dir/ca.crt" /usr/local/share/ca-certificates/part3-runner.crt
sudo update-ca-certificates
mkdir -p "$HOME/.pki/nssdb"
if [[ ! -f "$HOME/.pki/nssdb/cert9.db" ]]; then
    certutil -N --empty-password -d "sql:$HOME/.pki/nssdb"
fi
certutil -A -d "sql:$HOME/.pki/nssdb" -n "Part 3 Runner CA" -t "C,," -i "$tls_dir/ca.crt"
helm upgrade --install argocd argo/argo-cd -n argocd --wait --timeout 7m
kubectl create namespace "$ns"
session_key="$(openssl rand -hex 32)"
kubectl -n "$ns" create secret generic backend-secret --from-literal=secret-key="$session_key"
unset session_key
kubectl -n "$ns" create secret docker-registry ghcr-creds --docker-server=ghcr.io \
  --docker-username="$GITHUB_REPOSITORY_OWNER" --docker-password="$REGISTRY_TOKEN"
kubectl -n argocd create secret generic part3-gitops-repository \
  --from-literal=type=git --from-literal=url="$repo" \
  --from-literal=username="$GITHUB_REPOSITORY_OWNER" --from-literal=password="$GITOPS_TOKEN"
kubectl -n argocd label secret part3-gitops-repository argocd.argoproj.io/secret-type=repository
kubectl -n argocd get svc | tee evidence/011-argocd-services.log
kubectl -n argocd port-forward --address 127.0.0.1 svc/argocd-server 8080:443 > /tmp/part3-argocd-forward.log 2>&1 &
argo_url=https://127.0.0.1:8080
argo_curl=(curl --cacert "$tls_dir/ca.crt" -fsS)
for attempt in {1..40}; do
    if "${argo_curl[@]}" "$argo_url/healthz" >/dev/null; then break; fi
    sleep 2
done
ARGO_PASSWORD="$(kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d)"
printf '::add-mask::%s\n' "$ARGO_PASSWORD"
export ARGO_PASSWORD
export NODE_PATH="$RUNNER_TEMP/part3-browser/node_modules"
capture() {
    node scripts/verify-part3-capture.cjs "$@" ||
      printf 'Screenshot %s could not be captured\n' "$1" >> evidence/capture-errors.log
}
capture 011 file evidence/011-argocd-services.log
capture 012 applications

# Advance a verification branch from one genuine CI-generated revision to another.
# Argo watches this branch and applies changes through its normal reconciliation.
branch="verify-part3-${GITHUB_RUN_ID}-${GITHUB_RUN_ATTEMPT}"
gitops_dir="$(mktemp -d)"
auth_header="$(printf '%s' "$GITHUB_REPOSITORY_OWNER:$GITOPS_TOKEN" | base64 -w0)"
printf '::add-mask::%s\n' "$auth_header"
git -c "http.extraHeader=Authorization: Basic $auth_header" clone -q "$repo" "$gitops_dir"
previous="$(git -C "$gitops_dir" rev-parse origin/main~1)"
latest="$(git -C "$gitops_dir" rev-parse origin/main)"
git -C "$gitops_dir" -c "http.extraHeader=Authorization: Basic $auth_header" push origin "$previous:refs/heads/$branch"
sed "s/targetRevision: main/targetRevision: $branch/" argocd/argocd-application.yaml > evidence/013-argocd-application.yaml
capture 013 file evidence/013-argocd-application.yaml
kubectl apply -f evidence/013-argocd-application.yaml
wait_for_revision() {
    kubectl -n argocd wait application/"$app" --for=jsonpath='{.status.sync.revision}'="$1" --timeout=7m
    kubectl -n argocd wait application/"$app" --for=jsonpath='{.status.sync.status}'=Synced --timeout=7m
    kubectl -n argocd wait application/"$app" --for=jsonpath='{.status.health.status}'=Healthy --timeout=7m
}
wait_for_revision "$previous"
capture 014 application
capture 015 sync
git -C "$gitops_dir" -c "http.extraHeader=Authorization: Basic $auth_header" push origin "$latest:refs/heads/$branch"
kubectl -n argocd annotate application "$app" argocd.argoproj.io/refresh=hard --overwrite
wait_for_revision "$latest"
capture 016 application

kubectl -n "$ns" port-forward --address 127.0.0.1 svc/nginx 8081:80 >/tmp/part3-nginx-forward.log 2>&1 &
for attempt in {1..30}; do
    if curl -fsS http://127.0.0.1:8081/ >/dev/null; then break; fi
    sleep 2
done
YMB_BASE_URL=http://127.0.0.1:8081 python scripts/smoke_test.py | tee evidence/live-banking-smoke-test.log
{
    echo "First synced GitOps revision: $previous"
    echo "Automatically synced GitOps revision: $latest"
    echo "Drift experiment on deployment studentportfolio"
    kubectl -n "$ns" scale deployment/studentportfolio --replicas=1
    kubectl -n "$ns" get deployment studentportfolio
    kubectl -n argocd annotate application "$app" argocd.argoproj.io/refresh=hard --overwrite
    kubectl -n "$ns" wait deployment/studentportfolio --for=jsonpath='{.spec.replicas}'=2 --timeout=3m
    kubectl -n "$ns" rollout status deployment/studentportfolio --timeout=3m
    kubectl -n "$ns" get deployment studentportfolio
    echo "Argo CD deployment history"
    kubectl -n argocd get application "$app" -o jsonpath='{range .status.history[*]}{.id}{" "}{.revision}{"\n"}{end}'
} | tee evidence/drift-and-history.log
capture history history

# Argo CD disables its history rollback while automated sync is enabled.
history_id="$(kubectl -n argocd get application "$app" -o json | jq -er --arg rev "$previous" '[.status.history[] | select(.revision == $rev)] | last | .id')"
argo_token="$(jq -cn --arg password "$ARGO_PASSWORD" '{username:"admin",password:$password}' |
  "${argo_curl[@]}" -H 'Content-Type: application/json' -d @- "$argo_url/api/v1/session" | jq -er .token)"
printf '::add-mask::%s\n' "$argo_token"
kubectl -n argocd patch application "$app" --type=merge -p '{"spec":{"syncPolicy":{"automated":null}}}'
jq -cn --argjson id "$history_id" '{id:$id,prune:false}' |
  "${argo_curl[@]}" -H "Authorization: Bearer $argo_token" -H 'Content-Type: application/json' -d @- \
    "$argo_url/api/v1/applications/$app/rollback" >/dev/null
kubectl -n argocd wait application/"$app" --for=jsonpath='{.status.operationState.syncResult.revision}'="$previous" --timeout=5m
kubectl -n argocd wait application/"$app" --for=jsonpath='{.status.operationState.phase}'=Succeeded --timeout=5m
kubectl -n "$ns" rollout status deployment/studentportfolio --timeout=5m
{
    echo "Rollback succeeded through Argo CD history ID $history_id"
    kubectl -n "$ns" get deployment studentportfolio -o jsonpath='{.spec.template.spec.containers[0].image}{"\n"}'
} | tee evidence/rollback.log
kubectl apply -f evidence/013-argocd-application.yaml
wait_for_revision "$latest"
