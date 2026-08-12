#!/bin/bash
MYSQL_ROOT_PASSWORD="${MYSQL_ROOT_PASSWORD:-My_sUp3r_R00t_P4ss!}"

MYSQL_DATABASE="${MYSQL_DATABASE:-mobility}"

# google-mobility.sql no viaja con este repo (está en .gitignore, pesa ~57MB): hay que
# copiarlo antes a mano a la VM desde tu PC. "scp" puede fallar con
# "Received message too long" si el shell remoto imprime algo en sesiones no
# interactivas (ej. el greeting de fish) -- si te pasa, usá en cambio:
#   cat google-mobility.sql | ssh <usuario>@<ip-vm> "cat > <ruta-del-repo>/tp/tp3-p99-metabase-k8s/google-mobility.sql"
RESTORE_FILE=${1:?missing restore_file, e.g. google-mobility.sql}
NAMESPACE="${NAMESPACE:-$(kubectl config view --minify -o jsonpath='{..namespace}')}"
NAMESPACE="${NAMESPACE:-default}"
REMOTE_FILE="/tmp/$(basename "${RESTORE_FILE}")"

set -xeu
echo "Restoring database from ${RESTORE_FILE}..."
kubectl -n "${NAMESPACE}" scale deployment/app --replicas=0
kubectl -n "${NAMESPACE}" wait --for=delete pod -l run=app --timeout=60s || true

DB_POD=$(kubectl -n "${NAMESPACE}" get pod -l run=db -o jsonpath='{.items[0].metadata.name}')

# Copiamos el archivo AL pod primero (transferencia pura, sin proceso pesado del otro
# lado) y recién después lo importamos leyéndolo del disco local del contenedor. Un
# solo "kubectl exec -i ... < archivo" para 57MB se corta con i/o timeout: el canal de
# exec (websocket vía API server) está pensado para sesiones interactivas cortas, no
# para sostener una transferencia + import de varios minutos.
kubectl -n "${NAMESPACE}" cp "${RESTORE_FILE}" "${DB_POD}:${REMOTE_FILE}"
kubectl -n "${NAMESPACE}" exec "${DB_POD}" -- sh -xc "env LC_ALL=C mysql -uroot -p${MYSQL_ROOT_PASSWORD} ${MYSQL_DATABASE} < ${REMOTE_FILE} && rm -f ${REMOTE_FILE}"

kubectl -n "${NAMESPACE}" scale deployment/app --replicas=1
echo "Restore completed successfully from ${RESTORE_FILE}"
