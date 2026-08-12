#!/bin/bash
MYSQL_ROOT_PASSWORD="${MYSQL_ROOT_PASSWORD:-My_sUp3r_R00t_P4ss!}"

MYSQL_DATABASE="${MYSQL_DATABASE:-mobility}"
RESTORE_CMD="env LC_ALL=C mysql -uroot -p${MYSQL_ROOT_PASSWORD} ${MYSQL_DATABASE}"

# google-mobility.sql no viaja con este repo (está en .gitignore, pesa ~57MB): hay que
# copiarlo antes a mano por scp desde tu PC, ej.:
#   scp google-mobility.sql <usuario>@<ip-vm>:<ruta-del-repo>/tp/tp3-p99-metabase-k8s/
RESTORE_FILE=${1:?missing restore_file, e.g. google-mobility.sql}
NAMESPACE="${NAMESPACE:-$(kubectl config view --minify -o jsonpath='{..namespace}')}"
NAMESPACE="${NAMESPACE:-default}"

set -xeu
echo "Restoring database from ${RESTORE_FILE}..."
kubectl -n "${NAMESPACE}" scale deployment/app --replicas=0
kubectl -n "${NAMESPACE}" wait --for=delete pod -l run=app --timeout=60s || true

DB_POD=$(kubectl -n "${NAMESPACE}" get pod -l run=db -o jsonpath='{.items[0].metadata.name}')
kubectl -n "${NAMESPACE}" exec -i "${DB_POD}" -- sh -xc "${RESTORE_CMD}" < "${RESTORE_FILE}"

kubectl -n "${NAMESPACE}" scale deployment/app --replicas=1
echo "Restore completed successfully from ${RESTORE_FILE}"
