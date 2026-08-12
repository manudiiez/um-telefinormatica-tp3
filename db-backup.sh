#!/bin/bash
MYSQL_ROOT_PASSWORD="${MYSQL_ROOT_PASSWORD:-My_sUp3r_R00t_P4ss!}"
BACKUP_CMD="env LC_ALL=C mysqldump -uroot -p${MYSQL_ROOT_PASSWORD} --all-databases --single-transaction --routines --triggers"

BACKUP_FILE=${1:?missing backup_file, e.g. db_backup.sql}
NAMESPACE="${NAMESPACE:-$(kubectl config view --minify -o jsonpath='{..namespace}')}"
NAMESPACE="${NAMESPACE:-default}"

set -xeu
echo "Backing up database to ${BACKUP_FILE}..."
kubectl -n "${NAMESPACE}" scale deployment/app --replicas=0
kubectl -n "${NAMESPACE}" wait --for=delete pod -l run=app --timeout=60s || true

DB_POD=$(kubectl -n "${NAMESPACE}" get pod -l run=db -o jsonpath='{.items[0].metadata.name}')
kubectl -n "${NAMESPACE}" exec "${DB_POD}" -- sh -xc "${BACKUP_CMD}" > "${BACKUP_FILE}"

kubectl -n "${NAMESPACE}" scale deployment/app --replicas=1
echo "Backup completed successfully and saved to ${BACKUP_FILE}"
