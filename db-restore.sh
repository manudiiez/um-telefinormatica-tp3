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
LOCAL_GZ="${RESTORE_FILE}.gz"
REMOTE_GZ="/tmp/$(basename "${LOCAL_GZ}")"

set -xeu
echo "Restoring database from ${RESTORE_FILE}..."
kubectl -n "${NAMESPACE}" scale deployment/app --replicas=0
kubectl -n "${NAMESPACE}" wait --for=delete pod -l run=app --timeout=60s || true

DB_POD=$(kubectl -n "${NAMESPACE}" get pod -l run=db -o jsonpath='{.items[0].metadata.name}')

# Copiamos el archivo COMPRIMIDO al pod primero (transferencia pura, sin proceso
# pesado del otro lado) y recién después lo importamos leyéndolo del disco local del
# contenedor. Probado contra el cluster real: ni "kubectl exec -i ... < archivo" ni
# "kubectl cp" sin comprimir aguantan los 57MB del dataset sin comprimir -- se cortan
# con i/o timeout o "websocket: close 1006 (abnormal closure)" (el canal de
# exec/cp, un websocket vía el API server, no está pensado para streams tan largos).
# Comprimiendo con gzip antes sí funciona: baja lo suficiente el tamaño/duración de la
# transferencia como para no pegar contra ese límite.
gzip -kf "${RESTORE_FILE}"
kubectl -n "${NAMESPACE}" cp "${LOCAL_GZ}" "${DB_POD}:${REMOTE_GZ}"
kubectl -n "${NAMESPACE}" exec "${DB_POD}" -- sh -xc "gunzip -c ${REMOTE_GZ} | env LC_ALL=C mysql -uroot -p${MYSQL_ROOT_PASSWORD} ${MYSQL_DATABASE} && rm -f ${REMOTE_GZ}"
rm -f "${LOCAL_GZ}"

kubectl -n "${NAMESPACE}" scale deployment/app --replicas=1
echo "Restore completed successfully from ${RESTORE_FILE}"
