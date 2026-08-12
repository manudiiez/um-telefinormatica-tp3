#!/bin/bash
MYSQL_ROOT_PASSWORD="${MYSQL_ROOT_PASSWORD:-My_sUp3r_R00t_P4ss!}"
BACKUP_CMD="env LC_ALL=C mysqldump -uroot -p${MYSQL_ROOT_PASSWORD} --all-databases --single-transaction --routines --triggers"

BACKUP_FILE=${1:?missing backup_file, e.g. db_backup.sql}
NAMESPACE="${NAMESPACE:-$(kubectl config view --minify -o jsonpath='{..namespace}')}"
NAMESPACE="${NAMESPACE:-default}"
REMOTE_GZ="/tmp/$(basename "${BACKUP_FILE}").gz"

set -xeu
echo "Backing up database to ${BACKUP_FILE}..."
kubectl -n "${NAMESPACE}" scale deployment/app --replicas=0
kubectl -n "${NAMESPACE}" wait --for=delete pod -l run=app --timeout=60s || true

DB_POD=$(kubectl -n "${NAMESPACE}" get pod -l run=db -o jsonpath='{.items[0].metadata.name}')

# Mismo criterio que db-restore.sh: el dump se escribe primero A DISCO dentro del pod,
# ya comprimido (rápido, sin depender de que el canal de red aguante abierto varios
# minutos), y recién después se trae afuera con kubectl cp. Probado contra el cluster
# real: sin comprimir, tanto "kubectl exec -i" como "kubectl cp" se cortan con
# streams de decenas de MB (i/o timeout / websocket close 1006).
kubectl -n "${NAMESPACE}" exec "${DB_POD}" -- sh -xc "${BACKUP_CMD} | gzip > ${REMOTE_GZ}"
kubectl -n "${NAMESPACE}" cp "${DB_POD}:${REMOTE_GZ}" "${BACKUP_FILE}.gz"
kubectl -n "${NAMESPACE}" exec "${DB_POD}" -- rm -f "${REMOTE_GZ}"
gunzip -f "${BACKUP_FILE}.gz"

kubectl -n "${NAMESPACE}" scale deployment/app --replicas=1
echo "Backup completed successfully and saved to ${BACKUP_FILE}"
