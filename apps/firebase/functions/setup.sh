#!/bin/bash

# This script combines all the steps from the following documentation so they
# can be executed in a single command:
# https://docs.cloud.google.com/billing/docs/how-to/disable-billing-with-notifications#functions_cap_billing_dependencies-nodejs
#
# CHANGED: Adapted for this repo. Each change from the doc's script is marked
# CHANGED or ADDED; compare with commit 392cbdcd (the unmodified copy).

# CHANGED: Run locally from the repo instead of pasting into Cloud Shell, because
# the function source lives in src/index.ts and deploys with the Firebase CLI.
# Prerequisites: the project is on Blaze, `yarn install` has run, and you're
# logged in with `gcloud auth login` and `yarn firebase login`.
#   apps/firebase/functions/setup.sh <project-id> <budget-amount> [ci-service-account-email]
# CHANGED: Stops at the first error. Safe to re-run after fixing it: existing
# resources are kept.

set -euo pipefail # ADDED

# 1. Set User Parameters
# CHANGED: Taken from arguments, since this runs for both dev and prod.
PROJECT_ID="${1:-}"
BUDGET_AMOUNT="${2:-}"         # In the billing account's currency
CI_SERVICE_ACCOUNT="${3:-}"    # ADDED: client_email of the GCP_SA_KEY secret; optional
if [ -z "${PROJECT_ID}" ] || [ -z "${BUDGET_AMOUNT}" ]; then
  echo "Usage: $0 <project-id> <budget-amount> [ci-service-account-email]" >&2
  exit 1
fi
REGION="asia-east1"         # CHANGED: must match `region` in src/index.ts
TOPIC_ID="billing-alerts"   # CHANGED: must match `topic` in src/index.ts
# CHANGED: Read from the project instead of typing it in.
BILLING_ACCOUNT_ID=$(gcloud billing projects describe "${PROJECT_ID}" --format="value(billingAccountName)" | sed 's|billingAccounts/||')
if [ -z "${BILLING_ACCOUNT_ID}" ]; then
  echo "No billing account linked to ${PROJECT_ID}. Upgrade it to Blaze first." >&2
  exit 1
fi

# 2. Enable Required APIs
gcloud services enable billingbudgets.googleapis.com \
    cloudbilling.googleapis.com \
    cloudbuild.googleapis.com \
    cloudfunctions.googleapis.com \
    eventarc.googleapis.com \
    run.googleapis.com \
    pubsub.googleapis.com \
    artifactregistry.googleapis.com \
    --project="${PROJECT_ID}"

# 3. Create Pub/Sub Topic
# CHANGED: Skipped if it exists.
gcloud pubsub topics describe "${TOPIC_ID}" --project="${PROJECT_ID}" >/dev/null 2>&1 ||
  gcloud pubsub topics create "${TOPIC_ID}" --project="${PROJECT_ID}"

# 4. CHANGED: Create the function's own service account, instead of writing the
# source files (they're in this repo). src/index.ts runs the function as it.
# Skipped if it exists.
SERVICE_ACCOUNT="billing-kill-switch@${PROJECT_ID}.iam.gserviceaccount.com"
gcloud iam service-accounts describe "${SERVICE_ACCOUNT}" --project="${PROJECT_ID}" >/dev/null 2>&1 ||
  gcloud iam service-accounts create billing-kill-switch --project="${PROJECT_ID}"

# 5. Deploy the Cloud Run Function
# CHANGED: Deploy with the Firebase CLI. The first deploy may ask for a
# container image cleanup policy; accept it so later CI deploys don't need to.
(cd "$(dirname "$0")/.." && yarn firebase deploy --only functions --project "${PROJECT_ID}")

# 6. Configure Service Account Permissions
# CHANGED: Check the deployed function runs as the account from step 4.
RUNTIME_SERVICE_ACCOUNT=$(gcloud functions describe stopBilling --region="${REGION}" --format="value(serviceConfig.serviceAccountEmail)" --project="${PROJECT_ID}")
if [ "${RUNTIME_SERVICE_ACCOUNT}" != "${SERVICE_ACCOUNT}" ]; then
  echo "stopBilling runs as ${RUNTIME_SERVICE_ACCOUNT}, expected ${SERVICE_ACCOUNT}. Check serviceAccount in src/index.ts." >&2
  exit 1
fi

# ADDED: The Firebase CLI also makes the runtime account the trigger's identity,
# but grants Cloud Run Invoker only to the default compute account. Without
# this, Pub/Sub can't deliver budget notifications to the function.
gcloud functions add-invoker-policy-binding stopBilling \
    --region="${REGION}" \
    --member="serviceAccount:${SERVICE_ACCOUNT}" \
    --project="${PROJECT_ID}"

# CHANGED: Instead of Billing Account Administrator (which can change the whole
# billing account), grant only what unlinking billing from this project needs:
# https://docs.cloud.google.com/billing/docs/how-to/modify-project#disable_billing_for_a_project
gcloud projects add-iam-policy-binding "${PROJECT_ID}" \
    --member="serviceAccount:${SERVICE_ACCOUNT}" \
    --role="roles/billing.projectManager"
