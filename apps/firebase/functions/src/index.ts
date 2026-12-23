// Adapted from https://docs.cloud.google.com/billing/docs/how-to/disable-billing-with-notifications
// Removes billing from this project once the budget's cost exceeds its amount. See README.md before deploying.
import { CloudBillingClient } from '@google-cloud/billing'
import * as logger from 'firebase-functions/logger'
import { projectID } from 'firebase-functions/params'
import { onMessagePublished } from 'firebase-functions/v2/pubsub'

type BudgetNotification = {
  costAmount: number
  budgetAmount: number
}

const billing = new CloudBillingClient()

export const stopBilling = onMessagePublished<BudgetNotification>(
  {
    topic: 'billing-alerts',
    region: 'asia-east1', // TODO: Move to global options if more than one function here.
    serviceAccount: 'billing-kill-switch@'
  },
  async (event) => {
    logger.info('Budget notification', {
      data: event.data.message.json,
      attributes: event.data.message.attributes
    })
    const { costAmount, budgetAmount } = event.data.message.json
    if (costAmount <= budgetAmount) {
      logger.info(`No action necessary. (Current cost: ${costAmount})`)
      return
    }

    const projectName = `projects/${projectID.value()}`
    if (!(await isBillingEnabled(projectName))) {
      logger.info('Billing already disabled')
      return
    }

    const [res] = await billing.updateProjectBillingInfo({
      name: projectName,
      projectBillingInfo: { billingAccountName: '' }
    })
    logger.warn(`Billing disabled: ${JSON.stringify(res)}`)
  }
)

async function isBillingEnabled(projectName: string): Promise<boolean> {
  try {
    const [res] = await billing.getProjectBillingInfo({ name: projectName })
    return res.billingEnabled ?? true
  } catch (error) {
    logger.error('Unable to determine if billing is enabled, assuming it is', error)
    return true
  }
}
