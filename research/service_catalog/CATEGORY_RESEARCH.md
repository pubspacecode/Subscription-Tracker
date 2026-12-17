# Recurring payment category research

Verified: 25 October 2026

## Finding

The current catalog is too narrow for a subscription tracker that imports bank statements. It contains 78 branded services, but its 15 categories are concentrated in streaming and digital entertainment. Competitors and official household-payment taxonomies treat the problem as recurring commitments: subscriptions, bills, contracts, statutory charges, debt payments, contributions and periodic renewals.

The expanded taxonomy contains **68 categories across 13 groups**. **24 high-priority categories currently have no provider records** in the bundled-service research.

## Competitor benchmark

- Orbit imports screenshots, bank statements, CSVs and PDFs, then organizes subscriptions and bills by category, billing cycle, list and payment method.
- Rocket Money places subscriptions and bills together in a recurring view and supports manual additions when detection misses a payment.
- PocketGuard explicitly treats mobile, utilities, mortgage/rent, gym, subscriptions and insurance as bills, while warning that credit-card payments are transfers rather than expenses.
- Copilot models rent, bills and subscriptions as recurring schedules using merchant text, amount filters and date windows.
- YNAB extends beyond monthly subscriptions to periodic expenses such as insurance, vehicle registration, property taxes, education and software renewals.

## Recommended product model

1. Use **recurring commitment** as the parent concept.
2. Preserve a subtype: cancellable subscription, recurring bill, contract payment, government obligation, financial commitment, contribution or periodic renewal.
3. Store amount behavior separately: fixed, variable, fixed plus usage, assessed or installment.
4. Store cadence separately from prediction. Support weekly, bi-weekly, semi-monthly, monthly, quarterly, term, seasonal, annual, multi-year, usage-triggered and threshold auto-top-up.
5. Split the bundled data into:
   - **Named providers** for brands users search for, such as telecoms, streaming services, utilities and insurers.
   - **Generic templates** for rent, taxes, loans, court payments and local obligations where a global provider catalog adds little value.
   - **Hybrid categories** where both branded and custom payees are useful.
6. Never show cancellation actions for government charges, rent, loans, insurance premiums or other non-cancellable obligations.
7. Exclude transfers and recurring savings contributions from subscription-spend totals by default, while still allowing reminders.
8. Keep country applicability and localized terminology in data rather than hard-coded UI logic.

## Coverage by group

| Group | Categories | Covered | Partial | Missing |
|---|---:|---:|---:|---:|
| Digital media | 8 | 1 | 6 | 1 |
| Software and online services | 8 | 0 | 4 | 4 |
| Telecom | 5 | 0 | 0 | 5 |
| Utilities | 5 | 0 | 0 | 5 |
| Housing and home | 7 | 0 | 0 | 7 |
| Insurance | 5 | 0 | 0 | 5 |
| Transport | 7 | 0 | 0 | 7 |
| Finance and debt | 5 | 0 | 0 | 5 |
| Health and wellness | 3 | 0 | 1 | 2 |
| Education and family | 3 | 0 | 0 | 3 |
| Commerce and lifestyle | 7 | 0 | 2 | 5 |
| Government and legal | 4 | 0 | 0 | 4 |
| Business | 1 | 0 | 0 | 1 |

## Immediate provider-research priorities

- AI assistants and creation tools
- VPN, password manager and security
- Learning and language apps
- Mobile postpaid plan
- Mobile prepaid auto-recharge
- Home broadband and fibre
- Electricity
- Gas, LPG and heating fuel
- Water and sewer
- Rent or board
- Mortgage payment
- HOA, condo, society or strata fees
- Property tax, council tax and municipal rates
- Health insurance
- Life and disability insurance
- Vehicle insurance
- Home, renter and contents insurance
- Public transport and season pass
- Road tolls and auto-recharge
- Vehicle registration, road tax and inspection
- Vehicle lease or loan
- Personal, student and education loans
- Tuition, school and institution fees
- Childcare and after-school care

## Country findings

- **India:** Bharat bill-payment sources cover electricity, telecom, DTH, gas, education, water and municipal taxes, FASTag, loans, insurance, cable, housing society, subscriptions and mobile recharge. This should be the broadest first provider expansion.
- **United Kingdom:** council tax and the TV Licence demonstrate that government or statutory recurring payments belong in the app but must not be described as cancellable subscriptions.
- **Euro area:** the ECB groups recurring payments into rent/mortgage, utilities, insurance, phone/internet, taxes/public charges, subscriptions, transport season tickets and loans.
- **Canada:** official housing guidance lists rent/mortgage, property tax, parking, heat, hydro, telecom, insurance, transit and recurring domestic services.
- **Australia and New Zealand:** vehicle registration, compulsory insurance or inspection, council/rates, utilities and telecom require non-monthly cadence support.
- **Singapore:** housing loan, utilities, Town Council service and conservancy charges, insurance and transport are important alongside digital services.
- **UAE:** utility authorities vary by emirate; the data model should support a public authority as a provider and autopay as a payment method.

## Detection implications

Category breadth alone will not improve PDF extraction. Detection should first reconstruct all transactions, normalize merchant text, and then score recurrence using date regularity, amount tolerance, debit direction and category evidence. Variable bills should tolerate changing amounts. Annual streams need at least two historical instances or an explicit due date. For comparison, Plaid recommends at least 180 days of history for recurring-transaction results and distinguishes mature streams from early detection.

## Files

- `category_taxonomy.csv`: the proposed canonical category layer.
- `market_category_profiles.csv`: country priorities and terminology.
- `competitor_benchmark.csv`: official competitor evidence and design lessons.
- `services.csv`: the existing branded-provider catalog; it has not been inflated with unverified providers in this pass.

## Principal sources

- Orbit: https://tryorbit.com/
- Rocket Money: https://help.rocketmoney.com/en/articles/2185531-managing-your-bills-and-subscriptions
- PocketGuard: https://pocketguard.com/help/bills/
- Copilot Money: https://help.copilot.money/en/articles/3760068-creating-recurrings
- YNAB: https://www.ynab.com/templates/non-monthly-expenses
- Plaid recurring transactions: https://plaid.com/docs/api/products/transactions/
- European Central Bank recurring-payment categories: https://www.ecb.europa.eu/stats/ecb_surveys/space/html/ecb.spacereport202212~783ffdf46e.en.html
- India Bharat bill categories: https://www.billdesk.com/web/support
- US Consumer Financial Protection Bureau budget categories: https://files.consumerfinance.gov/f/documents/cfpb_well-being_monthly-budget.pdf
- UK Council Tax: https://www.gov.uk/council-tax/paying-your-bill
- Canada ongoing housing expenses: https://www.canada.ca/en/financial-consumer-agency/services/renting-first-apartment/ongoing-housing-expense-worksheet.html
- Singapore monthly home costs: https://discover.nyc.gov.sg/finlit/Life-Hacks/Housing/Calculate-monthly-home-costs
- Australia vehicle registration: https://www.qld.gov.au/transport/registration/fees/cost
- New Zealand cost of living: https://www.immigration.govt.nz/live/moving-to-new-zealand/cost-of-living-in-new-zealand/
- UAE public utilities: https://u.ae/en/information-and-services/housing/public-utilities