gcloud projects add-iam-policy-binding "${PROJECT_ID}" \
    --member="serviceAccount:${SERVICE_ACCOUNT}" \
    --role="roles/browser"
gcloud billing accounts add-iam-policy-binding "${BILLING_ACCOUNT_ID}" \
    --member="serviceAccount:${SERVICE_ACCOUNT}" \
    --role="roles/billing.viewer"

# 7. Create the Budget and Link to Topic
# CHANGED: --filter-projects scopes the budget to this project. Without it the
# budget counts every project on the billing account (dev and prod together).
# CHANGED: Threshold percents are 1.0-based (1.0 = 100%); the doc's percent=100
# means 10000%. These thresholds only drive emails; Pub/Sub messages are sent
# several times a day regardless.
# CHANGED: Skipped if a budget with this display name exists.
# ADDED: --billing-project bills the Budgets API calls to this project (where
# step 2 enabled it). Without it, gcloud uses its own project, where the API is
# disabled (SERVICE_DISABLED).
BUDGET_NAME="Budget for ${PROJECT_ID}"
EXISTING_BUDGET=$(gcloud billing budgets list --billing-account="${BILLING_ACCOUNT_ID}" --billing-project="${PROJECT_ID}" --filter="displayName='${BUDGET_NAME}'" --format="value(name)")
if [ -n "${EXISTING_BUDGET}" ]; then
  echo "Skipped budget: '${BUDGET_NAME}' already exists. Change its amount in the console if needed."
else
  gcloud billing budgets create \
      --billing-account="${BILLING_ACCOUNT_ID}" \
      --billing-project="${PROJECT_ID}" \
      --display-name="${BUDGET_NAME}" \
      --budget-amount="${BUDGET_AMOUNT}" \
      --calendar-period=month \
      --filter-projects="projects/${PROJECT_ID}" \
      --threshold-rule=percent=0.5 \
      --threshold-rule=percent=0.9 \
      --threshold-rule=percent=1.0 \
      --threshold-rule=percent=1.0,basis=forecasted-spend \
      --notifications-rule-pubsub-topic="projects/${PROJECT_ID}/topics/${TOPIC_ID}"
fi

# 8. ADDED: Allow CI (functions-dev.yml / functions-prod.yml) to deploy the function.
if [ -n "${CI_SERVICE_ACCOUNT}" ]; then
  PROJECT_NUMBER=$(gcloud projects describe "${PROJECT_ID}" --format="value(projectNumber)")
  gcloud projects add-iam-policy-binding "${PROJECT_ID}" \
      --member="serviceAccount:${CI_SERVICE_ACCOUNT}" \
      --role="roles/cloudfunctions.developer"
  # The Firebase CLI reads the project's Firebase config (firebase.projects.get).
  # Granted through a custom role because the predefined ones that include it
  # (Firebase Viewer, Firebase Develop Viewer) can also read Firestore data and
  # Auth users. Skipped if the role exists.
  CI_ROLE_ID="firebaseProjectReader"
  gcloud iam roles describe "${CI_ROLE_ID}" --project="${PROJECT_ID}" >/dev/null 2>&1 ||
    gcloud iam roles create "${CI_ROLE_ID}" --project="${PROJECT_ID}" \
        --title="Firebase Project Reader" \
        --permissions=firebase.projects.get
  gcloud projects add-iam-policy-binding "${PROJECT_ID}" \
      --member="serviceAccount:${CI_SERVICE_ACCOUNT}" \
      --role="projects/${PROJECT_ID}/roles/${CI_ROLE_ID}"
  ACT_AS_ACCOUNTS=("${SERVICE_ACCOUNT}" "${PROJECT_NUMBER}-compute@developer.gserviceaccount.com")
  # The Firebase CLI also checks actAs on the App Engine default account, if the
  # project has one (older projects do).
  APP_ENGINE_SERVICE_ACCOUNT="${PROJECT_ID}@appspot.gserviceaccount.com"
  if gcloud iam service-accounts describe "${APP_ENGINE_SERVICE_ACCOUNT}" --project="${PROJECT_ID}" >/dev/null 2>&1; then
    ACT_AS_ACCOUNTS+=("${APP_ENGINE_SERVICE_ACCOUNT}")
  fi
  for ACT_AS in "${ACT_AS_ACCOUNTS[@]}"; do
    gcloud iam service-accounts add-iam-policy-binding "${ACT_AS}" \
        --member="serviceAccount:${CI_SERVICE_ACCOUNT}" \
        --role="roles/iam.serviceAccountUser" \
        --project="${PROJECT_ID}"
  done
else
  echo "Skipped CI permissions: no CI service account given."
fi

echo "Setup complete. Billing will be disabled if costs exceed ${BUDGET_AMOUNT}."
