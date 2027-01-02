#!/bin/bash

# Creates the service account Expo uses to send Android pushes (FCM V1).
# It can only send pushes, unlike the default firebase-adminsdk account.
# Safe to re-run. Prerequisite: `gcloud auth login` as a project owner.
#   apps/firebase/setup-expo-push.sh <project-id>

set -euo pipefail

PROJECT_ID="${1:-}"
if [ -z "${PROJECT_ID}" ]; then
  echo "Usage: $0 <project-id>" >&2
  exit 1
fi

SERVICE_ACCOUNT="expo-push@${PROJECT_ID}.iam.gserviceaccount.com"
ROLE="roles/firebasecloudmessaging.admin"

gcloud iam service-accounts describe "${SERVICE_ACCOUNT}" --project="${PROJECT_ID}" >/dev/null 2>&1 ||
  gcloud iam service-accounts create expo-push \
    --project="${PROJECT_ID}" \
    --display-name="Expo Push (FCM V1)" \
    --description="Used by Expo/EAS to send Android push via FCM V1"

grant_role() {
  gcloud projects add-iam-policy-binding "${PROJECT_ID}" \
    --member="serviceAccount:${SERVICE_ACCOUNT}" \
    --role="${ROLE}" \
    --condition=None \
    --format=none
}

# A new service account can take a few seconds to become visible to IAM.
for attempt in 1 2 3 4 5; do
  if grant_role; then break; fi
  if [ "${attempt}" -eq 5 ]; then
    echo "Failed to grant ${ROLE} to ${SERVICE_ACCOUNT}." >&2
    exit 1
  fi
  sleep 5
done

echo "Roles of ${SERVICE_ACCOUNT}:"
gcloud projects get-iam-policy "${PROJECT_ID}" \
  --flatten='bindings[].members' \
  --filter="bindings.members:${SERVICE_ACCOUNT}" \
  --format='value(bindings.role)'

cat <<EOF

Next, create a key, upload it to EAS (Credentials > Android > FCM V1), then delete the local copy:
  gcloud iam service-accounts keys create ~/expo-push-${PROJECT_ID}.json \\
    --project=${PROJECT_ID} --iam-account=${SERVICE_ACCOUNT}
EOF
