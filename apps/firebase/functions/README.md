# Billing kill switch

`stopBilling` removes billing from the project when a budget notification reports cost above the budget amount. Adapted from [Disable billing usage with notifications](https://docs.cloud.google.com/billing/docs/how-to/disable-billing-with-notifications).

> **Warning (from the doc):** removing billing stops all services in the project, including free-tier ones. Resources "might be irretrievably deleted", and re-enabling billing "requires manual configuration and there's no guarantee of service recovery". Rehearse in dev before relying on it in prod.

Budget amounts are in the billing account's currency (check Billing → Account management).

## Deployment

- `functions-dev.yml` deploys to dev on pull requests that touch `apps/firebase/functions/**` (or on manual run).
- `functions-prod.yml` deploys to prod on push to `main` (or on manual run).

## One-time setup (per project; dev first)

Do this before the first CI deploy to that project, so prod is ready before this merges to `main`. Run commands from `apps/firebase`, with `<alias>` = `dev` or `prod` and `<project>` = `zero-in-8211f` or `zero-in-prod`.

1. Upgrade the project to Blaze.
2. Create the topic and the runtime service account, and give it the roles needed to unlink billing ([Disable billing for a project](https://docs.cloud.google.com/billing/docs/how-to/modify-project#disable_billing_for_a_project)): Project Billing Manager and Browser on the project, and Billing Account Viewer on the billing account. This replaces the doc sample's Billing Account Administrator, which could change the whole billing account.
   ```sh
   gcloud services enable cloudbilling.googleapis.com pubsub.googleapis.com --project=<project>
   gcloud pubsub topics create billing-alerts --project=<project>
   gcloud iam service-accounts create billing-kill-switch --project=<project>
   SA=serviceAccount:billing-kill-switch@<project>.iam.gserviceaccount.com
   gcloud projects add-iam-policy-binding <project> --member=$SA --role=roles/billing.projectManager
   gcloud projects add-iam-policy-binding <project> --member=$SA --role=roles/browser
   gcloud billing projects describe <project>   # note billingAccountName: billingAccounts/<billing-account-id>
   gcloud billing accounts add-iam-policy-binding <billing-account-id> --member=$SA --role=roles/billing.viewer
   ```
3. Deploy once from your machine. This enables the needed APIs, grants service agent roles, and sets the container image cleanup policy (answer its prompt), so CI's non-interactive deploy doesn't need those permissions:
   ```sh
   yarn firebase deploy --only functions -P <alias>
   ```
4. Give the CI service account (the one in the `GCP_SA_KEY` secret) permission to deploy:
   - Cloud Functions Developer (`roles/cloudfunctions.developer`) on the project
   - Service Account User (`roles/iam.serviceAccountUser`) on `billing-kill-switch@<project>.iam.gserviceaccount.com` and on the default compute service account (`<project-number>-compute@developer.gserviceaccount.com`), which builds the function

   If a CI deploy fails with a permission error, the error names the missing permission. Grant the role that contains it.

5. Create a budget and connect it to the topic ([Set up programmatic notifications](https://docs.cloud.google.com/billing/docs/how-to/budgets-programmatic-notifications)). You need Billing Account Administrator (or Costs Manager) on the billing account and Pub/Sub Admin on the project; as owner of both, you have them.
   1. Billing → Budgets & alerts → choose the billing account → Create budget ([Create a budget](https://docs.cloud.google.com/billing/docs/how-to/budgets)):
      - Time range: Monthly. Costs reset to 0 on the 1st (Pacific time).
      - Scope, Projects: this project only
      - Scope, Savings: keep the default (all selected), so the cap applies to real money after credits and discounts. Clear Promotions if spending free-trial or promotional credits should also count.
      - Budget type: Specified amount. Amount: the cap at which billing is removed
      - Email thresholds: 50%, 90%, 100% actual; 100% forecasted; send to billing admins and users
   2. In the budget's Actions section, under Manage notifications, select **Connect a Pub/Sub topic to this budget**. Set Project to `<project>`, select the `billing-alerts` topic, and save.
   3. Connecting lets Cloud Billing publish to the topic. Notifications that can't be delivered fail silently, so step 1 of the dev rehearsal or prod check is what proves this link works.
6. Run the dev rehearsal or the prod check below.

## Dev rehearsal

Publish test messages with:

```sh
gcloud pubsub topics publish billing-alerts --project=zero-in-8211f \
  --message='{"costAmount":3,"budgetAmount":2}'
```

Check the logs at Firebase Console → Functions → `stopBilling` → Logs.

1. Wait for the first real budget notification (can take hours). Expect `No action necessary`. This proves the budget is connected to the topic.
2. Publish cost < budget. Expect `No action necessary`.
3. Publish cost > budget. Expect `Billing disabled` and no `Unable to determine` error.
4. With billing off, check: does the Firebase console show Spark? Do sign-in and sync still work in the extension and the mobile app? Is the Firestore data intact?
5. Follow Recovery below. Confirm the apps and the function work again (publish cost < budget and expect `No action necessary`).

## Prod check

Never publish an over-budget message to prod.

1. Wait for the first real notification. Expect `No action necessary`.
2. Confirm the runtime service account is allowed to remove billing, without removing it:
   ```sh
   gcloud policy-troubleshoot iam //cloudresourcemanager.googleapis.com/projects/zero-in-prod \
     --principal-email=billing-kill-switch@zero-in-prod.iam.gserviceaccount.com \
     --permission=resourcemanager.projects.deleteBillingAssignment
   ```
   Expect access to be granted. Console alternative: IAM → Troubleshoot access, with the same principal, resource, and permission.

## Recovery after it fires

Budget notifications arrive several times a day and keep reporting cost > budget for the rest of the month. If you re-link billing first, the next notification removes it again.

1. Raise the budget amount above the current cost.
2. Re-link billing to the project (Billing → Account management).
3. Check that Firestore data, Auth, and Hosting work.

Repeat the dev rehearsal whenever this function or its setup changes.
