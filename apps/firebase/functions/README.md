# Billing kill switch

`stopBilling` removes billing from the project when a budget notification reports cost above the budget amount. Adapted from [Disable billing usage with notifications](https://docs.cloud.google.com/billing/docs/how-to/disable-billing-with-notifications).

> **Warning (from the doc):** removing billing stops all services in the project, including free-tier ones. Resources "might be irretrievably deleted", and re-enabling billing "requires manual configuration and there's no guarantee of service recovery". Rehearse in dev before enabling it in prod.

`SIMULATE_DEACTIVATION` controls whether it acts. When `true`, it only logs `Simulation: would disable billing`. CI reads it from the `SIMULATE_DEACTIVATION` variable of the GitHub `dev` / `prod` environment and writes it to `functions/.env` (gitignored).

Budget amounts are in the billing account's currency (check Billing → Account management).

## Deployment

- `functions-dev.yml` deploys to dev on pull requests that touch `apps/firebase/functions/**` (or on manual run).
- `functions-prod.yml` deploys to prod on push to `main` (or on manual run).
- After changing `SIMULATE_DEACTIVATION` in GitHub, run the workflow manually (Actions → workflow → Run workflow), since no commit triggers it.

## One-time setup (per project; dev first)

Do this before the first CI deploy to that project, so prod is ready before this merges to `main`. Run commands from `apps/firebase`, with `<alias>` = `dev` or `prod` and `<project>` = `zero-in-8211f` or `zero-in-prod`.

1. Upgrade the project to Blaze.
2. Create the topic and the runtime service account, and grant it Project Billing Manager on the project:
   ```sh
   gcloud services enable cloudbilling.googleapis.com --project=<project>
   gcloud pubsub topics create billing-alerts --project=<project>
   gcloud iam service-accounts create billing-kill-switch --project=<project>
   gcloud projects add-iam-policy-binding <project> \
     --member=serviceAccount:billing-kill-switch@<project>.iam.gserviceaccount.com \
     --role=roles/billing.projectManager
   ```
3. Deploy once from your machine. This enables the needed APIs, grants service agent roles, and sets the container image cleanup policy (answer its prompt), so CI's non-interactive deploy doesn't need those permissions:
   ```sh
   echo SIMULATE_DEACTIVATION=true > functions/.env
   yarn firebase deploy --only functions -P <alias>
   ```
4. Give the CI service account (the one in the `GCP_SA_KEY` secret) permission to deploy:
   - Cloud Functions Developer (`roles/cloudfunctions.developer`) on the project
   - Service Account User (`roles/iam.serviceAccountUser`) on `billing-kill-switch@<project>.iam.gserviceaccount.com` and on the default compute service account (`<project-number>-compute@developer.gserviceaccount.com`), which builds the function

   If a CI deploy fails with a permission error, the error names the missing permission. Grant the role that contains it.

5. In the GitHub environment (`dev` or `prod`), add the variable `SIMULATE_DEACTIVATION` = `true`.
6. Create a budget in the console (Billing → Budgets & alerts):
   - Scope: this project only
   - Amount: the cap at which billing is removed
   - Email thresholds: 50%, 90%, 100% actual; 100% forecasted
   - Manage notifications → connect the `billing-alerts` topic
7. Run the rehearsal (dev) or the smoke test (prod) below. Then set `SIMULATE_DEACTIVATION` = `false` in the GitHub environment and run the workflow manually.

## Dev rehearsal

Publish test messages with:

```sh
gcloud pubsub topics publish billing-alerts --project=zero-in-8211f \
  --message='{"costAmount":3,"budgetAmount":2}'
```

Check the logs at Firebase Console → Functions → `stopBilling` → Logs.

1. Wait for the first real budget notification (can take hours). Expect `No action necessary`. This proves the budget is connected to the topic.
2. Publish cost < budget. Expect `No action necessary`.
3. With simulation on, publish cost > budget. Expect `Simulation: would disable billing` and no `Unable to determine` error. This proves the message parsing and read permission work.
4. Set `SIMULATE_DEACTIVATION` = `false` in the `dev` environment, run `functions-dev.yml` manually, and publish cost > budget. Expect `Billing disabled`.
5. With billing off, check: does the Firebase console show Spark? Do sign-in and sync still work in the extension and the mobile app? Is the Firestore data intact?
6. Follow Recovery below. Confirm the apps and the function work again (publish cost < budget and expect `No action necessary`).

## Prod smoke test

Never publish an over-budget message to prod with simulation off.

1. With simulation on, publish cost > budget. Expect `Simulation: would disable billing` and no `Unable to determine` error.
2. Wait for the first real notification. Expect `No action necessary`.
3. Set `SIMULATE_DEACTIVATION` = `false` in the `prod` environment and run `functions-prod.yml` manually.

## Recovery after it fires

Budget notifications arrive several times a day and keep reporting cost > budget for the rest of the month. If you re-link billing first, the next notification removes it again.

1. Raise the budget amount above the current cost.
2. Re-link billing to the project (Billing → Account management).
3. Check that Firestore data, Auth, and Hosting work.

Repeat the dev rehearsal whenever this function or its setup changes.
