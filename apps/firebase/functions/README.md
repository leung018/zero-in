# Billing kill switch

`stopBilling` removes billing from the project when a budget notification reports cost above the budget amount. Adapted from [Disable billing usage with notifications](https://docs.cloud.google.com/billing/docs/how-to/disable-billing-with-notifications).

> **Warning (from the doc):** removing billing stops all services in the project, including free-tier ones. Resources "might be irretrievably deleted", and re-enabling billing "requires manual configuration and there's no guarantee of service recovery". Rehearse in dev before relying on it in prod.

Budget amounts are in the billing account's currency (check Billing → Account management).

## Deployment

- `functions-dev.yml` deploys to dev on pull requests that touch `apps/firebase/functions/**` (or on manual run).
- `functions-prod.yml` deploys to prod on push to `main` (or on manual run).

## One-time setup (per project; dev first)

Do this before the first CI deploy to that project, so prod is ready before this merges to `main`.

1. Upgrade the project to Blaze.
2. Install `gcloud`, then log in with `gcloud auth login` and `yarn firebase login`.
3. From the repo root, run [`setup.sh`](setup.sh). It's the doc's script, adapted; each change is marked `CHANGED` or `ADDED`, and `git diff 392cbdcd -- apps/firebase/functions/setup.sh` shows them all.

   ```sh
   apps/firebase/functions/setup.sh zero-in-8211f <budget-amount> <ci-service-account-email>
   ```

   - `<budget-amount>`: the cap, in the billing account's currency.
   - `<ci-service-account-email>`: `client_email` in the `GCP_SA_KEY` secret of that GitHub environment. If a CI deploy later fails with a permission error, the error names the missing permission.
   - It stops at the first error. Fix the cause and re-run it; existing resources (including the budget) are kept.

4. Run the dev rehearsal or the prod check below.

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
